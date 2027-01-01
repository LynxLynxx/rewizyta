# QA round 1, issue #267

Verdict: S444 passes; after an in-place update from the build before the change to the build after it, the one client is still in the client list.

Branch `issue/267-release-build-tools`, commit `b55af76`. Scope: scenario S444 only; no other criteria, no design comparison.

## Failures

None.

## Warnings

- ⚠️ First launch after the update: the app log has an Android warning that `OnBackInvokedCallback` is not enabled for the application. No visible effect. The old build's log was not compared, so it is not known whether the warning is new.
- ⚠️ Startup log lines of the updated app are not in the captured app log, so a database-open error that was caught and logged at startup is not ruled out by it. The evidence that the database opened is the client row on screen.

## Results

| Criterion | Result | Notes | Screenshot |
|---|---|---|---|
| S444: app built before the change, with one client, is updated to the build after the change and the client is still there | ✅ | Client list shows the fixture client and a count of 1, before and after | [before](r1-before-update-clients.png), [after](r1-after-update-clients.png) |

## How it was run

Android emulator `emulator-5580`, debug builds without a backend.

1. Uninstalled the app, installed `baseline-debug.apk` (built from `origin/main`, as supplied; SHA-256 starts `a2e224c8`).
2. Went through the first run (reached from the More tab, ARB key `moreOnboarding`), chose manual entry and saved one client with an ASCII name and the fixture phone number. The last assert of that automation flow failed, although the client was saved and is visible in the "before" screenshot.
3. Installed `after-debug.apk` (this branch, as supplied; SHA-256 starts `8e97b95d`) with `adb install -r`. No uninstall, no data clear.
4. Launched the app and opened the Clients tab.

## Evidence that the update happened

| | Before | After |
|---|---|---|
| `firstInstallTime` | 2027-01-01 12:54:55 | 2027-01-01 12:54:55 |
| `lastUpdateTime` | 2027-01-01 12:54:55 | 2027-01-01 12:56:38 |
| SHA-256 of the installed `base.apk` | `a2e224c8…` | `8e97b95d…` |
| `versionCode` / `targetSdk` | 1 / 36 | 1 / 36 |

Logs after the update: the captured app log starts at 12:57:10, about 30 s after launch, so it covers only the later part of the run. No errors in it, no `flutter` warnings or errors in what the log buffer returned, and an empty crash buffer.

## Limits

- Both are debug builds with the same `versionCode`; a signed release update through a store was not tested.
- The client had a name and a phone number only; no equipment, visit or appointment.
- Only the list row was checked after the update, not the client card or the phone number.
