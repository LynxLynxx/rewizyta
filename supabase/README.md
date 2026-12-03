# supabase/

The backend. Everything a self-hoster needs is in this folder:

| Path | Contents |
|---|---|
| `schemas/` | The database as `migrations/` leaves it, written declaratively: `_globals/` (extensions) and one folder per area (`keepalive/`, `waitlist/`, `synced/` for the tables the phone syncs, `pii/` for the per-user data key and `pii_encrypt`/`pii_decrypt`, `account/` for account deletion), split by kind into `<area>_tables.sql`, `_functions.sql`, `_triggers.sql`, `_security.sql` (RLS, policies, grants), `_indexes.sql` and `_cron.sql`. Read this to see what is deployed. |
| `migrations/` | Plain SQL, applied in filename order by `supabase db push` / `supabase db reset`. Generated from `schemas/` (see "Changing the schema"). The target schema, including tables not built yet, is in [`../docs/BACKEND_SCHEMA.md`](../docs/BACKEND_SCHEMA.md). |
| `functions/` | Edge functions (Deno/TypeScript). Now: `waitlist-signup`, `waitlist-confirm`, `waitlist-unsubscribe`, and `export-account` and `delete-account`, which the app calls with the user's session. Later: `send-due-reminders` (daily cron), `send-pending-sms`, `sms-webhook`. Shared code (e-mail adapters, HTTP helpers) under `functions/_shared/`. |
| `tests/` | pgTAP tests for the SQL side (RLS, grants, functions), run by `supabase test db`. |
| `deno.json` | fmt, lint and test settings for the functions; `deno task check` runs them all. |
| `config.toml` | Committed. Local ports, auth settings, cron schedules. Hosted projects are configured in the dashboard; CI does not push this file. |
| `seed.sql` | Optional dev data. Never real client data. |

## Local setup

Run the CLI from the repository root; it finds this folder by itself.

```bash
brew install supabase/tap/supabase      # or: npm i -g supabase
supabase start                          # Postgres + Auth + Studio in Docker
supabase db reset                       # applies migrations/ and seed.sql
```

Copy `.env.example` to `.env` and put the local URL and anon key from
`supabase status` into it. The app reads them with `--dart-define-from-file`.

Edge functions read their secrets from `functions/.env` (git-ignored):

```bash
cp supabase/functions/.env.example supabase/functions/.env   # EMAIL_PROVIDER=console
supabase start                          # serves every function at http://127.0.0.1:54321/functions/v1/
docker logs -f supabase_edge_runtime_rewizyta   # the console adapter prints each mail here
```

Checks (both also run in CI):

```bash
melos run functions:check   # deno fmt, lint, type check, unit and contract tests (needs Deno 2)
melos run db:test           # pgTAP tests, then tool/check_rls.sql, against the running local database
```

Personal-data columns are encrypted with per-user keys kept in Supabase Vault,
which encrypts them in turn with the project's root key. A self-hoster backs
that root key up with the database: a restore without it cannot decrypt any
user's data.

`sync_pull` takes its `server_now` from `pg_stat_activity` through
`sync_watermark()`, whose owner (`postgres`) must be a member of
`pg_read_all_stats` to see other sessions. The local stack grants it; check a
hosted or self-hosted database with
`select pg_has_role('postgres', 'pg_read_all_stats', 'usage')`. Without it every
pull fails (42501) rather than risk skipping rows.

`purge_deleted()` runs every night at 03:00 UTC (`pg_cron` job `purge-deleted`,
as `postgres`). It deletes rows soft-deleted more than 30 days ago, reminders
past 12 months and auth audit entries past 30 days, all in one transaction, so
one missing privilege fails the whole night. It runs as `postgres` against
tables with RLS forced, so `postgres` must bypass RLS, or it deletes nothing.
Check a hosted or self-hosted database once with
`select rolbypassrls and has_table_privilege('postgres', 'auth.audit_log_entries', 'delete')
from pg_roles where rolname = 'postgres'` (the audit privilege is also checked
before the first account deletion, below), and read failed runs with
`select status, return_message, start_time from cron.job_run_details where jobid =
(select jobid from cron.job where jobname = 'purge-deleted') order by start_time desc limit 5`.

## Changing the schema

Edit `schemas/`, then let the CLI write the migration. Remote databases only
ever run `migrations/`; edits made in Studio or by hand never reach git.

```bash
supabase db schema declarative sync --no-apply --name <what>   # writes migrations/<timestamp>_<what>.sql
supabase db reset && supabase test db
```

1. The CLI stamps the `YYYYMMDDHHMMSS` prefix. Never type one by hand.
2. Read the generated SQL. Drop anything unrelated to your change, and check
   expand/contract: nothing the previous app release still uses may be dropped
   or renamed.
