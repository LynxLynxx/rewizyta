---
title: "feat(supabase): add the sync_push and sync_pull RPCs"
type: feat
date: 2026-12-03
---

## feat(supabase): add the sync_push and sync_pull RPCs - Standard

## Overview

M5 item 1, the last server half (`docs/IMPLEMENTATION_PLAN.md`): the two RPCs
the phone syncs through, built to the wire contract in `docs/BACKEND_SCHEMA.md`,
"Sync support in Postgres". Stacked on slice 1 (#36), which built the ten
synced tables, forced RLS, the column grants, `pii_encrypt` / `pii_decrypt`
and `reminders_check_phone_write()`. The app lane builds `SyncService` against
the same contract in parallel.

## Problem Statement / Motivation

The server has the tables but no way in: the app's outbox has nowhere to push
and a new phone nothing to pull. The contract is fixed; this slice makes
Postgres honour it, including the two things a naive upsert gets wrong: one bad
row must not fail the call, and a pull must not skip a row of a transaction
that was still open.

## Proposed Solution

Declarative schema in `supabase/schemas/synced/` (functions in
`synced_functions.sql`, grants in `synced_security.sql`), then one generated
migration (`supabase db schema declarative sync --no-apply --name sync_rpcs`).

### `sync_push(changes jsonb) returns jsonb`

`security invoker`, `set search_path = ''`, `set timezone = 'UTC'`, VOLATILE.

- Raises 28000 without a session.
- `set constraints all immediate`, then walks a fixed table list parents first:
  trades, service_types, clients, equipment, appointments, visits,
  visit_items, reminders, devices, profiles. Request keys are never used as
  identifiers; unknown keys are ignored. A row whose parent is missing becomes
  a rejected 23503 instead of failing the commit. Ends with `set constraints
  all deferred` (every FK is `initially deferred`), so the rest of the caller's
  transaction behaves as before.
- Per table, once per call: its bytea columns and the columns the caller may
  INSERT and UPDATE, from `pg_attribute` (so an unknown row key is never
  passed to `has_column_privilege`) minus `server_updated_at`.
- Each row in its own `begin … exception when others` block. A caught error
  appends `{id, code: sqlstate, message: sqlerrm}` to `rejected.<table>`;
  `id` is the row's raw `id` JSON (never cast, so `"abc"` or a missing id
  cannot raise inside the handler), or the caller's user id for `profiles`.
  Both response keys are always present, `{}` when empty.
- Per row:
  1. `user_id` forced to `auth.uid()`; `updated_at` required (else 23502).
  2. `select to_jsonb(t) … where <key> = $1 for no key update`, the key being
     `id` (`user_id` for profiles). RLS hides another account's row.
  3. Only when the row will be written: every `bytea` column present in the
     row is personal data, replaced by `pii_encrypt(value)` (lat/lng and
     home_lat/home_lng validated through `double precision` first) before the
     row is read as a record.
  4. Not found → `insert` of the present columns the caller may INSERT
     (`has_column_privilege`), never `server_updated_at`. Another account's
     id fails on the primary key (23505) whatever its `updated_at`: no
     ordering oracle, nothing of that row read.
  5. Found and incoming newer → for reminders, a refused change (server copy
     not pending, new status not pending/cancelled, or kind changed) is
     `stale`; otherwise `update` of the present columns the caller may UPDATE.
     Profiles' server-owned columns and reminders' delivery columns fall out
     because the caller holds no grant on them.
  6. Found and incoming older → `stale` (the locked server row, decrypted).
     Equal → nothing.

### `sync_pull(since timestamptz) returns jsonb`

`security invoker`, `set search_path = ''`, `set timezone = 'UTC'`, VOLATILE.

- Raises 28000 without a session, and `0A000` unless
  `transaction_isolation` is read committed (the server_now argument needs a
  fresh snapshot after the watermark).
- `server_now := public.sync_watermark()` before the first data read.
- For each of the ten tables: every row with `since is null or
  server_updated_at > since` (RLS: the caller's), through
  `public.sync_decrypt`, as `changes.<table>` (`[]` when none).

### Helpers

- `sync_decrypt(p_table text, p_row jsonb) returns jsonb`, security invoker:
  the stored row's JSON with every bytea column decrypted (the four
  coordinates as numbers) and `server_updated_at` removed. Shared by pull and
  `stale`. Raises for a table outside the ten.
- `sync_watermark() returns timestamptz`, security definer: `min(xact_start)`
  over `pg_stat_activity` for this database, minus 5 seconds, after
  `pg_stat_clear_snapshot()`. Raises 42501 when its owner lacks
  `pg_read_all_stats`, so a misconfigured host fails the pull rather than
  skipping rows.
- Grants: execute for `authenticated` only on all four; revoked from public,
  anon, service_role.

### The server_now argument (to BACKEND_SCHEMA.md)

A row the pull's data reads cannot see was written by a transaction W that
had not committed when the read's snapshot was taken (read committed: each
statement in a VOLATILE function takes a new snapshot, after the watermark
read). Its stamp is W's transaction start S. If W started after the watermark
read, S > the pull's own start ≥ `server_now`. Otherwise W was open at the
watermark read, so its `xact_start` = S was in `pg_stat_activity` (commit
clears `xact_start` only after the transaction is visible, xact.c), and
`server_now` ≤ S − 5 s < S. The next pull (`>`) gets the row. Residual: a
backend fixes `now()` when a statement arrives, slightly before
`StartTransaction` publishes it; the margin covers that gap. Ceiling: a
transaction left open holds `server_now` back, so pulls overlap (never skip).
Prepared transactions are off (`max_prepared_transactions = 0`).

