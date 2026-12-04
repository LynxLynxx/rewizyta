---
title: "feat(app): sync the outbox and pull changes with last-write-wins"
type: feat
date: 2026-12-03
---

## feat(app): sync the outbox and pull changes with last-write-wins - Standard

## Overview

The phone's half of M5 item "`SyncApi` (Supabase impl + no-op) in the network
tier; `SyncService`: outbox push, incremental pull, last-write-wins,
connectivity and app-start triggers; `SyncStatusObserver`"
(`docs/IMPLEMENTATION_PLAN.md`), built to the wire contract in
`docs/BACKEND_SCHEMA.md`, "Sync support in Postgres" (copied there by the
backend lane, `feat/m5-sync-rpcs`). Stacked on #37 (auth), which gives
`UserSessionObserver` and the `AuthApi` adapter pattern.

In scope:

- `SyncApi` (interface + `NoopSyncApi` in `rewizyta_services`,
  `SupabaseSyncApi` in `apps/mobile/lib/app/integrations/`), typed failures.
- `SyncRepository`: the outbox read, acknowledge and failure bookkeeping, and
  the apply of pulled and stale rows.
- `SyncService` and `SyncStatusObserver`, the triggers, the backoff.
- The local `profiles` table, `Profile`, `ProfileDto`, `ProfilesRepository`.
- Default-catalogue ids: UUID v5 from the session's user id (FINDING-17).

Out of scope: the periodic background run (`workmanager`), tombstones and the
purge, the restore screen, the `devices` upload, `PlannerSettings` from the
profile, sign-out and a second account on one phone, the offline banner UI,
any SQL.

## Problem Statement / Motivation

Every local write already lands in `outbox` with its row
(`OutboxWriter.upsertSynced`), but nothing drains it, and nothing brings the
server's rows to the phone. Reminders (M6) need the server copy; a new phone
needs the pull. The backend lane builds `sync_push` / `sync_pull` in parallel.

## Proposed Solution

### 1. Models (`rewizyta_models`)

- `src/sync/sync_exceptions.dart`: `SyncFailedException(SyncFailure failure)`,
  `enum SyncFailure { offline, unauthorized, server }`.
- `src/sync/sync_status.dart`: `SyncStatus({pendingCount = 0, isSyncing =
  false, lastSyncedAt, lastError})` with Equatable and `copyWith` (`Optional`
  for the two nullable fields).
- `src/profile/profile.dart`: `Profile`, every column the pull sends:
  `userId`, `businessName`, `ownerName`, `phone`, `smsSenderName`,
  `smsTemplate`, `reminderOffsetsDays` (`List<int>`), `smsBalance`, `timezone`,
  `homeLat`, `homeLng`, `workStart`, `workEnd` (the wire `time` text, kept raw
  so the format the server picks cannot break the decode; `PlannerSettings`
  parses it in its own slice), `slotsPerDay`, `slotMinutes`, `travelSpeedKmh`,
  `routeMode` (`enum RouteMode { nearestNeighbour, manual }`), `paidUntil`
  (date), `createdAt`, `updatedAt`, `deletedAt`. No `copyWith`: nothing edits
  it yet (M7). The server-owned columns are kept too, because an incremental
  pull sends a row only when it changes.

### 2. Repositories (`rewizyta_repositories`)

- `database/tables/profiles.dart`: `Profiles` keyed by `user_id`, same column
  names as `public.profiles`; `reminder_offsets_days` as JSON text
  (`TypeConverter.json2`), `route_mode` through `EnumConverter`, `paid_until`
  through `DateConverter`. Added to `AppDatabase` (schema v1 edited in place).
- `profile/dto/profile_dto.dart`, `profile/profile_row_mapping.dart`,
  `profile/profiles_repository.dart` (+ `_impl`): `Stream<Profile?> watch()`.
  Not registered in DI until a service reads it, like reminders and devices.
- `sync/sync_repository.dart` (+ `_impl`):

