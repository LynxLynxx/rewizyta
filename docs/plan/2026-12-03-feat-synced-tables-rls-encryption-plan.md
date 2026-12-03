---
title: "feat(supabase): add the synced tables with forced RLS and per-user encryption"
type: feat
date: 2026-12-03
---

## feat(supabase): add the synced tables with forced RLS and per-user encryption - Standard

## Overview

M5 items 1 and 2 (`docs/IMPLEMENTATION_PLAN.md`), minus the sync RPCs: the
Postgres side of every synced entity in `docs/BACKEND_SCHEMA.md`, "Synced
tables", with forced RLS, a per-user data key in Supabase Vault and the
personal-data columns stored as ciphertext from the first migration. Slice 2
(`sync_push` / `sync_pull`) stacks on this branch.

## Problem Statement / Motivation

The phone already has drift tables and DTOs for every entity (M1) but the
server has nothing to sync into. The columns must be encrypted before the
first synced row lands, or a later migration would have to rewrite live
plaintext (M5 item 2, moved from V1 on 2026-12-02).

## Proposed Solution

Declarative schema in two new areas, then one generated migration
(`supabase db schema declarative sync --no-apply --name synced_tables`).

### `supabase/schemas/synced/`

- `synced_tables.sql`: `profiles`, `clients`, `trades`, `service_types`,
  `equipment`, `visits`, `visit_items`, `appointments`, `devices`,
  `reminders`. Not `client_links`, `clients.email`, `profiles.portal_enabled`
  (portal migration, D-10).
  - Std columns: `id uuid primary key` (profiles: `user_id` is the key),
    `user_id uuid not null references auth.users on delete cascade` (D-08),
    `created_at`/`updated_at timestamptz not null default now()`,
    `deleted_at timestamptz`, `server_updated_at timestamptz not null default now()`.
  - Columns, nullability and defaults copied from
    `packages/rewizyta_repositories/lib/src/database/tables/*.dart`;
    `profiles` (no drift table yet) from `BACKEND_SCHEMA.md`, `route_mode`
    values included; `work_start`/`work_end` are `time` (slice 2 maps them to
    `PlannerSettings` minutes). Calendar days `date`, instants `timestamptz`,
    money `integer`.
  - Checks: drift's (`cycle_months > 0`, `count > 0`, `duration_minutes > 0`,
    name-or-template on trades and service types) plus enum value checks from
    the Dart enums (`appointments.status`, `reminders.kind/status`,
    `devices.platform/push_provider`, `profiles.route_mode`); none on
    `template_key` (D-09). Profiles: `slot_minutes > 0`, `travel_speed_kmh > 0`
    (the `PlannerSettings` asserts).
  - Personal-data columns as `bytea` (the doc's list, plus the technician's
    home coordinates after review):
    `clients.name/phone/address_line/town/postal_code/lat/lng/note/contact_id`,
    `equipment.label/note`, `visits.note`, `appointments.note`,
    `reminders.phone/body`, `profiles.owner_name/phone/home_lat/home_lng`. Not-null stays where
    drift has it (`clients.name`, `reminders.phone/body`).
  - FKs tenant-scoped (D-02): parents get `unique (user_id, id)`; children
    `foreign key (user_id, x_id) references parent (user_id, id) deferrable initially deferred`
    with the documented actions: cascade for `equipment`, `visits`,
    `appointments`, `reminders` → `clients` and `visit_items` → `visits`,
    `equipment`; `on delete set null (x_id)` for `service_types.trade_id`,
    `visits.appointment_id`, `reminders.equipment_id/appointment_id`; no
    action for `equipment.service_type_id`.
- `synced_functions.sql`: `set_server_updated_at()` returns trigger,
  `new.server_updated_at := now()`.
- `synced_triggers.sql`: `before insert or update` on each of the ten tables.
- `synced_indexes.sql`: the doc's lists minus the two ciphertext indexes on
  `clients` (D-06), plus `(user_id, server_updated_at)` on every table (D-07).
  Unique `(user_id, template_key) where template_key is not null` on trades
  and service types; unique `(visit_id, equipment_id)`; unique
  `(equipment_id, due_on, offset_days) where kind = 'due'`.
