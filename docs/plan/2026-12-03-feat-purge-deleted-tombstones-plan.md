---
title: "feat(supabase): purge soft-deleted rows after 30 days with tombstones"
type: feat
date: 2026-12-03
---

## feat(supabase): purge soft-deleted rows after 30 days with tombstones - Standard

## Overview

M5, backend slice 4 (`docs/IMPLEMENTATION_PLAN.md`, M5: "`purge-deleted` nightly cron
(30 days) + `tombstones`; `sync_push` rejects tombstoned ids; phone-side purge"), the server
half. Stacked on `feat/m5-account-export-delete` (#41, on #39, on #36). The phone half
(applying `purged`, the phone's own purge) is a later app slice that builds against the
contract committed first on this branch (3158ec5, `docs/BACKEND_SCHEMA.md`, "Sync support in
Postgres").

It delivers:

- `tombstones`: the id, owner, table and time of every row the server physically removed.
- `purge_deleted()`: a nightly `pg_cron` job that hard-deletes rows soft-deleted more than 30
  days ago, reminders past 12 months, and audit-log entries past 30 days.
- `sync_push` refuses a tombstoned id and returns it under `purged`; `sync_pull` returns the
  caller's tombstones since the cursor under `purged`.
- Indexes on the six foreign-key columns the cascades scan without one.

## Problem Statement / Motivation

`BACKEND_SCHEMA.md` ("Retention and purge") promises that soft-deleted rows live 30 days and
reminders 12 months; nothing enforces it, so a forgotten client's data stays forever. Once rows
are physically deleted, a phone that was offline must learn which ids went (or it keeps
orphans), and must not push them back. `delete_account`'s audit-log purge also relies on a
nightly 30-day backstop that does not exist yet.

## Proposed Solution

All schema in `supabase/schemas/synced/` (tombstones are part of sync), one generated
migration `*_purge_deleted.sql`.

### `tombstones` (`synced_tables.sql`, `synced_security.sql`, `synced_indexes.sql`)

```sql
create table public.tombstones (
  id uuid primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  entity text not null,
  purged_at timestamptz not null default now()
);
```

- RLS enabled and forced; policy `"tombstones: own rows"` `for select to authenticated using
  (user_id = (select auth.uid()))`; `revoke all … from anon, authenticated`; `grant select …
  to authenticated`.
- Index `tombstones_user_id_purged_at_idx (user_id, purged_at)` for the pull.
- `on delete cascade` from `auth.users`: tombstones never outlive the account.

### Tombstone trigger (`synced_functions.sql`, `synced_triggers.sql`)

- `tombstone_purged_row()` (invoker, `search_path = ''`, like `set_server_updated_at`; it
  inserts into a forced-RLS table with only a select policy, so only a BYPASSRLS role such as
  `postgres` gets through, which is the only role that purges): `insert into public.tombstones (id, user_id, entity) values
  (old.id, old.user_id, tg_table_name) on conflict (id) do nothing; return null;`
  (`on conflict` so an id reused across accounts can never fail the night's job).
- `create trigger tombstone_purged_row after delete on public.<t> for each row when
  (current_setting('rewizyta.purging', true) = 'on') execute function …` on the nine tables
  except `profiles`.
- FK cascades are ordinary deletes on the child table, so cascaded children fire it too.
- The flag is set only by `purge_deleted()`, with `set_config('rewizyta.purging', 'on', true)`
  at its start and `'off'` at its end (a function `SET` clause on a custom parameter is refused
  for `postgres`): `delete_account` queues no trigger event and writes no tombstone, even later
  in the same transaction.

### `purge_deleted()` (`synced_functions.sql`, `synced_security.sql`, new `synced_cron.sql`)

`language sql`, volatile, `security invoker`, `set search_path = ''`, the flag switched on and
off with `set_config`. Separate statements (a volatile function takes a fresh snapshot per statement; the
cascades of each finish before the next):

1. `clients` with `deleted_at < now() - interval '30 days'` (cascades to equipment,
   appointments, visits, visit_items, reminders; set-null on nothing here).
2. `equipment`, 3. `appointments`, 4. `visits`, 5. `visit_items`, same rule.
6. `reminders`: the same rule, or `send_at < now() - interval '12 months'`, any status (`send_at` is never null and is when the message went or was due; `created_at` would purge a reminder scheduled more than a year ahead).
7. `devices`, same rule.
8. `service_types`, same rule, and no `equipment` row (any state) still points at it: the
   no-action key would fail at commit and roll back the whole night.
9. `trades`, same rule (sets `service_types.trade_id` null).
10. `auth.audit_log_entries` with `created_at < now() - interval '30 days'`, last: a missing
    privilege fails the whole job, which is all or nothing.

- Grants: `revoke all … from public, anon, authenticated, service_role`, cron only, like `waitlist_purge()`.
- Cron: `select cron.schedule('purge-deleted', '0 3 * * *', 'select public.purge_deleted()');`
  03:00 UTC, after the 02:30 waitlist purge; runs as `postgres`.
- Set-null actions (`visits.appointment_id`, `reminders.equipment_id` / `appointment_id`,
  `service_types.trade_id`) are updates: they bump `server_updated_at` but not `updated_at`, and
  the phone clears the same links with its own FK actions when it deletes the parent.

### `sync_push` (`synced_functions.sql`)

After the existing `select … for no key update` (so a purge that held the row has committed and
the next statement's snapshot sees its tombstone), before the `updated_at` check:

```sql
if v_old is null and exists (select 1 from public.tombstones where id = (v_in ->> 'id')::uuid) then
  v_purged := v_purged || jsonb_build_object(v_table,
    coalesce(v_purged -> v_table, '[]') || to_jsonb((v_in ->> 'id')::uuid));
  continue;
end if;
```

The `updated_at` required check moves after the lock and this check (a tombstoned id without
`updated_at` must be `purged`, not `rejected`). Return
`jsonb_build_object('stale', …, 'rejected', …, 'purged', v_purged)`. The lookup is under RLS:
another account's tombstone is invisible, so that id reads as new (nothing leaks).

### `sync_pull` (`synced_functions.sql`)

The same dynamic statement (one snapshot) also selects
`(select coalesce(jsonb_object_agg(entity, ids), '{}') from (select entity, jsonb_agg(id order
by id) ids from public.tombstones where purged_at > $1 group by entity) p)`; `since = null`
gives `{}` (`> null`). Return `{server_now, changes, purged}`.

Watermark: `purged_at` is the purge transaction's `now()` (its `xact_start`), exactly as
`server_updated_at`, so the existing argument covers tombstones: a tombstone the pull cannot see
was written by a transaction open at the watermark read, so `server_now` is at least 5 s before
its `purged_at`. Checked: the cron job's backend shows its `xact_start` under the database's
`datname` in `pg_stat_activity`.

### FK indexes (`synced_indexes.sql`)

`appointments (client_id)`, `reminders (client_id)`, `reminders (equipment_id)`,
`reminders (appointment_id)`, `visits (appointment_id)`, `visit_items (equipment_id)`, single-column like `equipment_client_id_idx`,
each shown used by `explain (generic_plan)` of the RI-shaped
`delete from … where user_id = $1 and x_id = $2`.

### Tests (`supabase/tests/database/purge.test.sql`, updates elsewhere)

New file:
- catalog: RLS forced, one select policy, `authenticated` select only, no insert/update/delete,
  `anon` nothing; API roles and `service_role` cannot execute `purge_deleted()`; the cron job
  exists with its schedule.
- in each of the nine tables, a row soft-deleted 31 days ago is purged with a tombstone naming
  its table; 29 days and live rows stay.
- a purged trade clears `service_types.trade_id`; a purged equipment clears a reminder's
  `equipment_id` (the reminder rules pass for `postgres`).
- a purged client's equipment, visits, visit_items, appointments and reminders each get a
  tombstone; a set-null child (a visit of another client pointing at a purged appointment)
  stays with the link cleared.
- a soft-deleted service type still used by live equipment stays; one whose only equipment is
  purged in the same run goes (client + service type both > 30 days).
- reminders: `send_at` 13 months ago purged (tombstone), 11 months stays.
- audit log: an entry 31 days old goes, 29 days stays.
- push: a tombstoned default-catalogue (v5) id comes back in `purged` too; a tombstoned id comes back in `purged` (also without `updated_at`), never in
  `stale`/`rejected`, and nothing is written; B pushing A's purged id is not told about it.
- pull: `purged` since a cursor before the purge; nothing at `since = now()`; `{}` for `null`;
  B never sees A's tombstones.
- `delete_account` after `purge_deleted()` in the same transaction: the flag is reset, no
  tombstone is written, and A's existing tombstones are gone.

Updates: `sync.test.sql` exact push responses gain `"purged": {}`;
`account_deletion.test.sql` seeds a tombstone per account and lists `tombstones` among the
`user_id` tables.

### Contract amendments (from the flow review)

`BACKEND_SCHEMA.md`, "Sync support in Postgres", gains for the phone half: a row whose link
the phone's set-null cleared has its pending outbox entry rewritten from the row as it now
stands (else it is rejected 23503 forever); a null cursor assumes empty tables; a
deliberate re-add of a purged default takes a v4 id; a local row still pointing at a
purged service type (no delete action) must be resolved before the service type is deleted.

### Docs

- `BACKEND_SCHEMA.md`: principles ("nothing is physically deleted" → the two exceptions),
  entity overview (`tombstones` remote-only), `tombstones` section (built, kept as long as the account),
  retention (built; reminders aged by `send_at`), "The server's side" (the push check, the pull key, the
  watermark for tombstones), the FK index list, the stale "purge slice will add" lines.
- `TRD.md`: overview diagram `03:00Z purge_deleted()`, Push/Pull paragraphs, the audit-log
  backstop and index lines in "Account export and deletion".
- `IMPLEMENTATION_PLAN.md`: M5 line narrowed to the phone half (2026-12-03), the account line's
  "comes with the purge slice", V1 "reminders 12-month purge" marked done.
- `supabase/README.md`: the audit-log privilege check already covers the purge; mention the cron.

## Technical Considerations

- **Concurrency.** A push and the purge on the same row: the push's row lock waits for the
  purge, then its tombstone check sees the commit; if the push locked first, the purge's delete
  re-checks `deleted_at` on the updated row (READ COMMITTED) and skips a restored row. Anything
  that aborts the purge (a deadlock with a push, a push adding equipment to a soft-deleted
  service type between the guard and the commit) rolls back the whole night, and the next night
  retries; the job is all or nothing, as the brief asks for one nightly job.
- **Performance.** Cascades look up children by FK; the six new indexes remove the sequential
  scans #41 measured (2.9 s → 1.6 s for 15,000 rows in `delete_account`).
- **Security.** Cron only; tombstones hold no personal data; RLS on the pull and push lookups.
- **Expand only.** New table, new key in both responses (older builds ignore it). No build
  that syncs has shipped yet, so no older phone meets a purge.

## Success Criteria

```success-criteria
GOAL: The nightly purge removes rows past retention with a tombstone for each, account deletion writes none, and both sync RPCs report purged ids to the phone.

SUCCESS CRITERIA:
- The migration applies from scratch and every pgTAP test passes | verify: supabase db reset && melos run db:test
- schemas/ and migrations/ agree: a second sync writes no migration | verify: supabase db schema declarative sync --no-apply --name noop 2>&1 | grep -qi 'no schema changes'
- The linter reports no new error | verify: supabase db lint --level error
- The cascades use the new indexes | verify: manual 1. Run explain (generic_plan) of the RI-shaped delete for each of the six FK columns. 2. Each plan shows an Index Scan or Bitmap Index Scan on the new index.
- The cron backend publishes xact_start under the database | verify: manual 1. Schedule a one-off job that runs pg_sleep(5). 2. Within it, select datname, xact_start from pg_stat_activity shows the job with a non-null xact_start in the postgres database. 3. Unschedule it.
- No secret or real personal data is committed | verify: melos run secrets

NON-GOALS:
- Applying `purged` on the phone and the phone's own 30-day purge (the app slice).
- Expiring tombstones.
- Purging `profiles` (it goes only with the account).

VERIFICATION COMMAND: supabase db reset && melos run db:test && supabase db lint --level error && melos run secrets
```

## Success Metrics

The night's job runs in seconds on the local stack with thousands of purgeable rows, and a
pull after it carries every removed id.

## Dependencies & Risks

- Stacked on #41; merge after it. If #41 moves, merge it in and keep this migration's
  timestamp after `20261203135846_account_deletion.sql`.
- Hosted: `postgres` must hold DELETE on `auth.audit_log_entries` (README's existing privilege
  query); without it the whole night's purge fails. `pg_cron` is already enabled (waitlist).
- Open question for the owner: reminders are aged by `send_at`; confirm, or name another column.

## References & Research

- Pattern: `supabase/schemas/waitlist/waitlist_functions.sql` (`waitlist_purge`),
  `waitlist_cron.sql`, `waitlist_security.sql`.
- Sync: `supabase/schemas/synced/synced_functions.sql` (`sync_push`, `sync_pull`,
  `sync_watermark`).
- Account deletion: `supabase/schemas/account/account_functions.sql`.
- PG 17 docs: trigger-definition ("referential actions … fire triggers"), sql-createtable
  ("Referential actions other than the NO ACTION check cannot be deferred"), sql-createtrigger
  (WHEN on AFTER triggers queues no event), xfunc-volatility (fresh snapshot per statement),
  sql-createfunction (SET clause restored on exit).
- Related PRs: #36, #39, #41.