```dart
typedef SyncChanges = Map<String, List<Map<String, dynamic>>>;

final class const OutboxEntry({required final int id, required final String entity,
    required final String entityId, required final Map<String, dynamic> payload});

final class const SkippedRow({required final String table, required final String? id,
    required final Object error});

abstract interface class SyncRepository() {
  /// The tables in push and apply order, parents first.
  static const tables = ['profiles', 'trades', 'service_types', 'clients', 'equipment',
      'appointments', 'visits', 'visit_items', 'devices', 'reminders'];

  /// Up to [limit] entries after [after], in [tables] order, then by id.
  Future<List<OutboxEntry>> pending({required int limit, OutboxEntry? after});

  /// Deletes the entries by their local id. A write since the read replaced
  /// its entry with a new id, which stays.
  Future<void> acknowledge(Iterable<int> ids);

  /// attempts + 1 and last_error, per entry.
  Future<void> recordFailures(Map<int, String> errors);

  /// The pending count and the newest entry id (null when empty).
  Stream<({int count, int? lastId})> watchOutbox();

  /// Stores pulled rows where incoming.updated_at > local.updated_at.
  Future<List<SkippedRow>> applyPulled(SyncChanges changes);

  /// Stores the server's version unless an outbox entry for the row is still
  /// pending (a write made during the push).
  Future<List<SkippedRow>> applyStale(SyncChanges changes);
}
```

  The impl keeps one entry per table (table info, key column, a decode from
  JSON through the DTO, `toDomain()` and the row-mapping `toCompanion()`, with
  `user_id` from the DTO). Apply, per call, in one transaction:
  1. Unknown table: every row skipped.
  2. Decode each row; any error (`TypeError`, `UnknownEnumValueException`,
     `FormatException`, `CheckedFromJsonException`) skips it.
  3. Read the local `updated_at` of the decoded keys in one query per table;
     compare as `DateTime` (text order breaks between 3- and 6-digit
     fractions).
  4. Write winners with `insert … on conflict(key) do update` (never
     insert-or-replace, which cascade-deletes children), each in a
     `try`/`catch`, so a local constraint (the unique `template_key`) skips
     the row instead of aborting the pull.
  5. `PRAGMA foreign_key_check`: rows orphaned by a skipped parent are mapped
     back to their keys; the apply's own (nested, so a savepoint inside the
     service's transaction) transaction is rolled back and replayed without
     them, until none is left; a round that adds no new key rethrows. A replay,
     not a delete, because an orphan may be an update of a row the phone
     already holds. Tested inside an outer transaction.
  No outbox entries are written.

### 3. Services (`rewizyta_services/lib/src/sync/`)

- `sync_api.dart`: `SyncApi` with `Future<SyncPushResponse> push(SyncChanges)`
  and `Future<SyncPullResponse> pull(DateTime? since)`, plus the two response
  classes with `fromJson` (missing keys read as empty, unknown keys ignored, a
  malformed shape throws `SyncFailedException(SyncFailure.server)`).
  `RejectedRow(id, code, message)`.
- `noop_sync_api.dart`: empty responses.
- `sync_status_observer.dart` (+ `_impl`): `SyncStatus status` (get/set,
  equal values ignored), `watchStatus()` replaying the current value,
  `dispose()`. Same shape as `UserSessionObserver`.
- `sync_service.dart` (+ `_impl`):