- `synced_security.sql`: enable + force RLS; one policy per table
  `"<t>: own rows" for all to authenticated using (user_id = (select auth.uid())) with check (same)`;
  `revoke all … from anon, authenticated`; `grant select, insert, update … to authenticated`
  (D-03) except `profiles` (select + column update on user-writable columns)
  and `reminders` (no insert/update on `provider_message_id`, `sent_at`,
  `error`) (D-04). A trigger, `reminders_check_phone_write()`, holds
  `authenticated` to manual, pending inserts and pending-only changes (review). `service_role` keeps the generated full grants (D-05).

### `supabase/schemas/pii/`

- `pii_functions.sql`:
  - `pii_key() returns text` — Vault lookup of `'pii_key:' || auth.uid()`,
    raises when missing; execute revoked from every API role.
  - `pii_encrypt(p_plain text) returns bytea` — `strict`, `security definer`,
    `search_path = ''`, `extensions.pgp_sym_encrypt(p_plain, public.pii_key(), 'cipher-algo=aes256, s2k-mode=1')` (D-11).
  - Every function pins `search_path = ''` and qualifies `extensions.`,
    `vault.` and `public.` names.
  - `pii_decrypt(p_cipher bytea) returns text` — the same, `pgp_sym_decrypt`.
  - `handle_new_user() returns trigger` — `security definer`; `vault.create_secret`
    with 32 random bytes (base64) named `pii_key:<uid>`, then
    `insert into public.profiles (user_id)`.
- `pii_triggers.sql`: `after insert on auth.users for each row`.
- `pii_security.sql`: revoke from `public, anon, authenticated`; grant
  `pii_encrypt`/`pii_decrypt` to `authenticated`.

### Migration hand edits (README, "Changing the schema")

- Move column-level grants after the table-level revoke/grant (the generator
  orders them first, and a table `revoke all` wipes them; spike showed a
  second sync then writes them again); `supabase/README.md`, step 3, says so.
- The spike confirmed the sync emits the `auth.users` trigger and the
  `on delete set null (<col>)` FKs, and a second sync leaves them alone.
- Append the backfill (D-13): a key and a profile for every existing
  `auth.users` row without them.

### CI and tooling

- `tool/check_rls.sql`: raises if a `public` table lacks enabled + forced RLS
  or a policy's `qual`/`with_check` is `true`. Run with
  `supabase db query --local -f tool/check_rls.sql` (exits 1 on error).
- `.github/workflows/ci.yml` backend job and `melos run db:test` run it.

### Tests (`supabase/tests/database/`)

- `synced_tables.test.sql`: sign-up of A and B through `auth.users` inserts;
  every table seeded for both; as A (`set local role authenticated` + claims):
  B's rows invisible (`is_empty`), insert with B's `user_id` → RLS 42501,
  update of B's rows returns nothing and B's rows unchanged, moving A's row to
  B → 42501, delete → permission denied; a child pointing at B's parent fails
  the composite FK; `paid_until`/`sms_balance` and reminder delivery columns
  not updatable; `anon` denied on every table; `server_updated_at` set by the
  trigger on insert and update. The generic assertions loop over the table
  list; only `profiles`, the reminder columns and the composite FK are
  hand-written.
- `pii.test.sql`: key and profile (with defaults) exist after sign-up;
  round trip; two encryptions differ; null → null; B cannot decrypt A's
  ciphertext (`Wrong key or corrupt data`); no session → raises; `anon` and
  `public` cannot execute.

### Docs

`BACKEND_SCHEMA.md` (built shape, the decisions above, sign-up trigger,
indexes, policy form, grants), `TRD.md` where it differs,
`IMPLEMENTATION_PLAN.md` M5 items 1 (stays open: RPCs remain) and 2 (key drop
remains), `supabase/README.md` (areas, Vault root key for self-hosters).

## Technical Considerations

- **Security:** forced RLS, tenant-scoped FKs, least-privilege grants,
  security-definer functions with empty `search_path` and revoked execute.
  The sign-up trigger blocks sign-up if it fails (by design: no user without
  a key); verified with a real `/auth/v1/signup` call locally.
- **Performance:** every `pii_*` call reads Vault; slice 2 measures it
  where `sync_pull` calls it.
