# QA round 1, issue #120: change the password from the account screen

**Verdict:** S367 and S368 pass on the Android emulator, with one accessibility warning about the wrong-password error.

- Branch: `LynxLynxx/issue-120-change-password`, commit `b58f9c4`
- Target: emulator `emulator-5580`, debug build against the local Supabase stack, freshly seeded
- Scope: S367 and S368 only. No design check.

## Failures

None.

## Warnings

⚠️ **The wrong-password error appears twice in the field's accessibility text.**
- Did: submitted a wrong current password.
- Saw: on screen `accountPasswordWrong` shows once under the field. The Maestro hierarchy gives the field's hint as the `accountCurrentPassword` label followed by the `accountPasswordWrong` text two times.
- Expected: the error is exposed once.
- Not checked with TalkBack, so it is unknown whether it is read out twice. No log line. It was not compared with other fields that show an error.
- Screenshot: [r1-sheet-wrong-password.png](r1-sheet-wrong-password.png)

## Results

| Criterion | Result | Notes | Screenshot |
|---|---|---|---|
| S367: the card shows the seed e-mail | ✅ | More tab, `moreAccount`. The card has `signInEmail`, the address in the mono font, `accountEmailHint` and `accountChangePassword`. | [card](r1-account-card.png) |
| S367: offline, the address stays | ✅ | Wi-Fi and mobile data off, no active network. | [card offline](r1-account-card-offline.png) |
| S367: offline, `resetPasswordSubmit` disabled with `errorOffline` under it | ✅ | Seen twice: with both fields filled when the network was cut under the open sheet (screenshot), so being offline is what disabled it; and again with the sheet opened fresh while offline. Both networks were turned back on afterwards. | [sheet offline](r1-sheet-offline.png) |
| Sheet when first opened | ✅ | Title, both fields, `signInNewPasswordHelper`, disabled `resetPasswordSubmit`, `cancel`. | [sheet empty](r1-sheet-empty.png) |
| S368.1: wrong current password gives `accountPasswordWrong` | ✅ | Under the current-password field. See the warning above. | [wrong password](r1-sheet-wrong-password.png) |
| S368.1: a new password of 7 characters keeps the button disabled | ✅ | Online. Adding the 8th character enabled it. | [7 characters](r1-sheet-short-password.png) |
| S368.2: the change succeeds | ✅ | `accountPasswordChanged` shown, the sheet closed, the Account screen stayed open and signed in. | [success](r1-success-toast.png) |
| S368.3: sign out, the old password fails | ✅ | `errorAuthInvalidCredentials`. | [old password](r1-old-password-error.png) |
| S368.3: the new password signs in and the clients are there | ✅ | The Clients tab lists 8 seeded clients. | [clients](r1-clients-after-sign-in.png) |

## Autofill and logs

- The emulator has the Google autofill service set. No save-password prompt or other system window was seen over the sheet or the sign-in screen, and the app kept focus after the successful change.
- No crash in logcat. Logcat held no `flutter` lines at all, so the app logs say nothing either way about warnings or errors.

## State left behind

S368 changed the seed password; `supabase db reset` was run after the round, then the stack, Docker and the QA emulator were stopped.
