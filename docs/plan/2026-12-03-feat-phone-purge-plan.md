---
title: "feat(app): apply the server's purges and purge old soft-deleted rows on the phone"
type: feat
date: 2026-12-03
---

## feat(app): apply the server's purges and purge old soft-deleted rows on the phone - Standard

> Changed after review (2026-12-04): the phone's own 30-day purge
> (`purgeDeleted`, `localPurgedAt`) was dropped. The phone deletes only what the
> server's `purged` names; see `TRD.md`, "Purge".

## Overview

The phone half of the M5 line "`purge-deleted` nightly cron (30 days) +
`tombstones`; `sync_push` rejects tombstoned ids; phone-side purge"
(`docs/IMPLEMENTATION_PLAN.md`). Stacked on #43 (devices, which holds #44
restore, #40 SyncService and #37 auth). The server half is #45; its
`docs/BACKEND_SCHEMA.md` ("`tombstones`", "The wire contract") is the
contract, and this branch does not edit those sections.

In scope: reading `purged` from both RPCs and applying it; recreating a
purged service type that local equipment still uses (owner decision D-20,
2026-12-03); a new device id when this phone's own `devices` row is purged;
keeping "restore defaults" off a tombstoned v5 id; the phone's own 30-day
purge; tests; `TRD.md` and `IMPLEMENTATION_PLAN.md`.