```dart
abstract interface class SyncService() {
  /// Subscribes to the session, connectivity and the outbox. Once, from bootstrap.
  void init();

  /// Push, then pull. One run at a time: a call during a run asks for one more
  /// and completes with it. Never throws; the outcome is in [status].
  Future<void> sync();

  SyncStatus get status;
  Stream<SyncStatus> watchStatus();
  Future<void> dispose();
}
```

  `SyncServiceImpl(SyncApi, SyncRepository, SyncStateRepository,
  TransactionRunner, UserSessionObserver, SyncStatusObserver, ReportingService,
  {required Stream<bool> online, batchSize = 500, debounce = 2 s,
  backoff = 5 s … 5 min, now})`.

  - **Run.** No session: return. Push: page through `pending` with the
    cursor; send the batch grouped by entity (payloads as stored); on a
    `SyncFailedException` record it on every entry sent and stop the run; on
    2xx, in one transaction, record `rejected` rows (matched to the batch by
    table and id, `"<code>: <message>"`), acknowledge the rest by outbox id,
    then `applyStale`. Pull: `since` from `last_pulled_at`; in one transaction
    `applyPulled` and write `server_now`. Skipped rows: one `log` each and one
    `recordError` per run (the first error, the count in `reason`). The
    session is re-checked after each await; a response that arrives after a
    sign-out (or a different user) is dropped.
  - **Status.** `isSyncing` around the run; `lastSyncedAt` and a cleared
    `lastError` only when push and pull both succeed; `lastError` set from a
    `SyncFailedException`. An unexpected error is reported and backs off but
    leaves `lastError` alone. A run whose rows were rejected still succeeded
    (the call did); the rejected rows stay in `pendingCount`, which follows
    `watchOutbox`.
  - **One account.** The first run stores the session's user id in
    `sync_state` (`SyncStateKey.userId`); a session with another user id does
    not sync (`lastError` unauthorized, reported), so one account's outbox
    never reaches another's rows. Choosing wipe or refuse with a UI stays with
    the sign-out slice.
  - **Backoff.** After a failed run: 5 s, doubling, capped at 5 min; reset on
    success. Any trigger cancels the pending retry and runs now.
  - **Triggers.** Session non-null (app start and sign-in, from
    `watchSession()`); `online` going false → true; `lastId` rising above the
    highest seen (the first value is the baseline), debounced. The
    `attempts` writes leave `lastId` alone, so they never retrigger. A null
    session cancels both timers; `sync()` gates every trigger on the session.
- `CatalogServiceImpl` takes `UserSessionObserver`; a new default trade or
  service type gets `uuid.v5(userId, enumToSql(template))` with a session and
  `uuid.v4()` without. `enumToSql` is exported from the repositories barrel.

### 4. App

- `integrations/supabase_sync_api.dart`: `SupabaseSyncApi(PostgrestClient)`
  (spells out the changes map type: the app may import repositories only in
  `dependencies.dart`, `tool/check_layering.sh` check 5)
  calls `rpc('sync_push', params: {'changes': …})` and
  `rpc('sync_pull', params: {'since': …})` with a 60 s timeout (an RPC is a
  POST, so postgrest never retries it, and a hung call would hold the single
  flight). Errors: `PostgrestException` with `401`, `403`, `42501` or a
  `PGRST3xx` code → unauthorized, other codes → server;
  `AuthRetryableFetchException` without a status (the token refresh before
  the request) → offline, with one → server; other `AuthException` →
  unauthorized; a timeout or any other exception from the call → offline; a
  malformed body → server.
- `dependencies.dart`: `SyncStatusObserver` (tier 2), `SyncApi` (tier 3,
  `Supabase.instance.client.rest` or `NoopSyncApi`), `SyncRepository` and
  `SyncStateRepository` (tier 4), `SyncService` (tier 7; it needs
  `ReportingService`, so tier 5 stays empty with a comment saying why),
  `online` from `Connectivity().onConnectivityChanged` (any result other than
  `none`) with a backend, `const Stream.empty()` without. `SyncStatusObserver`
  and `SyncService` registered with `dispose:`.
- `bootstrap.dart`: `get<SyncService>().init()` after `ReportingService.init()`
  (a run starts at once and may report).

### 5. Docs

- `TRD.md`, "Offline-first sync": v5 catalogue ids; `since` null on a first
  pull; every trigger runs push and pull; the backoff numbers; skipped and
  orphaned rows; stale rows overwrite unless a newer write is pending;
  `workmanager` not built.
- `IMPLEMENTATION_PLAN.md`: tick the `SyncApi`/`SyncService` line (2026-12-03)
  naming what is left (the periodic run, the banner); update the M1
  FINDING-17 note; note the local profile under "Profile".
- `BACKEND_SCHEMA.md`: the v5 ids in "trades"/"service_types"; the local
  `profiles` under "Local-only tables" (keyed by `user_id`, read-only on the
  phone, `work_start`/`work_end` as the wire text). The contract section
  itself belongs to the backend lane.

## Technical Considerations

- **Layering.** `SyncApi` and the response types sit in services (like
  `AuthApi`); `SyncChanges`, `OutboxEntry` and `SkippedRow` in repositories;
  drift stays below services. `SyncService` is what a cubit injects.
- **Data loss guards.** Acknowledge by outbox id; ack, rejected bookkeeping
  and stale apply in one transaction; pull rows and cursor in one transaction;
  attempts never capped; nothing deleted except acknowledged entries.
