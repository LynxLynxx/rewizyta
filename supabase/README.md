# supabase/

The backend. Everything a self-hoster needs is in this folder:

| Path | Contents |
|---|---|
| `schemas/` | The database as `migrations/` leaves it, written declaratively: `_globals/` (extensions) and one folder per area (`keepalive/`, `waitlist/`, `synced/` for the tables the phone syncs, `pii/` for the per-user data key, `pii_encrypt`/`pii_decrypt` and their `_for` variants for server jobs, `account/` for account deletion), split by kind into `<area>_tables.sql`, `_functions.sql`, `_triggers.sql`, `_security.sql` (RLS, policies, grants), `_indexes.sql` and `_cron.sql`. Read this to see what is deployed. |
| `migrations/` | Plain SQL, applied in filename order by `supabase db push` / `supabase db reset`. Generated from `schemas/` (see "Changing the schema"). The target schema, including tables not built yet, is in [`../docs/BACKEND_SCHEMA.md`](../docs/BACKEND_SCHEMA.md). |
| `functions/` | Edge functions (Deno/TypeScript). Now: `waitlist-signup`, `waitlist-confirm`, `waitlist-unsubscribe`, `waitlist-launch-mail` (which the owner calls by hand), `send-due-reminders` (which creates the day's SMS reminders), `send-pending-sms` (which sends the due ones; ["Reminder jobs"](#reminder-jobs) starts both), `sms-webhook` (which SMSAPI calls with delivery reports), and `export-account`, `delete-account` and `redeem-promo` (which pays out a waitlist promo code), which the app calls with the user's session. Shared code (e-mail adapters, HTTP helpers) under `functions/_shared/`. |
| `tests/` | pgTAP tests for the SQL side (RLS, grants, functions), run by `supabase test db`. |
| `deno.json` | fmt, lint and test settings for the functions; `deno task check` runs them all. |
| `config.toml` | Committed. Local ports, auth settings, cron schedules. Hosted projects are configured in the dashboard; CI does not push this file. |
| `seed.sql` | Dev data for the local stack (a dev account, see "Local setup"). Invented data only, never real clients. |

## Local setup

Run the CLI from the repository root; it finds this folder by itself.

```bash
brew install supabase/tap/supabase      # or: npm i -g supabase
supabase start                          # Postgres + Auth + Studio in Docker
supabase db reset                       # applies migrations/ and seed.sql
```

Copy `.env.example` to `.env` and put the local URL and anon key from
`supabase status` into it. The app reads them with `--dart-define-from-file`.
On the Android emulator, `127.0.0.1` is the emulator itself: run `adb reverse
tcp:54321 tcp:54321` after each emulator boot, or use `http://10.0.2.2:54321`.

`seed.sql` creates a confirmed account, `dev@example.com` / `password123`, and
pushes its data through `sync_push` as that user, so it is encrypted like a
phone's: the default catalogue, eight invented clients, equipment that is
overdue, due today, due soon, due later and never serviced, the visits behind
those dates and appointments today and tomorrow. Never seed a hosted project:
`db reset --linked` does unless given `--no-seed`. Dates count from the day of
the reset. A reset ends the app's session; clear the app's data and sign in again.

To test that account on the QA emulator, without any `.env` file (needs Docker,
`supabase start` and `supabase db reset`):

```bash
bash tool/qa_start.sh --supabase   # builds against the local stack; stop with tool/qa_stop.sh
```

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
as `postgres`). It deletes soft-deleted rows 30 days after the server received the deletion, reminders
past 12 months and auth audit entries past 30 days, all in one transaction, so
one missing privilege fails the whole night. It runs as `postgres` against
tables with RLS forced, so `postgres` must bypass RLS, or it deletes nothing.
`count_rows()`, the trigger of the row limits, needs that too, or every insert into a counted table fails.
Check a hosted or self-hosted database once with
`select rolbypassrls and has_table_privilege('postgres', 'auth.audit_log_entries', 'delete')
from pg_roles where rolname = 'postgres'` (the audit privilege is also checked
before the first account deletion, below), and read failed runs with
`select status, return_message, start_time from cron.job_run_details where jobid =
(select jobid from cron.job where jobname = 'purge-deleted') order by start_time desc limit 5`.

## Reminder jobs

