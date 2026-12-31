# QA report, issue #128

**Final verdict (round 2, commit `7550035`):** round 1's failure is fixed and rechecked. After two refusals in dialogs `onboardingCallerContacts` now opens the app's own page in the phone's settings, and allowing the contacts there ends in `onboardingCallerOn`. No failures in round 2; see its warnings.

# Round 2 (S384 only)

Branch `LynxLynxx/issue-128-caller-step`, commit `7550035`, built and installed from that commit by `bash tool/qa_start.sh` (generated code refreshed first; no backend). Same AVD `rewizyta_qa`, API 33, `emulator-5580`.

## Failures

None.

## Warnings

1. ⚠️ **If Android destroys the activity while the settings are open, the app comes back on the Today screen, not on the caller step.** Seen twice: the AVD had "Don't keep activities" on (`always_finish_activities=1`), and the log shows `wm_destroy_activity ... MainActivity, always-finish`. The process survived. Expected for S384: back on the step with `onboardingCallerOn`. I did not check other screens under this option, or what the reopened step shows. The contacts grant itself held. [r2-dont-keep-activities-return.png](r2-dont-keep-activities-return.png)
2. ⚠️ **QA AVD state.** `qa_start.sh` does not set or reset that option, so something used this AVD earlier with it on. I set it to `0` and rebooted the guest (writing the value alone did not apply it). I left it at `0`.
3. ⚠️ **One attempt was discarded.** The screen changed between reads without any tap of mine (step 2 to 1 to 3, later one tab to another), and a tap aimed at "Don't allow" was logged by Android as "Allow". That click landed in Android's own permission dialog. I found no other process driving the emulator, but my watch of input events started only after the changes had stopped, so input through the emulator window is not ruled out. The results below come from later runs that checked the screen before every tap.
4. ⚠️ **Accepted known limit.** A contacts dialog raised by `onboardingCallerContacts` and dismissed with Back, with no answer ever given, opens the app's settings page. Not counted as a failure. [r2-back-dismiss-button.png](r2-back-dismiss-button.png)

## Results

S384 rows are from one uninterrupted run after the reboot (one app process, activity never destroyed). Reset before it: `am force-stop`, `pm revoke` and `pm clear-permission-flags ... user-set user-fixed` for `READ_CONTACTS`, `cmd role remove-role-holder` for `CALL_SCREENING`.

| Criterion | Result | Notes | Screenshot | Commit |
|---|---|---|---|---|
| S384: role allowed, contacts refused once | ✅ | `onboardingCallerNoContacts` with `onboardingCallerContacts`. Flags `USER_SET`. | [off](r2-off.png), [dialog](r2-contacts-dialog-1.png), [no contacts](r2-no-contacts.png) | `7550035` |
| `onboardingCallerContacts` after one refusal | ✅ | Shows the contacts dialog; no settings page started. | [dialog](r2-contacts-dialog-2.png) | `7550035` |
| **Second refusal made in a dialog does not open settings** | ✅ | Log: `clickedButton=16`, `result=7`, flags `USER_SET\|USER_FIXED`. 10 s later the app was still on the step, and the log had 0 starts of `APPLICATION_DETAILS_SETTINGS`. | [after second refusal](r2-second-refusal.png) | `7550035` |
| S384: `onboardingCallerContacts` after two refusals | ✅ | No dialog (`result=2`); the app's own "App info" page (Rewizyta) opens. | [app page](r2-app-settings.png) | `7550035` |
| S384: allow there, go back | ✅ | Permissions, Contacts, Allow, then Back three times: step 2 with `onboardingCallerOn` and `onboardingCallerSettings`. | [allowed](r2-allowed-in-settings.png), [on](r2-on.png) | `7550035` |
| App process kept on return from settings | ✅ | Same process id before and after; no activity destroy in the log. With "Don't keep activities" see warning 1. | none | `7550035` |
| `onboardingNext` and `back` | ✅ | `onboardingNext` opens `onboardingSourceTitle`; `back` returns to step 2 (`onboardingCallerOn`), `back` again to step 1. Tapped only in the `onboardingCallerOn` state; with the contacts permanently refused they were not rechecked at `7550035`. | [source](r2-source.png) | `7550035` |
| First-ever contacts dialog dismissed with Back, raised by `onboardingCallerEnable` | ✅ | Recorded: no settings page; `onboardingCallerNoContacts`; flags stay empty. | [after Back](r2-back-dismiss.png) | `7550035` |
| Contacts dialog dismissed with Back, raised by `onboardingCallerContacts`, no answer ever given | ⚠️ | Accepted known limit, not a failure: the app's settings page opens. One Back returns to the step, unchanged. | [app page](r2-back-dismiss-button.png) | `7550035` |

No `E/flutter`, `W/flutter` or fatal lines in the log windows checked. Round 1's other rows were not rerun; its warning about `onboardingCallerSettings` being absent without the contacts still shows on `r2-no-contacts.png`.

`bash tool/qa_stop.sh` was run once; afterwards no emulator was listed by `adb devices`. Docker was not started.

# Round 1

**Verdict:** S287 to S290 and the onboarding Maestro flow pass, but there is one failure outside those scenarios: once Android has permanently refused the contacts, `onboardingCallerContacts` does nothing.

Branch `LynxLynxx/issue-128-caller-step`, commit `edf9f98`. Emulator `rewizyta_qa`, API 33, debug build from `bash tool/qa_start.sh` (no `.env`, no backend, so there is no promo step and the first run has 3 steps).

## Failures