- **Performance.** One `updated_at` lookup per table per apply; one
  transaction for a first pull of thousands of rows; the orphan replay runs
  only when a row was skipped.
- **Security.** No personal data in logs: a skipped row logs its table, id
  and error type and message, never its values.

## Implementation Phases

### Phase 1: Models and repositories

- **Status:** Done
- **Scope:** `SyncFailedException`, `SyncStatus`, `Profile`, `RouteMode`; `enumToSql` exported from the repositories barrel; the `profiles` table, `ProfileDto`, row mapping, `ProfilesRepository`; `SyncRepository` with the outbox paging, acknowledge, failures, watch and the apply of pulled and stale rows.
- **Files touched:** `packages/rewizyta_repositories/lib/src/sync/sync_state_repository.dart` (`SyncStateKey.userId`), `packages/rewizyta_models/lib/rewizyta_models.dart`, `packages/rewizyta_models/lib/src/sync/sync_exceptions.dart`, `packages/rewizyta_models/lib/src/sync/sync_status.dart`, `packages/rewizyta_models/lib/src/profile/profile.dart`, `packages/rewizyta_repositories/lib/rewizyta_repositories.dart`, `packages/rewizyta_repositories/lib/src/database/app_database.dart`, `packages/rewizyta_repositories/lib/src/database/tables/profiles.dart`, `packages/rewizyta_repositories/lib/src/profile/*`, `packages/rewizyta_repositories/lib/src/sync/sync_repository.dart`, `packages/rewizyta_repositories/lib/src/sync/sync_repository_impl.dart`, `packages/rewizyta_repositories/test/sync_repository_impl_test.dart`, `packages/rewizyta_repositories/test/profiles_repository_impl_test.dart`, `packages/rewizyta_repositories/test/dto_test.dart`
- **Acceptance criteria:** repository tests cover dependency order, cap and cursor; ack by id with a concurrent write; failures; watch; LWW both ways with 3- and 6-digit fractions; no outbox entry on apply; unknown table, unknown enum and missing field skipped; an orphan of a skipped parent skipped while the rest applies; a local unique clash skipped; stale overwrite and the pending-entry guard; the profile stored by `user_id`.
- **Validation:** `cd packages/rewizyta_repositories && dart test && cd ../rewizyta_models && dart test && cd ../../apps/mobile && flutter test`

### Phase 2: Services

- **Status:** Done
- **Scope:** `SyncApi`, responses, `NoopSyncApi`, `SyncStatusObserver`, `SyncService`; v5 ids in `CatalogServiceImpl`, with the one-line `dependencies.dart` change that passes it the `UserSessionObserver`, so the app still builds.
- **Files touched:** `apps/mobile/lib/app/dependency/dependencies.dart`, `packages/rewizyta_services/lib/rewizyta_services.dart`, `packages/rewizyta_services/lib/src/sync/*`, `packages/rewizyta_services/lib/src/catalog/catalog_service_impl.dart`, `packages/rewizyta_services/test/sync_service_impl_test.dart`, `packages/rewizyta_services/test/sync_status_observer_impl_test.dart`, `packages/rewizyta_services/test/sync_api_test.dart`, `packages/rewizyta_services/test/catalog_service_impl_test.dart`, `packages/rewizyta_services/test/helpers/mocks.dart`
- **Acceptance criteria:** service tests cover push then pull, rejected rows recorded and the rest acknowledged, stale applied, a failed call recorded with backoff and retry, single flight with one more run, cursor stored, skipped rows reported, the three triggers, sign-out stopping them, a response after sign-out dropped, another account's session refused; v5 ids pinned to a literal UUID; v4 without a session.
- **Validation:** `cd packages/rewizyta_services && dart test && cd ../../apps/mobile && flutter test`

### Phase 3: App wiring and docs