3. Add what the diff cannot see: **data**. `schemas/` must not hold data
   statements (the sync refuses them), so seed rows such as
   `insert into public.keepalive default values` and backfills are written by
   hand into the migration. Everything else is generated: tables, functions with
   `security definer` and `set search_path`, RLS including `force`, policies,
   grants and revokes on tables and functions, default privileges, `comment on`
   and `cron.schedule` jobs. One exception: the generator writes column-level
   grants (`grant update (col, …)`) before the table's `revoke all`, which
   wipes them, so a second sync writes them again. Move them below the table
   grant by hand (`*_synced_tables.sql` shows it).
4. Commit the schema files and the migration together. CI runs the same sync
   and fails if it writes a migration, so `schemas/` and `migrations/` cannot drift.

Not `supabase db diff`: with pg-delta on (`[experimental.pgdelta]` in
`config.toml`), it compares `migrations/` with the running local database and
ignores `schemas/`. The sync reads every file under `schemas/` in any order.
`schema_paths` in `config.toml` gives the load order for the legacy engine,
`supabase db diff --use-migra`, which misses `force` RLS, function grants,
`search_path`, comments, default privileges and cron jobs, so don't write
migrations with it.

## Hosted environments

| Target | Project | Deployed by |
|---|---|---|
| staging | free tier, EU region | `.github/workflows/deploy-supabase.yml` on every merge to `main` that touches this folder |
| production | Pro (or self-hosted), EU region | the same workflow on a `v*` tag, after approval on the `production` GitHub environment |

The workflow runs `supabase link`, `supabase db push` and `supabase functions
deploy`. It needs `SUPABASE_ACCESS_TOKEN`, `SUPABASE_PROJECT_REF` and
`SUPABASE_DB_PASSWORD` as secrets on the GitHub environment; the keepalive job
reads `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` from `staging` and
`production-keepalive`. Nothing is
stored at repository level. Function secrets are set once per project by hand; `functions/.env.example`
lists and explains every name:

```bash
supabase secrets set --project-ref <ref> \
  EMAIL_PROVIDER=brevo BREVO_API_KEY=xkeysib-... \
  WAITLIST_SITE_URL=https://<waitlist-domain> WAITLIST_FROM_EMAIL=<sender on a verified domain> \
  WAITLIST_IP_SALT="$(openssl rand -base64 32)"
```

The waitlist functions are public (`verify_jwt = false` in `config.toml`,
which `supabase functions deploy` honours); they check the origin, the input
and the rate limits themselves.

CI applies every migration to a fresh database on each pull request, so a
migration that does not apply cannot reach `main`.

`export-account` and `delete-account` keep `verify_jwt = true`. The gateway
also passes the legacy anon and service-role JWTs and a bare `apikey`, so both
functions check that the caller is a signed-in user (`functions/_shared/auth.ts`).

## Deleting an account on request

`/usun-konto/` lets a technician ask for deletion by e-mail, without the app.
We promise it within a month, and the data is gone from backups within 30 days
(`docs/TRD.md`, "Account export and deletion").

1. Reply to the address on the account, never to another one, and ask it to
   confirm. Delete only after the confirmation comes back from that address.
   Never ask for the password or ID documents.
2. Within a month of the request, run one command as the project's `postgres`
   (`supabase login` first, with an access token for the project):

   ```bash
   supabase db query --project-ref <ref> \
     "select public.delete_account_by_email('<address>', '<YYYY-MM-DD the request arrived>')"
   ```

   - In one transaction, the same `delete_account` the app's
     `delete-account` runs, it:
     - cancels the account's pending reminders;
     - deletes its rows in every synced table;
     - drops its Vault key;
     - deletes the auth user;
     - deletes its entries in `auth.audit_log_entries`;
     - records the hash of its id with both dates in `account_deletions`.
   - The address matches whatever its case. An error
     `no account has this address` (P0002) means nothing was deleted.
   - Locally, use `--local` in place of `--project-ref <ref>`.
   - So far the command has only been run with `--local`. The
     `--project-ref` form goes through the Management API (CLI 2.118). Confirm
     it on staging with the privilege check below before the first real
     request.
3. Reply that it is done. Keep no other record: `account_deletions` holds the
   hash and the dates.

Before the first deletion on a project, by e-mail or from the app, check that
`postgres` may delete from Vault, `auth.users` and `auth.audit_log_entries`.
All three hold on the local stack. This should return `true`:

```bash
supabase db query --project-ref <ref> \
  "select has_table_privilege('vault.secrets', 'delete') and has_table_privilege('auth.users', 'delete')
     and has_table_privilege('auth.audit_log_entries', 'delete')"
```

## Rules

- Every table gets `enable row level security` and a policy scoped to
  `auth.uid()` **in the same migration that creates it**.
- The SMS gateway credentials live in function secrets
  (`supabase secrets set SMS_API_TOKEN=...`), never in a migration or the app.
- Schema changes are migrations generated from `schemas/`. Never edit the
  database by hand and forget.
- A migration must keep working for the previous app release: expand, then
  contract (add with defaults now, rename or drop in a later release).
