---
title: "feat(services): upload the push token as this phone's devices row"
type: feat
date: 2026-12-03
---

## feat(services): upload the push token as this phone's devices row - Standard

## Overview

M5 item "`devices` upload from `PushNotificationsService.onTokenRefresh`"
(`docs/IMPLEMENTATION_PLAN.md`). Stacked on #40 (sync service, on #37), which
gives `UserSessionObserver`, `SyncStateRepository` (`user_id`, `device_id`) and
a `SyncService` that pushes the outbox.

In scope: a services-tier `DevicesService` that keeps this phone's `devices`
row in step with the session and the push token, its DI registration and
bootstrap call, tests, and the docs.

Out of scope: FCM (M7), the restore flow and the account wipe (another slice),
sign-out (no `AuthService.signOut` yet), `PlannerSettings`, any SQL.

## Problem Statement / Motivation

Server pushes (V1, "3 clients due this week") need each phone's token in
`devices`. `DevicesRepository` already writes the row and its outbox entry,
but nothing calls it, and nothing mints `SyncStateKey.deviceId`.

The row id must be stable per phone and account, and must differ between two
accounts on one phone: the server's primary key is global, and a reused id
came back as a permanent 23505.

## Proposed Solution

### `DevicesService` (`rewizyta_services/lib/src/device/`)

- `devices_service.dart`: `abstract interface class DevicesService` with
  `void init()` (called once from bootstrap) and `Future<void> dispose()`.
- `devices_service_impl.dart`: `DevicesServiceImpl(PushNotificationsService,
  DevicesRepository, SyncStateRepository, TransactionRunner,
  UserSessionObserver, ReportingService, {required DevicePlatform platform,
  DateTime Function()? now})`.
- Both exported from `rewizyta_services.dart`.

Behaviour:

1. `init()` subscribes to `UserSessionObserver.watchSession()` and
   `PushNotificationsService.onTokenRefresh` (a refresh replaces the cached
   token). Each event queues one `_register()` on a future chain, so runs
   never interleave, and each run reads the latest session and token.
2. `_register()`:
   - The token: the cached one, else `getToken()`; none means no write.
   - Then, in one `TransactionRunner.run`, read the session and
     `sync_state.user_id` (after the token is in hand, so a session that
     ended or changed during `getToken()` never gets a row). No session, or
     an owner that is set and differs: no write (`SyncService` refuses that
     account too, and `sync_push` would store the row under the owner).
   - The id: `UUID v5(namespace: session.userId, name: SyncStateKey.deviceId)`,
     minting `deviceId` as a v4 on first use.
   - `find(id)`; upsert only when the row is missing, deleted, or holds
     another token (the brief: never write on every start). An existing row
     keeps `created_at` and gets the token, `updated_at` = now and a cleared
     `deleted_at`; a new row gets the injected platform and
     `created_at` = `updated_at` = now.
   - A failure is reported (`ReportingService.recordError`, reason
     `devices`) and the chain continues.
3. `dispose()` cancels the subscriptions and awaits the chain.

