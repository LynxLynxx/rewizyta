# QA report, issue #284, round 1

**Verdict:** S476 and the status bar criterion pass; no failures, no warnings.

Branch `issue/284-server-sign-out`, commit `45eca0d2`. Android emulator (`emulator-5580`), debug
build of this commit against the local Supabase stack, fresh install. Scope: only S476 and the
status bar; the other criteria of the issue were not checked here.

## Failures

None.

## Warnings

None. No `flutter` warnings or errors in logcat after the cold starts or at the end of the run.

## Results

| Criterion | Result | Notes | Screenshot |
|---|---|---|---|
| S476: restore screen with another account's unsent changes, font scale 1.0 | ✅ | `restoreOtherAccountTitle`, then `restoreOtherAccountLead` (2 changes) ending with its new last sentence; `restoreWipe` and `restoreSignOut` both on screen without scrolling. | [scale 1.0](r1-restore-scale1.png) |
| S476: the same at font scale 2.0 | ✅ | The lead is complete, including the new last sentence; both buttons are reached by scrolling. Neither button was pressed. | [top](r1-restore-scale2.png), [scrolled](r1-restore-scale2-scrolled.png) |
| S476: restore screen as the first screen after force-stop and start | ✅ | Cold launch at 1.0 and at 2.0 opens straight on the restore screen, status bar in the page colour. | [cold start, 1.0](r1-restore-cold.png), [cold start, 2.0](r1-restore-scale2.png) |
| Status bar has the page colour, restore screen | ✅ | Sampled pixels: status bar and page are both `#f6f4ef`, no grey scrim, also with content scrolled. | as above |
| Status bar has the page colour, cold start onto sign-in | ✅ | First launch of the fresh install; same colour, no scrim. | [sign-in](r1-signin-cold.png) |
| Today still looks right (glance) | ✅ | Seeded data after restore; status bar in the page colour, nothing cut off or overlapping. Not a cold start. | [Today](r1-today.png) |
| Design | ⏭️ | No design linked (`Design: none`). | |

## How the state was reached

Signed in as the seeded account, waited for the restore, removed the `adb reverse` to the local
server, added one client (two unsent changes), signed out accepting the unsent-changes dialog,
restored the `adb reverse` and signed in as a second local account created for this run. Font
scale was set back to 1.0. The app is left on the restore screen.

## Before

The same cold start onto sign-in on the unchanged build (`f8c677e3`): the status bar is grey, a translucent
scrim over the page colour. [before](before-signin-cold.png)