1. ❌ **`onboardingCallerContacts` is a dead button after a permanent refusal.** With the role held and `READ_CONTACTS` flagged `USER_SET|USER_FIXED`, I tapped `onboardingCallerContacts`. Expected: a dialog, or something that says what to do. Seen: no visible dialog, the same text and buttons, no message. Log: `GrantPermissionsViewModel: Permission grant result ... READ_CONTACTS ... result=2` (Android answered by itself). This state has no button to the phone's settings, so the step gives no way to allow the contacts (`onboardingNext` and `back` still work). The issue only says the button "asks for the contacts again", so the spec does not cover this case. A user would get here by refusing the contacts twice; here the flags came from the reset sequence described below. [r1-s289-dead-button.png](r1-s289-dead-button.png)

## Warnings

1. ⚠️ **No in-app way to switch the card off without the contacts.** `onboardingCallerSettings` is not shown in the `withoutContacts` state (as the table in the issue says). In S290 the contacts had to be allowed before the role could be taken away from the step. [r1-s290-back-on.png](r1-s290-back-on.png)

## Results

| Criterion | Result | Notes | Screenshot | Commit |
|---|---|---|---|---|
| `onboardingCallerContacts` after a permanent refusal | ❌ | Failure 1. | [dead button](r1-s289-dead-button.png) | `edf9f98` |
| S287 | ✅ | `onboardingCallerEnable`, role dialog, app chosen, contacts allowed: `onboardingCallerOn`. `onboardingNext` opens `onboardingSourceTitle`. A call shows the card (Jan Kowalski). | [off](r1-s287-off.png), [contacts dialog](r1-s287-contacts-dialog.png), [on](r1-s287-on.png), [source](r1-s287-source.png), [call](r1-s287-call.png) | `edf9f98` |
| S288 | ✅ | Role refused: `onboardingCallerRefused`, no contacts dialog. `onboardingSkip` opens `onboardingSourceTitle`. A call rings (`mCallState=1`) and shows no card. Buttons are greyed out while the dialog is open. | [dialog open](r1-s288-role-dialog.png), [refused](r1-s288-refused.png), [call](r1-s288-call.png) | `edf9f98` |
| S289 | ✅ | Contacts refused: `onboardingCallerNoContacts`, a call shows the card. With 601234567 saved as a phone contact, no card. `onboardingCallerContacts` and allow: `onboardingCallerOn`, the card shows again. The `onboardingCallerNoContacts` screen and the call without a contact are from the first attempt; the contact and allow parts are from a rerun on fresh permission flags (see below). | [no contacts](r1-s289-no-contacts.png), [call](r1-s289-call-nocontacts.png), [call from contact](r1-s289-call-contact.png), [on](r1-s289-on.png), [call after allow](r1-s289-call-on.png) | `edf9f98` |
| S290 | ✅ | After a refusal, `onboardingCallerSettings` opens the default apps. App chosen there, back: `onboardingCallerRefused` is gone (`withoutContacts` state). Contacts allowed, role set to none the same way, back: `onboardingCallerEnable`; a call shows no card. **Android did not kill the app** when the role was removed (same process id, same screen). | [default apps](r1-s290-default-apps.png), [back with role](r1-s290-back-on.png), [role removed](r1-s290-take-away.png), [back without role](r1-s290-back-off.png), [call](r1-s290-call-off.png) | `edf9f98` |
| Refused again, then no dialog | ✅ | Second tap: the dialog has "Don't ask again"; I tapped it and `Cancel`, and the third tap still opened the dialog. There I ticked the box and confirmed with "Set as default", "None" selected. The next tap opened no visible dialog (`denied always` in the log). The step looks like any refusal and its buttons are enabled. | [no dialog](r1-s288-no-dialog.png) | `edf9f98` |
| Step count stays the same across states | ✅ | 1, 2 and 3 of 3 seen; still 3 steps after refusals, settings round trips and role removal. | [profile](r1-s287-profile.png), [source](r1-s287-source.png) | `edf9f98` |
| Step count does not change while the screen loads | ⏭️ | The initial load was not sampled. | none | `edf9f98` |
| `onboarding.yaml` Maestro flow on `emulator-5580` | ✅ | Exit 0, every command `COMPLETED`. | none | `edf9f98` |
| `Verify` command | ⏭️ | Not in the scope of this run. | none | `edf9f98` |
| S283 to S286 (tests), docs, code criteria | ⏭️ | Not in the scope of this run. | none | `edf9f98` |
| Screen reader announces the result | ⏭️ | TalkBack not run. | none | `edf9f98` |
| Design | ⏭️ | No design linked. | none | `edf9f98` |

No `E/flutter` or fatal lines appeared in the log windows checked.

## Device state and how the cases were run

- **Before the cases:** no `CALL_SCREENING` holder, `READ_CONTACTS` not granted, no contacts on the AVD. Nothing needed clearing. A missed-call icon from earlier work was in the status bar.
- Taps were sent with `adb` and the screen read with `uiautomator` (Maestro was used for the flow only).
- From S288 on, the issue's reset commands were preceded or followed by `am force-stop`, so each case started from a cold app.
- After the "Don't ask again" check, `pm clear com.google.android.permissioncontroller` brought the role dialog back.
- **The reset commands in the issue do not give a fresh contacts permission.** After an allow and `pm revoke`, one "Don't allow" left `USER_SET|USER_FIXED`, which is how failure 1 was found. S289 and S290 were then run after `pm clear-permission-flags org.rsapps.rewizyta android.permission.READ_CONTACTS user-set user-fixed`; one refusal then left `USER_SET` only.
- The test contact was added and deleted with `adb shell content`.
- `bash tool/qa_stop.sh` was run once; `adb devices` was empty afterwards. The emulator did not inherit the build lock (it was held by other sessions' commands, shown by `lsof`).