Sign-out writes nothing: a local soft-delete would never reach the server
(the sync stops without a session, refuses another account, and the same
account's return restores the row first). The gap is documented.

### Wiring (`apps/mobile`)

- `dependencies.dart`: `DevicesRepository` in tier 4; `DevicesService` in
  tier 7 with `dispose:`, platform from `defaultTargetPlatform`
  (`TargetPlatform.iOS` → `ios`, else `android`).
- `bootstrap.dart`: `get<DevicesService>().init()` after `reporting.init()`,
  next to `SyncService`.

### Tests (`packages/rewizyta_services/test/devices_service_impl_test.dart`)

Fakes in the test file: a push service with a `broadcast()` refresh
controller and a settable token; an in-memory `DevicesRepository` that
records upserts. Reused: `UserSessionObserverImpl`, `FakeTransactionRunner`,
`FakeSyncStateRepository(transaction:)`, `MockReportingService`. User ids are
real UUIDs (the v5 namespace); tokens are `'test-token-1'`-style strings.

- A token while signed in: one row, id `v5(A, deviceId)` (computed outside
  Dart), the platform, written in the transaction.
- `deviceId` minted once as a v4 and reused.
- A refresh: the same row, the new token, `created_at` kept.
- Nothing changed: the same token again, and a second service over the same
  fakes (a restart), write nothing.
- Sign-out: no write when the session ends; a refresh while signed out
  writes nothing; the same account back with the refreshed token writes one
  row with the same id.
- A second account: owner A with session B writes nothing and leaves A's row;
  owner unset with session B gets the B id.
- No token (the no-op): no write.
- A failing repository is reported with reason `devices`, and the next event
  still writes.
- `dispose` stops listening.

### Docs

- `BACKEND_SCHEMA.md`, "devices": the v5 id rule; `push_provider`,
  `app_version`, `last_seen_at` not written yet; the sign-out gap.
- `IMPLEMENTATION_PLAN.md`: tick the M5 line (2026-12-03), naming what is
  not done; M7's `FcmPushNotificationsService` sets `push_provider`.
- Stale comments: `Device` and `SyncStateKey.deviceId` ("minted on first
  run"), `PushNotificationsService.onTokenRefresh` ("the sync layer uploads
  it").

## Technical Considerations

- **Layering:** services → repositories only; no drift import; the platform
  comes from the app.
- **Sign-out gap:** while signed out, or under another account, the server
  row stays live with the token. The sign-out slice closes it by deleting
  the token at the vendor (`deleteToken()`, M7) or the row on the server
  while still signed in; a local wipe does not.
- **Owner unset:** the write is allowed; `SyncServiceImpl._checkAccount`
  claims the owner at the start of the run the same session event starts.
- **Security / privacy:** the token is never logged; error reports carry the
  exception only.

## Success Criteria

```success-criteria
GOAL: While signed in, this phone's devices row holds the current push token under a v5 id per account, written only when the token or the account changes.

SUCCESS CRITERIA:
- A token while signed in upserts a row with id v5(userId, deviceId) and the platform; deviceId is minted once | verify: cd packages/rewizyta_services && dart test test/devices_service_impl_test.dart
- A token refresh updates the token on the same row; the same token, or a restart with the same state, writes nothing | verify: cd packages/rewizyta_services && dart test test/devices_service_impl_test.dart
- A second account gets a different id; nothing is written without a session, without a token, or for another account than sync_state.user_id | verify: cd packages/rewizyta_services && dart test test/devices_service_impl_test.dart
- The service is registered and started | verify: grep -q "get<DevicesService>().init()" apps/mobile/lib/app/bootstrap.dart
- Analyzer, formatter and layering pass | verify: melos run format && melos run analyze && melos run layering
- Every touched package's tests pass | verify: cd packages/rewizyta_services && dart test && cd ../../apps/mobile && flutter test

NON-GOALS:
- FCM or any vendor adapter; requestPermission or init on the push service
- Anything on sign-out (deleteToken, a soft-delete, the wipe)
- push_provider, app_version, last_seen_at values
- Any SQL

VERIFICATION COMMAND: melos run format && melos run analyze && melos run layering && (cd packages/rewizyta_services && dart test) && (cd apps/mobile && flutter test)
```

## Success Metrics

None measurable before M7: the no-op adapter issues no token.

## Dependencies & Risks

- Stacked on #40 and #37; nothing runs against the real RPCs yet.
- A thrown `getToken()` is retried only on the next session event, token
  refresh or start; M7's adapter decides what an offline `getToken()` does.

## References & Research

- `packages/rewizyta_services/lib/src/sync/sync_service_impl.dart` (session
  subscription, `_checkAccount`)
- `packages/rewizyta_services/lib/src/catalog/catalog_service_impl.dart` (v5
  ids from the user id)
- `packages/rewizyta_repositories/lib/src/device/` (`DevicesRepository`)
- `supabase/schemas/synced/synced_tables.sql` on `feat/m5-synced-tables`
  (`devices`), `synced_functions.sql` on `feat/m5-sync-rpcs` (`sync_push`
  stamps `user_id = auth.uid()`)
- Related PRs: #37, #40