Out of scope: `supabase/` (it is #45's), the sections of
`BACKEND_SCHEMA.md` #45 owns, a scheduler package, the visit-item v5 id
after a purge (flagged to the owner, below).

## Problem Statement / Motivation

From #45 on, the server hard-deletes rows soft-deleted more than 30 days ago,
refuses their ids for good, and lists them under `purged` in both RPCs. A
phone that ignores the key keeps the rows forever and keeps pushing pending
entries the server answers `purged` or rejects 23503 forever (a payload that
names a purged parent). A default re-added after its purge would vanish on
every push, because its deterministic v5 id stays tombstoned.

## Proposed Solution

### Wire (`rewizyta_services/lib/src/sync/sync_api.dart`)

`SyncPushResponse` and `SyncPullResponse` get `purged`
(`Map<String, List<String>>`, `const {}` by default). A missing key reads as
`{}`; a non-list or a non-string id is a server failure, like the other keys.

### Repository (`SyncRepository`, `SyncStateKey`)

- `Future<PurgedRows> applyPurged(Map<String, List<String>> purged)`, in one
  transaction:
  - Deletes the held ids in the server's order: clients, equipment,
    appointments, visits, visit items, reminders, devices, service types,
    trades. Unknown tables (and `profiles`) are ignored; ids it does not hold
    are skipped. The local foreign keys already mirror the server's actions
    (checked: cascade on `client_id`, `visit_id`, `visit_items.equipment_id`;
    set null on `visits.appointment_id`, `reminders.equipment_id` and
    `appointment_id`, `service_types.trade_id`; no action on
    `equipment.service_type_id`).
  - A service type that equipment (deleted or not) still points at is left
    and returned in `PurgedRows.keptServiceTypes`: its foreign key has no
    action and is deferred, so deleting it would fail the commit.
  - When anything was deleted: drops every outbox entry of a known table
    whose row is gone, by `(entity, entity_id)` (cascaded children and
    entries written during a push included); then each pending entry of
    `visits`, `reminders` or `service_types` whose payload names a link the
    row no longer has is written again through `OutboxWriter.upsertSynced`
    from the row as it stands (DTO JSON), which replaces the entry under a
    new id, so the next run sends it.
  - Reads, before deleting anything, the equipment of the listed visits and
    visit items, and returns the ones that still exist afterwards
    (`PurgedRows.equipmentIds`), whose due dates the caller recomputes.
- `Future<bool> purgeDeleted(DateTime before)`, in one transaction: returns
  false and does nothing while the outbox holds any entry (checked inside the
  transaction); otherwise deletes rows with `deleted_at < before` in the same
  order, a service type only once no equipment points at it, and writes no
  outbox entry. No 12-month reminder rule: the server's `purged` removes those.
- `SyncStateKey.purgedDefaultIds` (JSON list) and
  `SyncStateKey.localPurgedAt` (ISO text).

### Catalogue (`CatalogService`)

- `CatalogServiceImpl` takes `required String Function(ServiceTypeTemplate)
  serviceTypeName`, wired in `dependencies.dart` from
  `lookupAppLocalizations(const Locale('pl'))` and `localizedName`.
- `Future<void> recordPurged(Iterable<String> ids)`: keeps the ids that equal
  one of the default v5 ids for the signed-in user (trades and service
  types) in `purgedDefaultIds`.
- `_defaultId(template)` takes a v4 when the v5 id is recorded;
  `ensureDefaults` counts a recorded default as a deleted one.
- `Future<void> recreateServiceTypes(Iterable<String> ids)` (D-20): for each
  held type, the copy `UUID v5(namespace: id, name: 'recreated')`; an
  existing local copy is reused as it is; otherwise a live copy with
  `template` null, `name` = the row's name or `serviceTypeName(template)`,
  every other column kept, `updated_at` now. Every equipment row on the type,
  deleted or not, is re-pointed with `updated_at` now; due dates recomputed
  (they move only when a reused copy has another cycle). One
  `TransactionRunner.run`, a savepoint inside the sync's.
  `EquipmentRepository.findByServiceType` gets `{bool includeDeleted = false}`,
  tested in the repository suite.

### Devices (`DevicesService`)

`Future<void> purged(Iterable<String> ids)`: queued like `_register`; when
the signed-in account's own id (`v5(user id, device_id)`) is listed, mints a
new `device_id` (even with no token) and registers again. Another phone's
purged row changes nothing.

### Sync (`SyncServiceImpl`)

Takes `DevicesService`. One `_applyPurged(purged)` used by both RPCs, inside
their transaction:

1. `_catalog.recordPurged(trades + service types)`.
2. `_repository.applyPurged(purged)`.
3. Kept service types: `_catalog.recreateServiceTypes(kept)`, then
   `_repository.applyPurged({'service_types': kept})`.
4. The returned equipment goes through `_stored` (due dates, skipping
   incomplete equipment).

Pull: after `applyPulled`, before `server_now` is written. Push: after
`recordFailures`, `acknowledge` and `applyStale`. After each commit, a listed
`devices` id goes to `_devices.purged(ids)` (not awaited; it reports its own
errors). After a successful run, the local purge when `localPurgedAt` is 24 h
old or unset: `purgeDeleted(now - 30 days)`, and `localPurgedAt` is written
only when it ran.

### Docs

- `TRD.md`: the phone side inside "### Purge", next to the server's text
  (after merging main's version of that section); the two new `sync_state`
  keys in `BACKEND_SCHEMA.md`, "sync_state".
- `IMPLEMENTATION_PLAN.md`: tick the M5 line with the phone side and a
  "Not yet".

## Technical Considerations

- **Layering:** services → repositories → models; drift stays in
  repositories; the label crosses in from the app as a function.
- **No backend:** `sync()` returns without a session and the outbox never
  drains, so the local purge never runs. It would purge nothing anyway:
  every soft-deleted row keeps its delete pending.
- **Ceilings:** one permanently rejected entry stalls the local purge (the
  server's `purged` still removes the rows); a phone restored with
  `since = null` learns a default's tombstone only from the push that
  re-adds it, so that one re-add vanishes once and the next takes a v4.
- **Race:** the local purge can run before the server's. A parent another
  phone restores in that window comes back without the children this phone
  cascaded away until they change again on the server.
- **Owner flag, D-20 on the push path:** the contract runs it where the
  push's stale rows are stored, before the same run's pull. Equipment that
  another phone moved off the purged type, not yet pulled here, is re-pointed
  to the copy with `updated_at` now and wins last-write-wins over that move.
- **Owner flag:** a visit item's id is `v5(visit id, equipment id)`. Ticking
  again an item purged a month after it was unticked reuses a tombstoned id,
  so the tick vanishes on every push. Not in the contract; not fixed here.

## Success Criteria

```success-criteria
GOAL: The phone applies the server's `purged` from both RPCs as #45's contract says, and purges its own rows soft-deleted more than 30 days ago without touching a pending change.

SUCCESS CRITERIA:
- Both responses parse `purged`, missing as {} | verify: very_good_cli test packages/rewizyta_services (sync_api_test.dart)
- applyPurged deletes held ids with cascade and set-null children, drops their outbox entries, rewrites set-null children's pending entries, skips unknown ids, keeps referenced service types | verify: very_good_cli test packages/rewizyta_repositories (sync_repository_impl_test.dart)
- purgeDeleted skips while the outbox is not empty, deletes old soft-deleted rows in order, keeps service types in use | verify: very_good_cli test packages/rewizyta_repositories
- D-20: a purged type with equipment (deleted or not) is recreated (v5 id, template null, label as name), equipment re-pointed, outbox entries written, purged type gone | verify: very_good_cli test packages/rewizyta_services (catalog_service_impl_test.dart, sync_service_impl_test.dart)
- Restore defaults takes a v4 id for a recorded purged default | verify: very_good_cli test packages/rewizyta_services
- This phone's purged devices row mints a new device id and registers; another phone's does nothing | verify: very_good_cli test packages/rewizyta_services (devices_service_impl_test.dart)
- SyncService applies purged in the pull's transaction before the cursor and in the push's after the acknowledgement, and runs the local purge at most daily | verify: very_good_cli test packages/rewizyta_services
- findByServiceType returns live rows by default and deleted ones with includeDeleted | verify: very_good_cli test packages/rewizyta_repositories (equipment_repository_impl_test.dart)
- Push-path cases: D-20 from a push's purged, a devices id from a push, recordPurged ignoring non-default ids and a signed-out phone, a failing applyPurged leaving last_pulled_at unmoved | verify: very_good_cli test packages/rewizyta_services
- Analyzer, layering, secrets pass | verify: melos run analyze && melos run layering && melos run secrets
- The app still builds its DI | verify: very_good_cli test apps/mobile

NON-GOALS:
- Anything in supabase/ or the #45-owned BACKEND_SCHEMA sections
- The visit-item v5 id after a purge
- A scheduler package; the 12-month reminder rule on the phone

VERIFICATION COMMAND: melos run gen && melos run l10n && melos run analyze && melos run layering && melos run secrets, plus the very_good_cli MCP test tool on packages/rewizyta_repositories, packages/rewizyta_services and apps/mobile
```