- **Status:** Done
- **Scope:** `SupabaseSyncApi`, DI, bootstrap, the `http` dev dependency for `MockClient`; TRD, IMPLEMENTATION_PLAN, BACKEND_SCHEMA.
- **Files touched:** `apps/mobile/lib/app/integrations/supabase_sync_api.dart`, `apps/mobile/lib/app/dependency/dependencies.dart`, `apps/mobile/lib/app/bootstrap.dart`, `apps/mobile/pubspec.yaml`, `apps/mobile/test/app/integrations/supabase_sync_api_test.dart`, `docs/TRD.md`, `docs/IMPLEMENTATION_PLAN.md`, `docs/BACKEND_SCHEMA.md`
- **Acceptance criteria:** the Supabase impl test covers both RPC bodies, the responses, and every error mapping; analyze, layering and every touched package's tests pass.
- **Validation:** `cd apps/mobile && flutter test test/app/integrations && cd ../.. && melos run analyze && melos run layering`

## Success Criteria

```success-criteria
GOAL: The phone pushes its outbox to sync_push and pulls sync_pull with last-write-wins, while signed in, on start, sign-in, reconnect and local writes, without losing a change.

SUCCESS CRITERIA:
- Repository behaviour (order, cap, ack by id, failures, LWW, skips, orphans, stale guard, profile) is tested on NativeDatabase.memory() | verify: cd packages/rewizyta_repositories && dart test
- SyncService, SyncStatusObserver, the response parsing and the v5 catalogue ids are tested | verify: cd packages/rewizyta_services && dart test
- SupabaseSyncApi maps RPC bodies and errors against a real PostgrestClient over MockClient | verify: cd apps/mobile && flutter test test/app/integrations/supabase_sync_api_test.dart
- Models still pass | verify: cd packages/rewizyta_models && dart test
- The app's tests still pass | verify: cd apps/mobile && flutter test
- No info, warning or error anywhere | verify: melos run analyze
- Layers point down | verify: melos run layering
- No secrets or PII | verify: melos run secrets

NON-GOALS:
- workmanager periodic sync, tombstones and the purge, the restore screen, the devices upload, PlannerSettings from the profile, sign-out and a second account, the offline banner UI, any SQL.

VERIFICATION COMMAND: (cd packages/rewizyta_models && dart test) && (cd packages/rewizyta_repositories && dart test) && (cd packages/rewizyta_services && dart test) && (cd apps/mobile && flutter test) && melos run analyze && melos run layering && melos run secrets
```

## Success Metrics

A signed-in phone with pending rows empties its outbox in one run against the
backend lane's RPCs, and a second phone signed in to the same account ends with
the same rows (checked by hand once both PRs are on staging).

## Dependencies & Risks

- **#37** (auth) must merge first; this PR retargets to `main` after it.
- **Backend lane** (`feat/m5-sync-rpcs`): built in parallel to the same
  contract. Points it has to honour: a server-side write to a profile column
  bumps `updated_at`, or the phone's LWW ignores it; `lat`, `lng`,
  `home_lat`, `home_lng` arrive as JSON numbers (the DTOs read `num`); a child
  of a rejected parent is rejected per row, not at commit.
- **Seeding before the first pull** (FINDING-17): with v5 ids a second phone
  that seeds before its first pull would write defaults with a newer
  `updated_at` that win LWW over the account's renamed or archived defaults.
  Resolved with the coordinator: while signed in, `copyDefaults` copies
  nothing until the first pull has finished. Visit items get UUID v5 of the
  equipment id in the visit id, so two phones never clash on
  `unique (visit_id, equipment_id)`.
- **Skipped rows stay skipped:** the cursor moves past them, so a build that
  later knows the value never re-pulls them until they change on the server.
  Accepted by `BACKEND_SCHEMA.md` "Principles"; flagged.
- **Due caches after a pull**: recomputed for the equipment the stored rows
  touch, inside the pull's transaction (`AppliedRows.equipmentIds`,
  `DueDateUpdater`), so hard rule 3 holds for pulled and stale rows too.

## References & Research

- Contract: `docs/BACKEND_SCHEMA.md` on `feat/m5-sync-rpcs` (174667d).
- Adapter pattern: `packages/rewizyta_services/lib/src/auth/`, `apps/mobile/lib/app/integrations/supabase_auth_api.dart`.
- Outbox: `packages/rewizyta_repositories/lib/src/database/outbox_writer.dart`.
- postgrest 2.9.1 `postgrest_builder.dart` (`_parseResponse`, POST not retried); supabase 2.16.5 `supabase_client.dart` (`_getAccessToken` rethrows `AuthException`).
- Related PRs: #36 (synced tables), #37 (auth).