## Technical Considerations

- **Security:** invoker functions under forced RLS; the only definer is the
  watermark, which reads no user data. Table names from a fixed list, column
  names from the catalogue, values through `using`. Rejected messages are
  SQLERRM only (no DETAIL with values). The cross-tenant test is the one that
  matters most.
- **Performance:** dynamic SQL per row (catalogue lookups once per table);
  measured in Phase 1 on a large account against `authenticated`'s 8 s
  `statement_timeout` (first push and first pull). The number goes into the PR
  and to the app lane as a push batch limit.
- **Rule 12:** a key the phone leaves out keeps the server's value (update) or
  the default (insert), so a column added later does not break the previous
  build.
- **pg-safeupdate** is loaded for PostgREST sessions: every update carries a
  WHERE clause.

## Implementation Phases

### Phase 1: Functions, migration and pgTAP

- **Status:** Done
- **Scope:** The four functions and their grants in `schemas/synced/`, the generated migration, `sync.test.sql` covering every case in the brief plus: no session (28000), missing `updated_at` and malformed or missing id rejected beside a good row, unknown table and row keys ignored, explicit null clears a column while an absent key keeps it, a child pointing at another account's parent (23503), a refused new reminder rejected (42501), both response keys present, `server_now <= now() - 5 s`, the watermark owner holds `pg_read_all_stats`, `sync_decrypt` refuses other tables. Then the large-account timing.
- **Files touched:** `supabase/schemas/synced/synced_functions.sql`, `supabase/schemas/synced/synced_security.sql`, `supabase/migrations/<stamp>_sync_rpcs.sql`, `supabase/tests/database/sync.test.sql`
- **Acceptance criteria:** reset applies; a second sync writes nothing; lint clean; all pgTAP passes; first push and pull of a large account under 8 s.
- **Validation:** `supabase db reset && supabase db lint --level warning --fail-on error && melos run db:test`

### Phase 2: Docs, concurrency proof and measurement

- **Status:** Not started
- **Scope:** BACKEND_SCHEMA.md (built behaviour, pinned details, the server_now argument), TRD.md only where it contradicts the contract, IMPLEMENTATION_PLAN.md M5 item 1; the two-session psql run (steps in Success Criteria).
- **Files touched:** `docs/BACKEND_SCHEMA.md`, `docs/TRD.md`, `docs/IMPLEMENTATION_PLAN.md`
- **Acceptance criteria:** docs agree with the code; the two-session run shows the row reaching the second pull.
- **Validation:** `manual the two-session run under Success Criteria`

## Success Criteria

```success-criteria
GOAL: sync_push and sync_pull implement the wire contract in docs/BACKEND_SCHEMA.md on the slice-1 tables, proven by pgTAP and a two-session run.

SUCCESS CRITERIA:
- The migration applies to a fresh database | verify: supabase db reset
- The SQL linter is clean | verify: supabase db lint --level warning --fail-on error
- schemas/ and migrations/ agree (after the migration is committed) | verify: n=$(ls supabase/migrations | wc -l) && supabase db schema declarative sync --no-apply && test "$(ls supabase/migrations | wc -l)" = "$n"
- pgTAP: round trip per table with ciphertext at rest, LWW both ways and equal, user_id forced, cross-tenant id rejected without leaks, reminder rules, profile server-owned columns, bad row and orphan rejected while the rest applies, soft-deleted rows pulled, since = null pulls everything, privileges | verify: supabase test db
- No public table lacks forced RLS | verify: supabase db query --local -f tool/check_rls.sql
- A row of a transaction open during a pull reaches the next pull | verify: manual 1. session 1 begins and pushes a client as A; 2. session 2 pulls as A and keeps server_now; 3. session 1 commits; 4. session 2 pulls since server_now and gets the client
- A large first push and pull fit in the 8 s statement_timeout | verify: manual 1. seed a large account through sync_push as authenticated; 2. time sync_pull(null); 3. record both numbers in the PR
- No secrets or hosted refs | verify: melos run secrets

NON-GOALS:
- tombstones, purged, the purge cron
- export and delete
- anything in apps/ or packages/

VERIFICATION COMMAND: n=$(ls supabase/migrations | wc -l) && supabase db schema declarative sync --no-apply && test "$(ls supabase/migrations | wc -l)" = "$n" && supabase db reset && supabase db lint --level warning --fail-on error && supabase test db && supabase db query --local -f tool/check_rls.sql && melos run secrets
```

## Success Metrics

The app lane's `SyncService` pushes and pulls against this without a server
change.

## Dependencies & Risks

- Stacked on #36; retarget to `main` after it merges.
- Hosted `postgres` must hold `pg_read_all_stats` (it does locally); the
  watermark fails closed without it. Human check on staging and production.
- A long-open transaction anywhere in the database widens every pull's
  overlap until it ends.

## References & Research

- Contract: `docs/BACKEND_SCHEMA.md`, "Sync support in Postgres"
- Slice 1: #36, `docs/plan/2026-12-03-feat-synced-tables-rls-encryption-plan.md`
- PG 17 `src/backend/access/transam/xact.c` (`StartTransaction`, `CommitTransaction`), `src/backend/tcop/postgres.c`
- https://www.postgresql.org/docs/17/sql-set-constraints.html, https://www.postgresql.org/docs/17/plpgsql-control-structures.html, https://www.postgresql.org/docs/17/monitoring-stats.html, https://docs.postgrest.org/en/stable/references/transactions.html
