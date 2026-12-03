---
title: "feat(supabase): export and delete an account"
type: feat
date: 2026-12-03
---

## feat(supabase): export and delete an account - Standard

> **Revised after review (2026-12-03).** The owner reversed the choice to delete the
> auth user from the edge function after the data transaction, and decided the
> audit-log policy:
>
> - `delete_account` now deletes the `auth.users` row itself, in its one
>   transaction. The edge function no longer calls `auth.admin.deleteUser`.
> - `delete_account` also purges the user's `auth.audit_log_entries`, matched
>   by id or address.
>
> Everything below about two steps, a 404 counted as done, half-deleted
> accounts or the audit-log finding is superseded. `docs/TRD.md`, "Account
> export and deletion", describes what was built.

## Overview

M5, backend slice 3 (`docs/IMPLEMENTATION_PLAN.md`, M5: "`export-account` and
`delete-account` functions …"). The spec is `docs/TRD.md`, "Account export and
deletion". The slice is stacked on `feat/m5-sync-rpcs` (#39, on #36), which built
the ten synced tables, the per-user Vault key `pii_key:<user id>`, and
`sync_pull` / `sync_decrypt`.

It delivers four things:

- `account_deletions`: an audit row per deleted account, without personal data.
- `export-account`: a ZIP of the caller's data, decrypted.
- `delete-account`: a recent re-authentication check, then one service-role
  transaction, then the auth user's removal.
- The e-mail-request path: one documented command for the operator.

## Problem Statement / Motivation

GDPR asks for access and erasure without undue delay. Play requires an
account-deletion route that works without the app (`/usun-konto/` promises it
within a month). A self-hoster should get both with the backend rather than
write them. The M7 Settings screens ("Eksportuj dane", "Usuń konto", "export
this client") call these two functions.

## Proposed Solution

### Database (`supabase/schemas/account/`)

- **`account_tables.sql`: `account_deletions`**
  - Columns: `user_id_hash text primary key` (hex `sha256` of the id's text),
    `requested_at timestamptz not null`, `completed_at timestamptz not null`,
    and `reason text` with a check that its length is at most 200. The M7 form
    should send a fixed choice: free text could carry personal data.
  - `completed_at` is when the data transaction ran. In the app path, the auth
    user is removed just after it.
- **`account_security.sql`**
  - RLS is enabled and forced, with no policy.
  - `revoke all` from `anon` and `authenticated`.
  - Both functions: `revoke all … from public, anon, authenticated`, then
    `grant execute … to service_role`, following `pii_security.sql`.
- **`account_functions.sql`**
  - `delete_account(p_user_id uuid, p_reason text default null, p_requested_at timestamptz default now()) returns void`.
    - `security definer`, `search_path = ''`. Postgres owns the Vault table, so
      the function runs as the owner.
    - In one transaction it does the following, in order:
      1. Sets every `pending` reminder of the user to `cancelled`.
      2. Hard-deletes the user's rows from all ten synced tables, children
         first (explicit statements, no loop).
      3. Deletes `vault.secrets` where `name = 'pii_key:' || p_user_id`.
      4. Inserts into `account_deletions`, with `on conflict (user_id_hash) do nothing`.
    - Safe to run again: a retry after a failed auth delete finds nothing and
      keeps the first audit row.
  - `delete_account_by_email(p_email text, p_requested_at timestamptz, p_reason text default 'e-mail request') returns void`.
    - The operator's path.
    - Finds the id in `auth.users` by `lower(email)` and raises P0002 when
      there is no match.
    - It holds exactly three things: the lookup, the `delete_account` call,
      and one `delete from auth.users where id = …`, all in one transaction.
      Moving the app path to an all-SQL delete later is therefore one commit.
    - Run as one command:
      `supabase db query --project-ref <ref> "select public.delete_account_by_email('<address>', '<date of the request>')"`.
- **The migration:** `supabase db schema declarative sync --no-apply --name account_deletion`.

### Edge functions

| Function | Request | Response |
|---|---|---|
| `export-account` | `POST`, `Authorization: Bearer <user access token>`. Body optional: none or `{}` for the whole account, `{"client_id": "<uuid>"}` for one client. | `200 application/octet-stream`, a ZIP (`content-disposition: attachment; filename="rewizyta-YYYY-MM-DD.zip"`). `400 invalid_request`, `401 unauthorized`, `404 not_found` (no such client of the caller's), `405`, `500 server_error`. |
| `delete-account` | `POST`, `Authorization: Bearer <user access token from a password sign-in within the last 5 minutes>`. Body optional: `{"reason": "<at most 200 chars>"}`. | `200 {"status":"deleted"}` after the transaction commits and the auth user is gone. `400 invalid_request`, `401 unauthorized`, `403 reauthentication_required`, `405`, `500 server_error`. |

- **Who the caller is.** `_shared/auth.ts` holds `bearerClaims`.
  - It reads the bearer token and verifies it with `auth.getClaims(token)`.
    Locally that is ES256 against the JWKS.
  - It accepts only `role = 'authenticated'`, a UUID `sub`, and not
    `is_anonymous`.
  - The user id comes only from the verified claims, never from the body.
- **Re-authentication.**
  - The access token's `amr` must hold a `password` entry whose `timestamp` is
    within the last 300 seconds. The clock is injectable.
  - A refresh keeps `amr`'s timestamp and moves `iat`; this was measured
    locally. So `iat` cannot tell a fresh sign-in from a refresh, and `amr` can.
  - A missing or malformed `amr` fails closed.
  - The app signs in again with the password (`signInWithPassword`) and calls
    the function with that session's token.
- **Export.**
  - It runs `sync_pull(null)` as the caller, through a client carrying the
    user's `Authorization` header. That is #39's decrypt path; no second one is
    written.
  - Every table becomes `<table>.json` (pretty-printed) and `<table>.csv`
    (RFC 4180, columns from the first row; an empty table gives `[]` and an
    empty CSV). Soft-deleted rows are kept, because they are data we hold.
  - With `client_id`, the export holds `clients` (that row), plus the
    `equipment`, `appointments`, `visits` and `reminders` with that
    `client_id`, plus the `visit_items` of those visits. If the client is not
    among the caller's rows, the answer is 404.
  - ZIP: `npm:fflate@0.8.2` (`zipSync`, deflate), pinned in `deno.lock`.
- **Delete.**
  1. The function verifies the caller and the re-auth rule.
  2. `rpc('delete_account', {p_user_id, p_reason})` runs with the service-role
     client.
  3. `auth.admin.deleteUser(id)` follows. A `404 user_not_found` counts as
     done, so a retry after a lost answer succeeds.
  4. Then the function answers.
- **Body.** No body, or an empty one, means `{}`. A body that is present but
  not a JSON object is a 400, so a mangled `client_id` never exports the whole
  account.
- **Wiring.** Each function follows the house pattern: `index.ts` (env and
  clients), `handler.ts` (`createExportHandler(deps)` /
  `createDeleteHandler(deps)`), and `handler_test.ts` with fakes.
  - `handler.ts` imports no supabase-js. Its deps are plain functions:
    `verifyToken(token) → claims | null`, `pull(token)`,
    `deleteAccountData(userId, reason)` and `deleteAuthUser(userId)`.
  - `index.ts` builds those functions from the supabase-js clients.
- **Config.** `config.toml` gets `[functions.export-account] verify_jwt = true`
  and the same for `delete-account`, explicitly.

### Not in this slice (listed in the PR)

- The PostHog person delete and Sentry scrubbing.
- The confirmation e-mail. It needs the address captured before deletion, a
  non-waitlist sender secret and Polish copy, so it is a follow-up.
- The app screens (M7).
- Tombstones and the purge.
- Storage objects: no bucket exists (`storage.buckets` is empty), so there is
  nothing to delete.
- `auth.audit_log_entries` keeps the e-mail after `auth.admin.deleteUser`. That
  covers the sign-up, the logins, and the `user_deleted` entry the delete
  itself writes. This was measured locally. It goes to the PR as a finding for
  a human to decide.

## Technical Considerations

- **Atomicity.**
  - The app path has two steps: the SQL transaction, then the auth delete. If
    the second step fails, the account has no rows and no key, but the auth
    user remains. The app retries, and both steps are idempotent.
  - If the app never retries, the runbook lists auth users that have no
    `profiles` row (every sign-up gets one), and the operator finishes them
    with `delete_account_by_email`.
  - A retry after a lost 200 answers 200 only within the 5-minute window.
    After that, the password sign-in fails, because the user is gone. That is
    a contract note for M7: a failed sign-in after a sent delete means
    "deleted".
  - A row a second phone pushes in between (one without personal data, since
    encryption fails with no key) is removed by the auth delete's
    `on delete cascade`.
  - The e-mail path is a single transaction.
- **Tokens outlive the user.** An access token stays valid until `exp` (1 h).
  With the key and the rows gone, `sync_push` fails per row and `sync_pull`
  returns nothing. A second `delete-account` call answers 200.
- **"Cancelled before the delete"** cannot be seen after a hard delete in the
  same transaction. pgTAP records `old.status` in a test-local
  `before delete` trigger on `reminders`.
- **Security.**
  - Both SQL functions are `security definer` with an empty `search_path`, and
    `service_role` is the only role that may execute them. The pgTAP runs them
    `as service_role`.
  - `verify_jwt` stays on. The handler still checks the role and `sub`,
    because the gateway also accepts the legacy anon and service-role JWTs.
- **CSV.** There is no formula escaping. Every value was typed by the
  technician, or rendered from their template; no third party writes data
  yet. Revisit this when the client portal lets a client write.

## Implementation Phases

### Phase 1: account_deletions and the SQL functions

- **Status:** Done
- **Scope:** Adds the `account/` schema area, generates the migration, and adds
  pgTAP for the delete. Covered: no row of the user left in any table that has
  a `user_id` (checked dynamically), the key gone, the hash stored and not the
  id, pending reminders cancelled before the delete, another user untouched, a
  second run harmless, the e-mail path (case-insensitive, unknown address
  raises, auth user gone), and the API roles refused (a call as `authenticated`
  throws 42501).
- **Files touched:** `supabase/schemas/account/account_tables.sql`, `supabase/schemas/account/account_functions.sql`, `supabase/schemas/account/account_security.sql`, `supabase/migrations/<stamp>_account_deletion.sql`, `supabase/tests/database/account_deletion.test.sql`
- **Acceptance criteria:** `supabase db reset` applies; `supabase test db` passes; the RLS check passes; a second declarative sync writes nothing.
- **Validation:** `supabase db reset && melos run db:test && supabase db lint --level warning --fail-on error`

### Phase 2: the edge functions

- **Status:** Done
- **Scope:** First, serve a stub and check that the gateway accepts an ES256
  user token under `verify_jwt`; if it refuses, that is Blocked. Then add
  `_shared/auth.ts` (the verified caller) and the two functions, each
  `index.ts` + `handler.ts` + `handler_test.ts` with fakes.
  - The tests cover the caller: no token, an invalid token, and an anon or
    service-role token.
  - They cover the re-auth rule: fresh, stale, missing `amr`, and a
    non-password method.
  - They cover the export: one success test that unzips the response and
    compares it, CSV quoting (quotes, commas, newlines, null, arrays), and the
    one-client filter (rows, `visit_items`, a foreign id → 404, a malformed
    id → 400).
  - They cover the body: no body → `{}`, not JSON → 400, a reason over 200
    characters → 400.
  - They cover failures: pull, RPC and `deleteUser` → 500, and a 404 from
    `deleteUser` counted as done.
  - Also adds the `config.toml` entries and fflate in `deno.lock`.
- **Files touched:** `supabase/functions/_shared/auth.ts`, `supabase/functions/_shared/http.ts`, `supabase/functions/_shared/supabase_admin.ts`, `supabase/functions/export-account/{index,handler,handler_test}.ts`, `supabase/functions/delete-account/{index,handler,handler_test}.ts`, `supabase/config.toml`, `supabase/deno.lock`
- **Acceptance criteria:** `melos run functions:check` passes. A served run on the local stack works end to end:
  1. Sign up and push rows.
  2. The export is a valid ZIP (`unzip -t`) with decrypted values.
  3. The one-client export holds only that client.
  4. A stale token gets 403.
  5. A fresh sign-in deletes, leaving no row, no key and no auth user.
  6. A legacy anon or service-role JWT gets 401.
- **Validation:** `melos run functions:check`

### Phase 3: docs and the runbook

- **Status:** Done
- **Scope:**
  - `BACKEND_SCHEMA.md`: `account_deletions` as built, the two SQL functions,
    and the e-mail path.
  - `TRD.md`, "Account export and deletion": the request and response shapes,
    the re-auth rule, the two steps and the retry, no storage, the audit-log
    finding, and the e-mail command.
  - `IMPLEMENTATION_PLAN.md`: tick the M5 line (2026-12-03), and narrow the
    Vault line, now that the key drop is done.
  - `supabase/README.md`: the runbook for an e-mail request, and the two
    functions in the table.
- **Files touched:** `docs/BACKEND_SCHEMA.md`, `docs/TRD.md`, `docs/IMPLEMENTATION_PLAN.md`, `supabase/README.md`
- **Acceptance criteria:** the docs describe what was built. `melos run secrets` shows hits only under the git-ignored `supabase/.temp/`.
- **Validation:** `melos run secrets` — manual: check that the hits are only under `supabase/.temp/`

## Success Criteria

```success-criteria
GOAL: An authenticated technician can export their decrypted data as a ZIP (whole account or one client) and delete their account after a fresh password sign-in. The operator can run the same deletion for an e-mail request with one command. Every step is covered by pgTAP and handler tests.

SUCCESS CRITERIA:
- account_deletions exists, with RLS forced, no policy and no API grants; the migration is generated and in sync | verify: supabase db reset && supabase db query --local -f tool/check_rls.sql && supabase db schema declarative sync --no-apply && test -z "$(git status --porcelain -- supabase/migrations)"
- pgTAP proves: no row left, key gone, hash not id, reminders cancelled before the delete, other user untouched, re-run safe, the e-mail path, and the API roles refused | verify: supabase test db
- The database lint is clean | verify: supabase db lint --level warning --fail-on error
- Both handlers' tests pass: unauthenticated, re-auth, one-client filter, failure paths | verify: cd supabase && deno task check
- An end-to-end run on the local stack (served functions) exports a valid ZIP and deletes the account | verify: manual 1. supabase functions serve 2. sign up, push rows with sync_push 3. POST export-account, then unzip -t, and grep a decrypted name 4. POST with client_id; only that client's rows 5. POST delete-account with a refreshed old token → 403; after a fresh sign-in → 200 6. query: no rows, no pii_key, no auth.users row, one account_deletions row
- The repo stays clean of secrets and personal data | verify: manual 1. melos run secrets 2. confirm every hit is under supabase/.temp/

NON-GOALS:
- PostHog person deletion, Sentry scrubbing, the confirmation e-mail, purging auth.audit_log_entries
- App screens (M7), tombstones and the purge cron
- Storage object deletion (no bucket exists)

VERIFICATION COMMAND: supabase db reset && supabase test db && supabase db query --local -f tool/check_rls.sql && supabase db lint --level warning --fail-on error && (cd supabase && deno task check)
```

## Success Metrics

- 0 rows of a deleted user remain in any `public` table with a `user_id`, and
  no `pii_key:<id>` remains in Vault (pgTAP).
- An e-mail request is one command.

## Dependencies & Risks

- **Stacked** on #39 and #36. A change there means a rebase here.
- **`verify_jwt` with ES256 tokens.** The served run checks that the gateway
  accepts them. If it does not, report it rather than switch the flag off.
- **`fflate` runs in the edge runtime as well as in Deno 2.9.7.** The served
  run proves it with `unzip -t`.
- **The hosted `postgres` role must be able to delete from `vault.secrets` and
  `auth.users`.** Both hold locally. The runbook says to check before the first
  e-mail request.

## References & Research

- `supabase/schemas/synced/synced_functions.sql` (`sync_pull`, `sync_decrypt`), `supabase/schemas/pii/pii_functions.sql` (`handle_new_user`, the key name)
- `supabase/functions/waitlist-confirm/` (the handler pattern), `supabase/functions/_shared/http.ts`, `supabase/functions/_shared/supabase_admin.ts`
- Supabase docs: functions auth (`verify_jwt` on for user-facing functions); `auth.getClaims` (verifies against the JWKS for asymmetric keys); managing user data (a direct delete from `auth.users` is allowed; access tokens stay valid until `exp`).
- Related PRs: #36, #39, #37 (auth: e-mail and password, codes rather than links)
