# QA report, issue #266, round 1

Verdict: S441 passes. The password button (`accountChangePassword`) has clear space above it at font scale 1.0 and 2.0, and the `databaseResetNotice` notice shows once after the local database is replaced.

- Branch: `issue/266-export-names-notice`, commit `5facd4b`
- Scope: S441 only.
- Device: Android emulator (API 33, Pixel 6 profile), debug build.
- Backend: a local stub server answering sign-in and sync with made-up, empty data. No real or local Supabase stack was used, and the stub is not in the repository.
- Driver: `adb` taps, text input and screenshots instead of Maestro flows.

## Failures

None.

## Warnings

None. No Flutter warnings or errors, and no unhandled exceptions, appeared in the logs that were read.

## Results

| Criterion | Result | Notes | Screenshot |
|---|---|---|---|
| S441: account screen, font scale 1.0 | ✅ | Clear space between the hint text (`accountEmailHint`) and the password button (`accountChangePassword`) on the e-mail card. Nothing cut off or overlapping on the card. | [r1-account-1.0.png](r1-account-1.0.png) |
| S441: account screen, font scale 2.0 | ✅ | The space above the button remains and the card text wraps without clipping. The content below the export button (`accountExport`) is off screen; scrolling was not checked. | [r1-account-2.0.png](r1-account-2.0.png) |
| S441: notice of S437 (`databaseResetNotice`), font scale 1.0 | ✅ | Shown on the first start after the database file was overwritten with non-database bytes. A dialog with the full message and one confirm button (the Material default label, no ARB key). | [r1-notice.png](r1-notice.png) |
| Notice appears once only | ✅ | Gone after the confirm button, and did not come back after sending the app to the background and resuming it, nor after a force stop and a new start. | none |
| Design | ⏭️ | No design linked. | none |

## Not checked

- The error report to the reporting service: this build has no analytics key, so nothing is observable.
- The notice when the background sync started the new database, and its absence after sign-out or account switch.
- The notice at font scale 2.0.