`pg_cron` starts `send-due-reminders` (01:10 and 04:10 UTC) and `send-pending-sms`
(every 5 minutes); `check-reminder-jobs` reads the answers at 08:30 UTC
(`docs/TRD.md`, "SMS on the server"). They stay idle until Vault holds both
entries: the functions' base address without a slash at the end, and the value of
the function secret `REMINDER_JOBS_SECRET`. Run in the SQL editor or `psql`,
never in a committed file:

```sql
select vault.create_secret('https://<ref>.supabase.co/functions/v1', 'reminder_jobs_url');
select vault.create_secret('<secret>', 'reminder_jobs_secret');
-- Change one:
select vault.update_secret(id, '<new value>') from vault.secrets where name = 'reminder_jobs_secret';
-- Stop the jobs (remove both; with one left the check fails):
delete from vault.secrets where name in ('reminder_jobs_url', 'reminder_jobs_secret');
-- Failed checks, the last 30 days:
select d.start_time, d.return_message from cron.job_run_details d join cron.job j using (jobid)
 where j.jobname = 'check-reminder-jobs' and d.status = 'failed' order by d.start_time desc;
-- Start a job by hand (a reminder can go out until 20:00 local time):
select public.call_reminder_job('send-due-reminders');
select public.call_reminder_job('send-pending-sms');
```

pg_net keeps the answers for 6 hours in `net._http_response`.

At 08:47 UTC the workflow `check-reminder-night.yml` reads the result of the
check and fails when it is not fine, which sends a mail. After such a mail, read
the failed checks (the query above), fix the cause and start the job by hand
before 20:00 local time. The workflow reads the stored result, so it stays red
until the next night's check. When the log says the check did not run or did
not finish, or the project did not answer, the query shows nothing: look in the
dashboard that the project is up and the `check-reminder-jobs` cron job is
active. Start the workflow by hand in the repository's Actions tab,
or with:

