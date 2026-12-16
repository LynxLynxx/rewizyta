---
title: "feat(app): the offline banner and offline confirmations"
type: feat
date: 2026-12-16
---

## feat(app): the offline banner and offline confirmations

## Overview

Step 2 of `docs/plan/2026-12-09-feat-remaining-ui-plan.md`: C1 (the banner),
C2 (the toast) and the state C3 reads. Behaviour: `docs/APP_FLOW.md`,
"Cross-cutting behaviour", "Offline"; looks: `docs/DESIGN_BRIEF.md`,
principle 5 ("Calm offline"). Decided on 2026-12-16:

- **The connection is a field of `SyncStatus`** (`isOnline`, true until the
  phone reports otherwise). `SyncServiceImpl` already listens to
  `connectivity_plus` through its `online` stream, so it writes the field
  there; no new service, observer or adapter.
- **A build without a backend never shows the banner.** Its `online` stream is
  empty and nothing is ever sent, so "do wysłania" would be a lie.
- **One app-wide `ConnectionCubit`** over `SyncService`, provided above
  `MaterialApp` by `App`, because confirmations in every page read it.
- **The banner is in the shell only**, above the tab's page. Klient, the forms
  and the sheets cover the shell and show no banner.
- **No count at zero.** "0 do wysłania" says nothing.
- **C3 ("Wymaga internetu") has no caller yet**, so no widget here. The export
  and delete slice (A3) builds it with its first button, on `ConnectionCubit`.

## Context

- The plugin emits the current state when listened to, on both platforms, so a
  start in airplane mode reports offline without a change. On iOS it drops
  events while the app is in the background and expects a check afterwards.
- `SyncStatusObserver.watchStatus()` seeds on subscribe; `SyncStatus` is
  Equatable and changes go through `copyWith`.
- App-wide cubits: `SessionCubit` is the pattern (lazy singleton with
  `dispose:`, resolved in `bootstrap`, passed down).
- The prototype's banner: margin 4 / 12 / 0, padding 8 × 12, radius 8, ink
  background, paper text at 13 px; the count on the right in the mono font and
  the accent colour. Texts: "Bez zasięgu. Wszystko działa." and "{n} do
  wysłania". Its offline toast: "Zapisano. … Wyślemy, gdy wróci zasięg."

## Implementation Phases

### Phase 1: Connection state and the banner

**Status:** Done

**Scope:** `SyncStatus.isOnline`, written by `SyncServiceImpl` from its
`online` stream; `isOnline` in `connectivity_online.dart` also re-checks the
connection when the app resumes; `ConnectionCubit` / `ConnectionState`-like
state (`isOffline`, `pendingCount`; do not reuse Flutter's `ConnectionState`
name); `App` provides it; `OfflineBanner` in the shell; `pumpApp` provides a
default online cubit that a test can replace.

**Files touched:** `packages/rewizyta_models/lib/src/sync/sync_status.dart`,
`packages/rewizyta_services/lib/src/sync/sync_service_impl.dart`,
`packages/rewizyta_blocs/lib/src/connection/*`, the blocs barrel,
`apps/mobile/lib/app/integrations/connectivity_online.dart`,
`apps/mobile/lib/app/dependency/dependencies.dart`,
`apps/mobile/lib/app/app.dart`, `apps/mobile/lib/app/bootstrap.dart`,
`apps/mobile/lib/pages/shell/app_shell.dart`,
`apps/mobile/lib/pages/shell/widgets/offline_banner.dart`,
`apps/mobile/test/helpers/pump_app.dart`, `app_pl.arb`, tests.

**Acceptance criteria:** going offline shows the banner on every tab, under the
status bar, and coming back hides it; the count follows the outbox and is
absent at zero; an offline start shows it; the page below keeps its position
and state, does not jump behind the status bar and does not double its top
padding; the shell's `Scaffold` is never inside a builder; a screen reader
announces the banner when it appears; it wraps instead of clipping at 200%
text scale; no banner without a backend; a resume re-checks the connection.

**Validation:** `melos run gen`, `melos run l10n`, `melos run analyze`,
`melos run layering`, `melos run test`.

### Phase 2: Offline confirmations and docs

**Status:** Not started

**Scope:** one helper in `apps/mobile/lib/common/` that shows a write's
confirmation and, offline, adds "Wyślemy, gdy wróci zasięg."; every
confirmation of a local write that syncs goes through it: client added, saved
and deleted, visit saved and deleted, booked and cancelled, route ordered, no
show, settings saved, catalogue saved and defaults restored. Not: errors, the
sign-in code, a copied address, an app that did not open, and equipment
removed from an unsaved form.

**Files touched:** `apps/mobile/lib/common/` (the helper),
`apps/mobile/lib/pages/{booking,catalog,clients,settings,today,visits}/`,
`app_pl.arb`, tests, `docs/APP_FLOW.md`, `docs/TRD.md` ("Triggers" says the
banner is not built), `docs/IMPLEMENTATION_PLAN.md` where it mentions the
banner, `docs/plan/2026-12-09-feat-remaining-ui-plan.md` (C1 and C2 done, C3
moved to A3, step 2 of the order).

**Acceptance criteria:** online, every confirmation reads as today; offline,
each one listed above ends with the sentence, with one full stop between the
two; undo actions still work; the connection is read when the toast shows, not
when the sheet opened; no hardcoded Polish.

**Validation:** the same commands as Phase 1.

## Not in this slice

- "Wymaga internetu" on buttons (with A3).
- The periodic background run (`workmanager`).
- The sync line on Konto from the prototype ("Ostatnio wysłano dziś o 09:38").
