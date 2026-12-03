---
title: "feat(app): restore an account on a new phone"
type: feat
date: 2026-12-03
---

## feat(app): restore an account on a new phone - Standard

## Overview

Two open M5 lines (`docs/IMPLEMENTATION_PLAN.md`): "Restore-on-new-phone flow"
and "Signing in as a different account on a phone that still holds another
account's local rows: wipe or refuse" (decided: wipe).

- **The restore gate.** With a backend, a session whose account's first pull
  has not completed on this phone goes to the restore screen (`/restore`),
  which shows progress while the first `sync()` runs. The gate leaves for Dziś
  the moment the pull commits. The condition is in the same `sessionRedirect`
  as Logowanie; no screen checks it.
- **A different account.** When the session's user is not the stored
  `sync_state.user_id`, the sync wipes the previous account's local data in one
  transaction (`SyncRepository.wipe()`), then restores. When the previous
  account still has unsent changes, the restore screen asks first: "Usuń i
  kontynuuj" wipes, "Wyloguj" signs out.

Stacked on #40 (`feat/m5-sync-service`), itself on #37.

Out of scope: the sign-out button in Settings (M7), the `devices` upload,
`PlannerSettings` from the profile, tombstones and the purge, the wipe after an
account deletion (M7), `workmanager`, any SQL.

## Problem Statement / Motivation

Journey 6 ("Lost phone") ends on Dziś with everything back. Today a sign-in on
a new phone opens Dziś at once on an empty database while the first pull runs
unseen; an offline first pull leaves an empty app with no explanation, and the
catalogue is not copied until the pull lands. A second account on the same
phone is refused by `SyncService` (`unauthorized`) and shows the first
account's clients.

## Proposed Solution

Decisions D-03 to D-14 in the decision log; the PR body carries the summary.

### 1. Models (`rewizyta_models`)

- `SyncFailure.otherAccount`: the phone holds another account's unsent
  changes; nothing syncs until the user discards them or signs out. The
  `unauthorized` doc drops "or the phone holds another account's rows".
- `SyncStatus.restoredUserId` (`String?`, `Optional` in `copyWith`): the
  account whose first pull has completed on this phone, so whose data the
  local database holds; null on a new phone, during an unfinished restore and
  after a wipe.

### 2. Repository (`rewizyta_repositories`)

- `SyncRepository.wipe()`: in one transaction deletes every synced table in
  reverse `tables` order (children first), the outbox, all of `sync_state`
  (`device_id` included: it is the `devices` row id, the previous account's on
  the server) and the `app_settings` keys `onboarding_done` and
  `contacts_import_done`; `theme_mode` stays (D-04). `DELETE`, so
  `sqlite_sequence` keeps outbox ids rising. Only `SyncService` calls it.
- Docs on `AppSettingKey`: device keys survive an account change; the two
  progress keys do not.

### 3. Services (`rewizyta_services`)

- `AuthApi.signOut()` / `NoopAuthApi` / `SupabaseAuthApi`
  (`app/integrations/`, `_auth.signOut()` with the 20 s timeout, any failure
  swallowed: gotrue drops the local session and emits `signedOut` before it
  calls the server). `AuthService.signOut()` calls it and sets the observer to
  null. Never throws.
- `SyncService`:
  - `Future<void> init()` (was `void`): reads `user_id` and `last_pulled_at`
    into `status.restoredUserId` before subscribing; bootstrap awaits it before
    `runApp`, so the gate knows without the network. A failed read is reported
    and counts as not restored, so the app still starts.
  - A session change clears `lastError`, so a new session's restore never
    starts from the previous session's failure; a sign-out also drops a
    pending agreement to discard.
  - `bool get isRestored`: a session exists and its user is
    `status.restoredUserId`.
  - The run's account check: same owner → go on. No owner → store the user.
    Another owner → in one transaction: if the outbox has an entry and the user
    has not agreed to discard it, stop with `otherAccount` (no retry);
    otherwise `SyncRepository.wipe()`, store the user, clear
    `restoredUserId`.
  - After the pull commits: `restoredUserId = userId`, even when the push of
    the same run failed.
  - `Future<void> wipeOtherAccount()`: records that the signed-in user agreed
    and calls `sync()`, so the wipe runs inside a run (one at a time). The
    agreement clears when used and on sign-out.

### 4. Blocs (`rewizyta_blocs`)

