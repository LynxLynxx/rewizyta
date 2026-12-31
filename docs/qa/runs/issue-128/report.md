# QA report, issue #128, round 1

**Verdict:** S287 to S290 and the onboarding Maestro flow pass, but there is one failure outside those scenarios: once Android has permanently refused the contacts, `onboardingCallerContacts` does nothing.

Branch `LynxLynxx/issue-128-caller-step`, commit `edf9f98`. Emulator `rewizyta_qa`, API 33, debug build from `bash tool/qa_start.sh` (no `.env`, no backend, so there is no promo step and the first run has 3 steps).

## Failures

1. ❌ **`onboardingCallerContacts` is a dead button after a permanent refusal.** With the role held and `READ_CONTACTS` flagged `USER_SET|USER_FIXED`, I tapped `onboardingCallerContacts`. Expected: a dialog, or something that says what to do. Seen: no visible dialog, the same text and buttons, no message. Log: `GrantPermissionsViewModel: Permission grant result ... READ_CONTACTS ... result=2` (Android answered by itself). This state has no button to the phone's settings, so the step gives no way to allow the contacts (`onboardingNext` and `back` still work). The issue only says the button "asks for the contacts again", so the spec does not cover this case. A user would get here by refusing the contacts twice; here the flags came from the reset sequence described below. [r1-s289-dead-button.png](r1-s289-dead-button.png)

## Warnings

1. ⚠️ **No in-app way to switch the card off without the contacts.** `onboardingCallerSettings` is not shown in the `withoutContacts` state (as the table in the issue says). In S290 the contacts had to be allowed before the role could be taken away from the step. [r1-s290-back-on.png](r1-s290-back-on.png)

## Results

| Criterion | Result | Notes | Screenshot |
|---|---|---|---|
| `onboardingCallerContacts` after a permanent refusal | ❌ | Failure 1. | [dead button](r1-s289-dead-button.png) |
| S287 | ✅ | `onboardingCallerEnable`, role dialog, app chosen, contacts allowed: `onboardingCallerOn`. `onboardingNext` opens `onboardingSourceTitle`. A call shows the card (Jan Kowalski). | [off](r1-s287-off.png), [contacts dialog](r1-s287-contacts-dialog.png), [on](r1-s287-on.png), [source](r1-s287-source.png), [call](r1-s287-call.png) |
| S288 | ✅ | Role refused: `onboardingCallerRefused`, no contacts dialog. `onboardingSkip` opens `onboardingSourceTitle`. A call rings (`mCallState=1`) and shows no card. Buttons are greyed out while the dialog is open. | [dialog open](r1-s288-role-dialog.png), [refused](r1-s288-refused.png), [call](r1-s288-call.png) |
| S289 | ✅ | Contacts refused: `onboardingCallerNoContacts`, a call shows the card. With 601234567 saved as a phone contact, no card. `onboardingCallerContacts` and allow: `onboardingCallerOn`, the card shows again. The `onboardingCallerNoContacts` screen and the call without a contact are from the first attempt; the contact and allow parts are from a rerun on fresh permission flags (see below). | [no contacts](r1-s289-no-contacts.png), [call](r1-s289-call-nocontacts.png), [call from contact](r1-s289-call-contact.png), [on](r1-s289-on.png), [call after allow](r1-s289-call-on.png) |
| S290 | ✅ | After a refusal, `onboardingCallerSettings` opens the default apps. App chosen there, back: `onboardingCallerRefused` is gone (`withoutContacts` state). Contacts allowed, role set to none the same way, back: `onboardingCallerEnable`; a call shows no card. **Android did not kill the app** when the role was removed (same process id, same screen). | [default apps](r1-s290-default-apps.png), [back with role](r1-s290-back-on.png), [role removed](r1-s290-take-away.png), [back without role](r1-s290-back-off.png), [call](r1-s290-call-off.png) |
| Refused again, then no dialog | ✅ | Second tap: the dialog has "Don't ask again"; I tapped it and `Cancel`, and the third tap still opened the dialog. There I ticked the box and confirmed with "Set as default", "None" selected. The next tap opened no visible dialog (`denied always` in the log). The step looks like any refusal and its buttons are enabled. | [no dialog](r1-s288-no-dialog.png) |
| Step count stays the same across states | ✅ | 1, 2 and 3 of 3 seen; still 3 steps after refusals, settings round trips and role removal. | [profile](r1-s287-profile.png), [source](r1-s287-source.png) |
| Step count does not change while the screen loads | ⏭️ | The initial load was not sampled. | none |
| `onboarding.yaml` Maestro flow on `emulator-5580` | ✅ | Exit 0, every command `COMPLETED`. | none |
| `Verify` command | ⏭️ | Not in the scope of this run. | none |
| S283 to S286 (tests), docs, code criteria | ⏭️ | Not in the scope of this run. | none |
| Screen reader announces the result | ⏭️ | TalkBack not run. | none |
| Design | ⏭️ | No design linked. | none |

No `E/flutter` or fatal lines appeared in the log windows checked.

## Device state and how the cases were run

- **Before the cases:** no `CALL_SCREENING` holder, `READ_CONTACTS` not granted, no contacts on the AVD. Nothing needed clearing. A missed-call icon from earlier work was in the status bar.
- Taps were sent with `adb` and the screen read with `uiautomator` (Maestro was used for the flow only).
- From S288 on, the issue's reset commands were preceded or followed by `am force-stop`, so each case started from a cold app.
- After the "Don't ask again" check, `pm clear com.google.android.permissioncontroller` brought the role dialog back.
- **The reset commands in the issue do not give a fresh contacts permission.** After an allow and `pm revoke`, one "Don't allow" left `USER_SET|USER_FIXED`, which is how failure 1 was found. S289 and S290 were then run after `pm clear-permission-flags org.rsapps.rewizyta android.permission.READ_CONTACTS user-set user-fixed`; one refusal then left `USER_SET` only.
- The test contact was added and deleted with `adb shell content`.
- `bash tool/qa_stop.sh` was run once; `adb devices` was empty afterwards. The emulator did not inherit the build lock (it was held by other sessions' commands, shown by `lsof`).