```bash
gh workflow run check-reminder-night.yml
```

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
| production | free tier, EU region, for now; Pro or [self-hosted](#self-hosting-docker-compose-on-hetzner) before reminders ship (a paused project stops them) | the same workflow, started by hand from `main`, after approval on the `production` GitHub environment; a release goes backend, website, app |

The workflow runs `supabase link`, `supabase db push` and `supabase functions
deploy`. It needs `SUPABASE_ACCESS_TOKEN`, `SUPABASE_PROJECT_REF` and
`SUPABASE_DB_PASSWORD` as secrets on the GitHub environment; the keepalive and
`check-reminder-night` jobs read `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` from `staging` and
`production-keepalive`. Nothing is
stored at repository level. Function secrets are set once per project by hand; `functions/.env.example`
lists and explains every name:

```bash
supabase secrets set --project-ref <ref> \
  EMAIL_PROVIDER=brevo BREVO_API_KEY=xkeysib-... \
  WAITLIST_SITE_URL=https://<waitlist-domain> WAITLIST_FROM_EMAIL=<sender on a verified domain> \
  WAITLIST_IP_SALT="$(openssl rand -base64 32)" \
  WAITLIST_LAUNCH_SECRET=<secret> \
  BILLING_ENABLED=true
```

`delete-account` mails a confirmation when `ACCOUNT_FROM_EMAIL` (a sender on a
verified domain) is set next to the mail provider; `ACCOUNT_REPLY_TO` says where
replies go. Both are optional: without the first the account is deleted and no
mail goes out.

`delete-account` also deletes the account's analytics at PostHog EU when
`POSTHOG_PERSONAL_API_KEY` (a personal API key with the scope `person:write`
only, not the app's project key) and `POSTHOG_PROJECT_ID` are both set. Both are
optional: without them nothing is sent to PostHog.

`BILLING_ENABLED` is `true` or `false`, and `send-pending-sms` does not start
without it. With `true` it sends only within an account's paid period, 300
messages a month and 50 a day.

`<secret>` is a long random string (`openssl rand -base64 32`). Keep it: a set
secret cannot be read back, and you send it with every launch-mail batch.

The waitlist functions are public (`verify_jwt = false` in `config.toml`,
which `supabase functions deploy` honours). The three the website calls check
the origin, the input and the rate limits themselves; `waitlist-launch-mail`
checks the caller's secret, and does not start without
`WAITLIST_LAUNCH_SECRET` (locally, put it in `functions/.env`).

`sms-webhook` is public too: SMSAPI calls it, and it checks
`SMS_WEBHOOK_SECRET`, the last part of its path. Set that secret
(`openssl rand -hex 32`, not the one of the reminder jobs) on every project;
with `SMS_PROVIDER=smsapi`, `send-pending-sms` does not start without it either.
`SMS_FUNCTIONS_URL` overrides the base of the address SMSAPI is given,
`<SUPABASE_URL>/functions/v1` by default.

CI applies every migration to a fresh database on each pull request, so a
migration that does not apply cannot reach `main`.

`export-account`, `delete-account` and `redeem-promo` keep `verify_jwt = true`.
The gateway also passes the legacy anon and service-role JWTs and a bare
`apikey`, so each of them checks that the caller is a signed-in user (`functions/_shared/auth.ts`).

## Adding an edge function

`functions/_shared/function_rules_test.ts` holds one row per function, and its
tests fail for a folder with an `index.ts` that has no row. It checks these rules
for every function:

| Rule | What the test checks |
|---|---|
| Listed (S409) | The functions are exactly the rows, and each `verify_jwt` is the one in `config.toml`. |
| Method (S410) | Any other method gets 405, before the store or a gateway is called. |
| Caller (S411) | Without the right credential the answer is 401 or 403, before the body is read and before any such call. The website's functions answer 403 to a request from another origin. A function with a secret does not start while the secret is unset or blank. |
| Body (S412) | A body that is not JSON, not an object, or has one of the row's refused field values (another type, a key or a character it does not take) gets a 4xx, before any such call. |
| Answers and logs (S413) | The answer to a refusal or a 500, and the lines the function writes, hold no secret, token, code, address or phone number of the caller. |

| Function | Methods | Caller | `verify_jwt` |
|---|---|---|---|
| `delete-account`, `export-account`, `redeem-promo` | `POST` | a signed-in user | `true` |
| `send-due-reminders`, `send-pending-sms`, `waitlist-launch-mail` | `POST` | the bearer secret | `false` |
| `sms-webhook` | `GET` | the secret at the end of its path | `false` |
| `waitlist-signup`, `waitlist-confirm` | `POST`, `OPTIONS` | the website | `false` |
| `waitlist-unsubscribe` | `GET`, `POST`, `OPTIONS` | the website or a mail client | `false` |

When you add a function:

1. Write `index.ts` and `handler.ts`, and take the checks from `_shared/`:
   `signedInUser` (`auth.ts`), `hasBearerSecret` (`secret.ts`), `isForeignOrigin`
   and `readJsonObject` (`http.ts`).
2. Set its `verify_jwt` in `config.toml`, also when it is `true`.
3. Add its row to `function_rules_test.ts` and to the table above. The row's body
   lists its fields, each with values that are refused, other types among them. When the
   function's own `handler_test.ts` already proves the caller rule, set
   `callerProvedInOwnTest` and name that test in a comment.
4. Run `melos run functions:check`.

## Raising supabase-js

The functions import `npm:@supabase/supabase-js` with an exact version, the one
in `deno.lock`. To raise it, write the new version in every such import under
`functions/`, run `deno check functions/` in this folder, delete the entries of
the old version from `deno.lock` if they stay there, run `deno task check` and
commit the imports with the lock file. Other `npm:` imports are raised the same
way.

## Sending the launch mail

Set the launch date first (see "The launch date" below). Once the app can be
downloaded, run this once a day until it answers
`"done": true`:

```bash
curl -sS -X POST https://<ref>.supabase.co/functions/v1/waitlist-launch-mail \
  -H 'Authorization: Bearer <secret>' \
  -H 'content-type: application/json' \
  -d '{"limit": 100}'
```

Each call mails up to `limit` confirmed, subscribed addresses that have not had
the mail (1 to 100, 50 without a body) and answers
`{"sent": …, "failed": …, "stopped": …, "done": …}`. The mail provider's daily
limit (300 on Brevo's free plan) is shared with the sign-up mails and, once Auth
uses the same account, with its mails. Before the first call, check that the
project has `EMAIL_PROVIDER=brevo`: `console` sends nothing but still marks every
address as mailed. On a hosted project the function does not start with it.

- `"stopped": true`: the run gave up early. The provider looked at fault
  (unreachable, over its limit, or three refusals in a row), it accepted a mail
  without a proper answer or did not answer in
  10 seconds (that address stays marked), or the run had taken 100
  seconds. Read the function log and call again later; it goes on where it
  stopped.
- Three refused addresses next to each other are the exception: they stop every
  run at the same place. A fault on the provider's account (a bad key, no
  credit) logs the same, so act only when the same three ids have stopped runs on
  two different days and the provider is fine. Mark the ids the log names as
  `not sent (permanent)`, and the next run goes past them:

  ```bash
  supabase db query --linked --project-ref <ref> \
    "update public.waitlist_signups set last_mailed_at = now() where id in ('<id>', '<id>', '<id>') returning id"
  ```

- `not sent (retryable)`: the next call mails that address again. A dropped
  connection can do that after the provider has accepted the mail, so look in
  the provider's log first, and if the mail is there, mark the id as above.
- No answer or a timeout: the last `sending <id>` line in the log is the address
  in flight. It stays marked, and so may up to two refused ids before it.
- `"sent": 0` with `failed` above 0 and `stopped` false, day after day, with a
  `limit` of 3 or more: only addresses the provider refuses are left. They are
  released after each run, so `done` stays false; you can stop.
- 500 `server_error`: read the log. An address it names as staying marked, or
  whose release failed, will not be picked up again; to send it, pass its row id
  to `waitlist_release_launch_mail()` (only if the provider shows no mail to it).
  `claim failed` may hide one marked row: the one with a recent
  `last_mailed_at` whose id has no `sending` line in the log.

An address confirmed after the last run gets its mail only from another run, so
call the function again a few weeks later.

## The launch date

The privacy notice promises that the waitlist is deleted 12 months after the
launch, and from the launch day on the list takes nobody new: `waitlist_signup()`
answers `closed` and writes nothing, while confirming, unsubscribing, the launch
mail and the promo codes work as before. Set that date (a date in Europe/Warsaw)
once the launch page is live and before the first launch mail, once on each
project, as its `postgres` (`supabase login` first). A date in the future closes
the sign-up on that day by itself. The same command corrects a wrong date, and
moving a date to the future opens the sign-up again:

```bash
supabase db query --linked --project-ref <ref> \
  "insert into public.waitlist_launch (launched_on) values ('<YYYY-MM-DD>')
   on conflict (id) do update set launched_on = excluded.launched_on"
```

Locally, use `--local` in place of `--linked --project-ref <ref>`. Until the date
is set, the sign-up stays open and only unsubscribed rows are purged. From the
day 12 months after it, the nightly `waitlist_purge()` deletes every
`waitlist_signups` row, unused promo codes included (`redeem_promo()` then
answers `unknown_code`); the addresses that had unsubscribed stay as hashes. A
deleted row does not come back, so read the date before you run the command. A
date before 2027 is refused.

## Self-hosting (Docker Compose on Hetzner)

The fully-EU route: Supabase's own Docker stack on a VM, plus this folder's
migrations and functions. Written from the official docs, not yet run end to
end; the checks below are there to catch what differs. Docs move, so take
commands and tags from
[Self-Hosting with Docker](https://supabase.com/docs/guides/self-hosting/docker)
and use this section for what is specific to Rewizyta.

**You need**

- A Hetzner Cloud server in `fsn1`, `nbg1` or `hel1` (the EU locations).
  Supabase asks for at least 4 GB RAM, 2 cores and 40 GB SSD, and recommends 8 GB,
  4 cores and 80 GB. A firewall that opens only SSH, 80 and 443.
- A domain, with an A record for the API host. TLS comes from the stack's Caddy
  override (`sh run.sh config add caddy`; Let's Encrypt certificates).
- An SMTP account for Auth mail. Nothing else is required: PostHog and
  push keys stay empty (no-op adapters). Waitlist mail needs a Brevo API key, only
  if you run the waitlist. An SMS gateway account is needed only to send real
  SMS (`send-pending-sms`).

**The stack**

1. Fetch it and generate the secrets. Never run on the placeholders in `.env.example`.

   ```bash
   git clone --depth 1 --branch self-hosted/v0.8.6 https://github.com/supabase/supabase   # the tag the docs name today
   mkdir supabase-project && cp -rf supabase/docker/. supabase-project && cd supabase-project
   cp .env.example .env
   sh utils/generate-keys.sh                    # JWT secret, legacy keys, the other secrets
   sh utils/add-new-auth-keys.sh --update-env   # the sb_publishable_ / sb_secret_ keys
   ```

   (`curl -fsSL https://supabase.link/setup.sh | sh` does the same on Linux.)
   Use letters and digits only in `POSTGRES_PASSWORD`; the CLI needs it in a URL.

2. Edit `.env`:

   | Variable | Value |
   |---|---|
   | `SUPABASE_PUBLIC_URL` | `https://api.example.com` |
   | `API_EXTERNAL_URL` | `https://api.example.com/auth/v1` |
   | `SITE_URL` | the website's origin, `https://example.com`; the base of links in auth mail |
   | `SMTP_HOST`, `SMTP_PORT`, `SMTP_USER`, `SMTP_PASS`, `SMTP_ADMIN_EMAIL`, `SMTP_SENDER_NAME` | your SMTP account (the default is a fake mail server) |
   | `FUNCTIONS_VERIFY_JWT` | `false`. One switch for every function; `config.toml`'s per-function `verify_jwt` is not read here. `export-account`, `delete-account` and `redeem-promo` check the caller themselves |

3. The compose file passes only some of GoTrue's settings. Add the rest to
   `environment:` of the `auth` service in `docker-compose.yml` (`update.sh`
   merges your edit with each release; look at it after every update). The names
   follow GoTrue's settings in `supabase/auth` (`internal/conf`; the
   [README](https://github.com/supabase/auth) lists most), and the compose file's own
   `GOTRUE_MAILER_URLPATHS_*` use the same pattern:

   | `config.toml` | Self-hosted (`auth` service) |
   |---|---|
   | `minimum_password_length = 8` | `GOTRUE_PASSWORD_MIN_LENGTH=8` |
   | `otp_length = 6` | `GOTRUE_MAILER_OTP_LENGTH=6` |
   | `otp_expiry = 3600` (seconds) | `GOTRUE_MAILER_OTP_EXP=3600` |
   | `[auth.email.template.confirmation]` `subject` | `GOTRUE_MAILER_SUBJECTS_CONFIRMATION=Rewizyta: kod do potwierdzenia konta` |
   | `[auth.email.template.recovery]` `subject` | `GOTRUE_MAILER_SUBJECTS_RECOVERY=Rewizyta: kod do nowego hasła` |
   | `secure_password_change = true` | `GOTRUE_SECURITY_UPDATE_PASSWORD_REQUIRE_REAUTHENTICATION=true` |
   | `[auth.email.notification.password_changed]` `enabled` | `GOTRUE_MAILER_NOTIFICATIONS_PASSWORD_CHANGED_ENABLED=true` |
   | `[auth.email.notification.password_changed]` `subject` | `GOTRUE_MAILER_SUBJECTS_PASSWORD_CHANGED_NOTIFICATION=Rewizyta: hasło zostało zmienione` |
   | `content_path` of each | `GOTRUE_MAILER_TEMPLATES_CONFIRMATION` / `_RECOVERY` / `_PASSWORD_CHANGED_NOTIFICATION`: a **URL**, below |

   The app confirms a new account with the six-digit code in the mail
   (`enable_confirmations = true`), so leave `ENABLE_EMAIL_AUTOCONFIRM=false`, its
   default. Copy the subjects from `config.toml` if they have changed.

   GoTrue fetches a template from a URL; the docs describe no file path. Serve
   `supabase/templates/confirmation.html`, `recovery.html` and
   `password_changed_notification.html` from a small static
   container on the stack's network, so the `auth` container reaches them without
   leaving the host. This service is ours, not part of Supabase's compose file:

   ```yaml
   templates:
     image: nginx:alpine
     volumes:
       - ./volumes/templates:/usr/share/nginx/html:ro
   ```

   Copy the three files to `volumes/templates/` and set
   `GOTRUE_MAILER_TEMPLATES_CONFIRMATION=http://templates/confirmation.html`,
   `GOTRUE_MAILER_TEMPLATES_RECOVERY=http://templates/recovery.html` and
   `GOTRUE_MAILER_TEMPLATES_PASSWORD_CHANGED_NOTIFICATION=http://templates/password_changed_notification.html`. GoTrue's
   `template_reloading_enabled` defaults to false, so run `sh run.sh recreate auth`
   after a template changes. The two code templates show the code (`{{ .Token }}`), never a
   link.

4. `sh run.sh start`. `curl -I https://api.example.com/auth/v1/` should answer 401.
   `VAULT_ENC_KEY` in `.env` is Supavisor's key, not the Vault root key below.

**The database**

Supabase recommends a direct connection for migrations. In `docker-compose.yml`
publish the `db` port on loopback only (`127.0.0.1:5433:${POSTGRES_PORT}` under
`db: ports:`), open an SSH tunnel to it and run, from this repository:

```bash
supabase db push --db-url "postgres://postgres:<POSTGRES_PASSWORD>@127.0.0.1:5433/postgres" --dry-run
```

then again without `--dry-run`. That is CLI 2.118, the version CI pins; CLI 3 calls
the flag `--remote`. Without the CLI, running each file with `psql -v
ON_ERROR_STOP=1 -1 -f` in filename order works too, but you then track what has run.

What the migrations need from the image (`supabase/postgres`, which Compose runs):

| Needs | Used for | Where it comes from |
|---|---|---|
| `pg_cron` | jobs `waitlist-purge` (02:30 UTC), `purge-deleted` (03:00 UTC) and the four [reminder jobs](#reminder-jobs) | the image preloads it; the migration runs `create extension if not exists` |
| `supabase_vault` | per-user data keys: `vault.create_secret`, `vault.decrypted_secrets`, `pii_encrypt`/`pii_decrypt` and their `_for` variants | preloaded too. Its root key is in the `db-config` Docker volume, `/etc/postgresql-custom/pgsodium_root.key` |
| `pgcrypto` in the `extensions` schema | `extensions.gen_random_bytes`, `hmac`, `pgp_sym_encrypt` | the Supabase images put it there |
| `pg_net` | the [reminder jobs](#reminder-jobs) call their functions over HTTP | preloaded too; the migration runs `create extension if not exists` |
| roles `anon`, `authenticated`, `service_role`, `postgres` | grants, RLS policies, the cron jobs | the image |

The image's `shared_preload_libraries` lists `pg_cron`, `pg_net` and
`supabase_vault`, but nothing there shows the grants, so check once after the first
push (`docker compose exec db psql -U postgres`):

```sql
select extname, extnamespace::regnamespace from pg_extension
 where extname in ('pg_cron', 'pg_net', 'supabase_vault', 'pgcrypto');  -- four rows, pgcrypto in extensions

select rolbypassrls                                                          as bypass_rls,
       has_table_privilege('postgres', 'auth.audit_log_entries', 'delete')   as audit,
       has_table_privilege('postgres', 'auth.flow_state', 'delete')          as flow,
       has_table_privilege('postgres', 'auth.users', 'delete')               as users,
       has_table_privilege('postgres', 'vault.secrets', 'delete')            as vault,
       pg_has_role('postgres', 'pg_read_all_stats', 'usage')                 as stats
  from pg_roles where rolname = 'postgres';                                  -- all six true
```

`bypass_rls` and `audit` decide whether the nightly purge works (without them it
fails or deletes nothing), `stats` whether `sync_pull` works, and `users`, `vault`,
`flow` and `audit` whether account deletion does. A `false` is for the superuser
`supabase_admin` to fix. We have not tried those grants on this image, so say what
you had to do.

**The edge functions**

The stack serves `volumes/functions/<name>/index.ts` at `/functions/v1/<name>`, one
worker per function. Copy this folder in, keeping `_shared` beside the functions
(they import `../_shared/`):

```bash
cp -r <repo>/supabase/functions/. volumes/functions/
sh run.sh restart functions
```

Secrets go in a git-ignored env file that the `functions` service reads
(`env_file: .env.functions` in `docker-compose.yml`); there is no `supabase secrets
set`. After a change run `sh run.sh recreate functions`. `functions/.env.example`
explains every name. The runtime injects `SUPABASE_URL` (the internal one), the
publishable and secret keys and `SUPABASE_DB_URL`; do not set them.

| Function | Reads |
|---|---|
| `send-due-reminders` | required: `REMINDER_JOBS_SECRET` (a long random string, one for both reminder functions; without it the function does not start). The caller sends it as `Authorization: Bearer <secret>` with a `POST`, any time between the accounts' local midnight and 08:00 |
| `send-pending-sms` | required: `REMINDER_JOBS_SECRET`, sent the same way, `SMS_PROVIDER` (`console` or `smsapi`, which also needs `SMSAPI_TOKEN` and `SMS_WEBHOOK_SECRET`) and `BILLING_ENABLED` (`false` when you pay your own gateway: no paid period and no monthly limit; `true` applies both); without them it does not start. With `smsapi`, set `SMS_FUNCTIONS_URL` to `https://api.example.com/functions/v1`, because the injected URL is internal. Each `POST` sends what is due now, up to 200 messages |
| `sms-webhook` | required: `SMS_WEBHOOK_SECRET` (`openssl rand -hex 32`; letters, digits, `-` and `_`), the last part of its path; without it the function does not start. SMSAPI calls it with a `GET`, so it must be reachable from the internet |
| `export-account`, `redeem-promo` | only what the runtime injects. They verify the caller with `auth.getClaims` against the stack's Auth |
| `delete-account` | all optional, and it verifies the caller the same way. For the confirmation mail: `ACCOUNT_FROM_EMAIL`, `ACCOUNT_REPLY_TO`, `EMAIL_PROVIDER` and, for `brevo`, `BREVO_API_KEY`. Without them the account is deleted and no mail goes out. For analytics at PostHog's EU cloud only: `POSTHOG_PERSONAL_API_KEY` and `POSTHOG_PROJECT_ID`; leave them empty with a self-hosted PostHog or none |
| `waitlist-signup` | required: `WAITLIST_SITE_URL`, `WAITLIST_FROM_EMAIL`, `WAITLIST_IP_SALT`. Optional: `WAITLIST_ALLOWED_ORIGINS`, `WAITLIST_FROM_NAME`, `WAITLIST_REPLY_TO`. Set `WAITLIST_FUNCTIONS_URL` to `https://api.example.com/functions/v1`, because the injected URL is internal. `EMAIL_PROVIDER` is `console` or `brevo`; `brevo` also needs `BREVO_API_KEY` |
| `waitlist-confirm`, `waitlist-unsubscribe` | the same `WAITLIST_*`, no mail provider |
| `waitlist-launch-mail` | the same `WAITLIST_*` and mail provider as `waitlist-signup`, and `WAITLIST_LAUNCH_SECRET`. Call it at `https://api.example.com/functions/v1/waitlist-launch-mail` ("Sending the launch mail", above) |

With `FUNCTIONS_VERIFY_JWT=false` the gateway checks no function, so these three
functions' own check is the only guard. Before exposing the stack, call one with
the publishable key as the bearer; it must answer 401 `unauthorized`, never run:

```bash
curl -si -X POST https://api.example.com/functions/v1/export-account \
  -H "Authorization: Bearer <SUPABASE_PUBLISHABLE_KEY>" | head -1
```

The app cannot see `BILLING_ENABLED`: it goes by `profiles.paid_until`. With
`false`, set it once to a far date and move `updated_at`; without that the app
says that the sending period ended. A new account gets 30 days, so do this for
each account you add:

```sql
update public.profiles set paid_until = '2099-12-31', updated_at = now()
 where paid_until is distinct from '2099-12-31';
```

`EMAIL_PROVIDER=console` prints each mail to the functions log
(`docker compose logs -f functions`), so you can start without a mail vendor.
`SMS_PROVIDER=console` prints each SMS, number and text included, to the same
log, so it is for local use only; there is no `PUSH_PROVIDER` yet. Deno downloads `npm:@supabase/supabase-js` on first use (the `deno-cache`
volume keeps it), so the server needs outbound internet.

For the [reminder jobs](#reminder-jobs), `reminder_jobs_url` is the public
address, `https://api.example.com/functions/v1`; the database container must be
able to reach it.

**The app**

Build with a git-ignored `.env.<name>` (`.env.example` lists the keys):

```dotenv
SUPABASE_URL=https://api.example.com
SUPABASE_PUBLISHABLE_KEY=<SUPABASE_PUBLISHABLE_KEY from the server's .env>
```

and `flutter build apk --dart-define-from-file=.env.<name>`. Leave the
PostHog key empty, or run your own PostHog.

**Running it**

- **Backups are yours.** Nothing here makes any. Take `docker compose exec db
  pg_dumpall -U postgres` dumps off the server **and** the `db-config` volume (the
  Vault root key): personal data is encrypted with keys in Vault, so a dump without
  the root key restores to ciphertext. Keep `.env` (the JWT secrets) and
  `volumes/functions/` too. Hetzner's Cloud Backups (daily, seven kept) copy the
  server disk but not attached Volumes: a second layer, not the only one. Never run
  `docker compose down -v`: it deletes named volumes, the key with them. Restore
  into a scratch server once. Keep dumps no longer than the 30 days `docs/TRD.md`
  promises for deleted accounts.
- **Updates.** A release may bring migrations. Apply them (`db push`, above) and
  copy the functions **before** the new app build ships: phones run old builds, so
  migrations are expand-only (hard rule 12). The stack itself: `update.sh`; Supabase
  publishes snapshots about monthly.
- **Cron.** After the first night, read their runs:

  ```sql
  select distinct on (j.jobname) j.jobname, d.status, d.return_message, d.start_time
    from cron.job_run_details d join cron.job j using (jobid)
   order by j.jobname, d.start_time desc;
  ```

- **Deleting an account on request** (below) is the same function through Docker:
  `docker compose exec db psql -U postgres -c "select public.delete_account_by_email('<address>', '<YYYY-MM-DD>')"`.

**Not checked.** The Envoy gateway (Compose's default) on `/functions/v1/` without
an `apikey` (the waitlist site sends none; the Kong config passes it);
`auth.getClaims` in those three functions against self-hosted Auth (the `curl`
above, and a real sign-in, are the test); the
extensions, roles and grants above on the self-hosted image; GoTrue fetching the
templates from the `templates` service (send yourself a sign-up code to see).

## Deleting an account on request

`/usun-konto/` lets a technician ask for deletion by e-mail, without the app.
We promise it within a month, and the data is gone from backups within 30 days
(`docs/TRD.md`, "Account export and deletion").

1. Reply to the address on the account, never to another one, and ask it to
   confirm. Delete only after the confirmation comes back from that address.
   Never ask for the password or ID documents.
2. Read the account's id and keep it until step 4: the deletion leaves only
   its hash.

   ```bash
   supabase db query --linked --project-ref <ref> \
     "select id from auth.users where lower(email) = lower('<address>')"
   ```

3. Within a month of the request, run one command as the project's `postgres`
   (`supabase login` first, with an access token for the project):

   ```bash
   supabase db query --linked --project-ref <ref> \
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
   - Locally, use `--local` in place of `--linked --project-ref <ref>`.
   - So far the command has only been run with `--local`. The
     `--linked` form goes through the Management API (CLI 2.118). Confirm
     it on staging with the privilege check below before the first real
     request.
4. If the project uses PostHog, delete the person and its events, which the
   SQL command does not. The key is the one of `POSTHOG_PERSONAL_API_KEY`:

   ```bash
   curl -i -X POST https://eu.posthog.com/api/projects/<POSTHOG_PROJECT_ID>/persons/bulk_delete/ \
     -H 'Authorization: Bearer <POSTHOG_PERSONAL_API_KEY>' \
     -H 'Content-Type: application/json' \
     -d '{"distinct_ids": ["<account id>"], "delete_events": true}'
   ```

   - Done is a `202` answer with no entries in `deletion_errors`, also when
     `persons_found` is 0. PostHog removes the events later, in a batch.
   - The same command repeats a call that failed in the function: the log line
     `delete-account: PostHog did not delete <account id>` has the id.
   - Not yet run against a real PostHog project.
5. Reply that it is done. Keep no other record: `account_deletions` holds the
   hash and the dates.

Before the first deletion on a project, by e-mail or from the app, check that
`postgres` may delete from Vault, `auth.users`, `auth.audit_log_entries` and
`auth.flow_state`. All four hold on the local stack. This should return `true`:

```bash
supabase db query --linked --project-ref <ref> \
  "select has_table_privilege('vault.secrets', 'delete') and has_table_privilege('auth.users', 'delete')
     and has_table_privilege('auth.audit_log_entries', 'delete')
     and has_table_privilege('auth.flow_state', 'delete')"
```

## Rules

- Every table gets `enable row level security` and a policy scoped to
  `auth.uid()` **in the same migration that creates it**.
- The SMS gateway credentials live in function secrets
  (`supabase secrets set SMSAPI_TOKEN=...`), never in a migration or the app.
- Schema changes are migrations generated from `schemas/`. Never edit the
  database by hand and forget.
- A migration must keep working for the previous app release: expand, then
  contract (add with defaults now, rename or drop in a later release).