- `SessionState(SessionGate gate)` with `enum SessionGate { signedOut,
  restoring, ready }` (the stages are exclusive; M7's onboarding adds one).
  `SessionCubit(AuthService, SyncService)` starts from the getters and, on
  every session or status event, emits from `AuthService.session` and
  `SyncService.isRestored` (never the payloads, so the two inputs never
  disagree).
- `RestoreCubit(SyncService, AuthService)`; a sealed `RestoreState`:
  `RestoreRunning`, `RestoreFailed(SyncFailure)`,
  `RestoreOtherAccount(int unsentCount)`, mapped from `SyncStatus` (running
  while `isSyncing` or with no failure; `otherAccount` →
  `RestoreOtherAccount(pendingCount)`). Methods: `retry()` (`sync()` only
  from `RestoreFailed`, so a resume never flickers the confirmation),
  `wipeOtherAccount()`, `signOut()`. No error side-channel: `sync()` and
  `signOut()` never throw. A local database fault sets no `lastError`; the
  screen keeps its spinner while the service retries (reported, a known
  limit).
- `rewizyta_view_models`: `SyncFailureX.localizedMessage(context)` (state, as
  `ClientValidationErrorX`), every value including `otherAccount`.

### 5. App (`apps/mobile`)

- `RestoreRoute` (`/restore`, `routes/routing/restore_route.dart`, outside the
  shell), spread in `routes.dart`.
- `sessionRedirect({gate, location})`: `signedOut` → `/sign-in`;
  `restoring` → `/restore`; `ready` → leave `/sign-in` and `/restore` for
  Dziś.
- `RestorePage` / `RestoreView` (`pages/restore/restore_page.dart`): a
  heading in a live region; running: a labelled
  `CircularProgressIndicator` and the lead; failed: the Polish reason and
  "Spróbuj ponownie"; other account: the count, "Usuń i kontynuuj" in the
  error colour; "Wyloguj" as a text button in every state;
  `AppLifecycleListener(onResume: retry)`. No back navigation out of it
  (the gate holds the route anyway).
- Strings in `app_pl.arb` (`restore…`), plural for the count.
- DI: `RestoreCubit` factory; `SessionCubit` gets `SyncService`.
- Bootstrap: `await SyncService.init()`.

### 6. Docs

APP_FLOW (gates diagram, restore and other-account bullets, Screens row,
"Destructive actions": the one other confirmed action), TRD "Triggers",
BACKEND_SCHEMA `sync_state` / `app_settings`, IMPLEMENTATION_PLAN (tick both
lines, 2026-12-03).

## Technical Considerations

- Layers: the cubit injects services only; drift stays below services.
- The gate is off without a backend, so e2e and Maestro open on Dziś.
- Privacy: no ids or values in logs; the wipe removes the previous account's
  personal data from the phone.

## Implementation Phases

### Phase 1: Models, repository wipe

- **Status:** Done
- **Scope:** `SyncFailure.otherAccount`, `SyncStatus.restoredUserId`, `SyncRepository.wipe()` with its in-memory database test.
- **Files touched:** `packages/rewizyta_models/lib/src/sync/sync_exceptions.dart`, `packages/rewizyta_models/lib/src/sync/sync_status.dart`, `packages/rewizyta_repositories/lib/src/sync/sync_repository.dart`, `packages/rewizyta_repositories/lib/src/sync/sync_repository_impl.dart`, `packages/rewizyta_repositories/lib/src/settings/app_settings_repository.dart`, `packages/rewizyta_repositories/test/sync_repository_impl_test.dart`
- **Acceptance criteria:** The wipe test shows every synced table, the outbox and sync_state empty, `theme_mode` kept, the two progress keys gone, and a new outbox id above the wiped ones.
- **Validation:** `cd packages/rewizyta_repositories && flutter test && cd ../rewizyta_models && dart test`

### Phase 2: Services

- **Status:** Not started
- **Scope:** Sign-out through the auth API and service; `SyncService.init()` async, `isRestored`, the wipe in the account check, `wipeOtherAccount()`; bootstrap awaits init.
- **Files touched:** `packages/rewizyta_services/lib/src/auth/*.dart`, `packages/rewizyta_services/lib/src/sync/sync_service.dart`, `packages/rewizyta_services/lib/src/sync/sync_service_impl.dart`, `packages/rewizyta_services/test/sync_service_impl_test.dart` (existing `init()` calls awaited), `packages/rewizyta_services/test/auth_service_impl_test.dart`, `apps/mobile/lib/app/integrations/supabase_auth_api.dart`, `apps/mobile/test/app/integrations/supabase_auth_api_test.dart`, `apps/mobile/lib/app/bootstrap.dart`
- **Acceptance criteria:** Tests cover init loading the restored account and surviving a failed read; the pull setting it, also after a failed push; a silent wipe with an empty outbox; a stop with `otherAccount` otherwise; `wipeOtherAccount()` wiping then pulling; another account's agreement not applying, and a sign-out dropping it; a failed wipe changing nothing; no wipe with no owner; a session change clearing `lastError`; sign-out clearing the session offline.
- **Validation:** `cd packages/rewizyta_services && dart test`

### Phase 3: Blocs, route, page, gate

- **Status:** Not started
- **Scope:** `SessionState(SessionGate)`, `SessionCubit` on two services, `RestoreCubit` and its sealed state, `SyncFailureX`, `/restore`, `RestorePage`/`RestoreView`, Polish strings, `sessionRedirect` with the restore gate, DI. One phase, since the cubit's constructor and the router change together.
- **Files touched:** `packages/rewizyta_blocs/lib/src/session/*.dart`, `packages/rewizyta_blocs/lib/src/restore/*.dart`, `packages/rewizyta_blocs/lib/rewizyta_blocs.dart`, `packages/rewizyta_blocs/test/session_cubit_test.dart`, `packages/rewizyta_blocs/test/restore_cubit_test.dart`, `packages/rewizyta_view_models/lib/src/sync/sync_failure_x.dart`, `packages/rewizyta_view_models/lib/rewizyta_view_models.dart`, `packages/rewizyta_view_models/test/sync_failure_x_test.dart`, `apps/mobile/lib/router/**`, `apps/mobile/lib/pages/restore/restore_page.dart`, `apps/mobile/lib/app/dependency/dependencies.dart`, `packages/rewizyta_localization/lib/l10n/app_pl.arb`, `apps/mobile/test/router/app_router_factory_test.dart`, `apps/mobile/test/pages/restore/restore_page_test.dart`
- **Acceptance criteria:** Cubit tests cover every status mapping, a status-only event flipping the gate, retry only from a failure, wipe and sign-out. Router tests: no backend opens Dziś; a session with no pull opens `/restore` without the tab bar; another account's session opens `/restore`; the gate moves to Dziś when the pull lands; a sign-out from `/restore` opens Logowanie; the `sessionRedirect` table. Page tests: each state's text and buttons.
- **Validation:** `cd packages/rewizyta_blocs && flutter test && cd ../rewizyta_view_models && flutter test && cd ../../apps/mobile && flutter test`

### Phase 4: Docs

- **Status:** Not started
- **Scope:** APP_FLOW, TRD, BACKEND_SCHEMA, IMPLEMENTATION_PLAN.
- **Files touched:** `docs/APP_FLOW.md`, `docs/TRD.md`, `docs/BACKEND_SCHEMA.md`, `docs/IMPLEMENTATION_PLAN.md`
- **Acceptance criteria:** Both M5 lines ticked with 2026-12-03; APP_FLOW names the restore gate and the other-account confirmation.
- **Validation:** `grep -q "\[x\] Restore-on-new-phone" docs/IMPLEMENTATION_PLAN.md`

## Success Criteria

```success-criteria
GOAL: A signed-in phone that does not hold the account's restored data shows the restore screen until the first pull commits, and another account's data is wiped (after a confirmation when changes are unsent) before it.

SUCCESS CRITERIA:
- The gate sends a session without a completed first pull of its account to /restore and leaves for Dziś when it commits | verify: cd apps/mobile && flutter test test/router/app_router_factory_test.dart
- Without a backend the app still opens on Dziś | verify: cd apps/mobile && flutter test test/router/app_router_factory_test.dart
- The wipe empties every synced table, the outbox and sync_state in one transaction and keeps theme_mode | verify: cd packages/rewizyta_repositories && flutter test test/sync_repository_impl_test.dart
- SyncService wipes silently with an empty outbox, stops with otherAccount otherwise, and wipes after wipeOtherAccount() | verify: cd packages/rewizyta_services && dart test test/sync_service_impl_test.dart
- Sign-out works offline | verify: cd apps/mobile && flutter test test/app/integrations/supabase_auth_api_test.dart
- The restore screen shows progress, failures with "Spróbuj ponownie", and the confirmation with the count | verify: cd apps/mobile && flutter test test/pages/restore/restore_page_test.dart
- Format, analysis and layering pass | verify: melos run format && melos run analyze && melos run layering
- No secrets or personal data | verify: melos run secrets
- A restore against a running backend lands on Dziś | verify: manual 1. supabase start, run the app with a .env for it; 2. sign in on a phone with an empty database; 3. see the restore screen, then Dziś with the account's rows; 4. sign out, sign in as another account with unsent changes and see the confirmation with the count

NON-GOALS:
- The Settings sign-out button, account deletion's wipe, workmanager, paging the first pull, the devices upload

VERIFICATION COMMAND: melos run format && melos run analyze && melos run layering && (cd packages/rewizyta_repositories && flutter test) && (cd packages/rewizyta_services && dart test) && (cd packages/rewizyta_blocs && flutter test) && (cd apps/mobile && flutter test) && melos run secrets
```

## Success Metrics

Journey 6 completes on a test account; no report of another account's clients
on a phone.

## Dependencies & Risks

- #40 and #37 must merge first.
- The first pull is one call with a 60 s timeout; a very large account on a
  slow link may not finish (server-side paging is a separate item).
- The previous account's `devices` row keeps this phone's push token until the
  devices slice handles it; that slice must mint `device_id` when absent.

## References & Research

- Gate pattern: `apps/mobile/lib/router/app_router_factory.dart`
- Page pattern: `apps/mobile/lib/pages/sign_in/sign_in_page.dart`
- Sync: `packages/rewizyta_services/lib/src/sync/sync_service_impl.dart`
- gotrue `signOut` (pinned): local session removed before the server call
- Related PRs: #37, #40