- **For slice 2:** `profiles` is pushed as a plain UPDATE (no INSERT grant);
  reminder pushes omit the three delivery columns; `server_updated_at` uses
  `now()` (transaction start), so `sync_pull` must not hand out a watermark
  that passes still-running transactions; FINDING-17 (second phone seeding
  the catalogue) meets `unique (user_id, template_key)`.

## Implementation Phases

### Phase 1: Schema and migration

- **Status:** Done
- **Scope:** The `synced` and `pii` areas, the generated migration with its hand edits, applied cleanly and idempotent under a second sync.
- **Files touched:** `supabase/schemas/synced/*.sql`, `supabase/schemas/pii/*.sql`, `supabase/migrations/<stamp>_synced_tables.sql`
- **Acceptance criteria:** `supabase db reset` applies; a second sync writes no migration; `supabase db lint` clean.
- **Validation:** `supabase db reset && supabase db lint --level warning --fail-on error`

### Phase 2: Tests, check, CI and docs

- **Status:** Done
- **Scope:** pgTAP tests, `tool/check_rls.sql` wired into CI and `db:test`, doc updates.
- **Files touched:** `supabase/tests/database/synced_tables.test.sql`, `supabase/tests/database/pii.test.sql`, `tool/check_rls.sql`, `.github/workflows/ci.yml`, `pubspec.yaml` (melos scripts), `docs/BACKEND_SCHEMA.md`, `docs/TRD.md`, `docs/IMPLEMENTATION_PLAN.md`, `supabase/README.md`
- **Acceptance criteria:** all pgTAP tests pass; the check fails on a seeded bad table and passes on the real schema.
- **Validation:** `supabase test db && supabase db query --local -f tool/check_rls.sql`

## Success Criteria

```success-criteria
GOAL: Every synced entity exists in Postgres with forced own-rows RLS, tenant-scoped FKs, least-privilege grants and per-user encrypted personal-data columns, generated from supabase/schemas/ and proven by pgTAP.

SUCCESS CRITERIA:
- The migration applies to a fresh database | verify: supabase db reset
- The SQL linter is clean | verify: supabase db lint --level warning --fail-on error
- schemas/ and migrations/ agree | verify: supabase db schema declarative sync --no-apply && test -z "$(git status --porcelain -- supabase/migrations)"
- pgTAP: isolation per table, anon denied, key and profile after sign-up, round trip, cross-user decrypt fails | verify: supabase test db
- No public table lacks forced RLS or has an open policy | verify: supabase db query --local -f tool/check_rls.sql
- check_rls.sql fails on a bad table | verify: manual 1. create table public.t(x int); 2. run the check, expect exit 1; 3. drop it
- A real sign-up creates the key and the profile | verify: manual 1. curl -X POST local /auth/v1/signup with a test address; 2. select from vault.secrets and public.profiles for that id
- No secrets or hosted refs | verify: melos run secrets

NON-GOALS:
- sync_push / sync_pull, tombstones, purge cron, account_deletions, export/delete functions, key drop
- client_links, clients.email, profiles.portal_enabled
- anything under apps/ or packages/

VERIFICATION COMMAND: supabase db reset && supabase db lint --level warning --fail-on error && supabase test db && supabase db query --local -f tool/check_rls.sql && melos run secrets
```

## Success Metrics

Slice 2 builds `sync_push`/`sync_pull` on these tables without a schema change.

## Dependencies & Risks

- The declarative sync orders column grants before the table revoke (hand fix).
- Hosted projects no longer grant new tables to API roles (explicit grants in the migration).

## References & Research

- `docs/BACKEND_SCHEMA.md` ("Principles", "Synced tables", "Row Level Security", "Personal data, encryption and retention", "Sync support in Postgres")
- `supabase/schemas/waitlist/` (area pattern), `supabase/tests/database/waitlist_retention.test.sql` (pgTAP pattern)
- https://supabase.com/changelog/45329-breaking-change-tables-not-exposed-to-data-and-graphql-api-automatically
- https://supabase.com/docs/guides/database/vault, https://supabase.com/docs/guides/auth/managing-user-data
- https://www.postgresql.org/docs/17/pgcrypto.html
- Decisions are recorded in `BACKEND_SCHEMA.md` and the PR body.
