# QA report, issue #149, round 1

Verdict: all three checked items pass: a tap on an empty place closes the keyboard on all three screens, one tap on a button still works with the keyboard up, and both Maestro flows pass unchanged.

Branch `issue/149-keyboard-tap-outside`, commit `3b43a82`. Android emulator `emulator-5580` (AVD `rewizyta_qa`), debug build without `.env`. Docker was off. `show_ime_with_hard_keyboard` was already `1`; no AVD setting was changed.

## Failures

None.

## Warnings

None. The `flutter:W` log was empty, and a full logcat search for `E/flutter`, unhandled or fatal exceptions found nothing before the Maestro runs. After the runs only `flutter:W` was read, and it was empty.

## Method

The text was typed with short temporary Maestro flows (since deleted), which ran outside the build lock; `qa_start.sh` and the two repo flows ran under it. Each tap under test was a single `adb shell input tap` (no retry), with `dumpsys input_method | grep mInputShown` read right before it and 2 to 3 seconds after it.

| Criterion | Result | Notes | Screenshot |
|---|---|---|---|
| [QA] `clientsAdd`: tap on an empty place beside the title | ✅ | `mInputShown=true` before, `false` after; typed text stays, focus border gone | not kept: the empty phone field shows the app's placeholder digits |
| [QA] `clientsSearchHint`: tap on an empty place below the results | ✅ | `true` before, `false` after; search text stays, focus border gone. The field appears only once a client exists, so the client saved in the button check was used | [before](r1-clientsSearch-before.png), [after](r1-clientsSearch-after.png) |
| [QA] `catalogAddTrade` sheet: tap on an empty place inside the sheet | ✅ | `true` before, `false` after; text stays, sheet stays open | [before](r1-catalogAddTrade-before.png), [after](r1-catalogAddTrade-after.png) |
| One tap on a button with the keyboard up (save button of the client form) | ✅ | `true` before; one tap saved the client and opened the client card | [before](r1-clientsAdd-save-before.png), [after](r1-clientsAdd-save-after.png) |
| Maestro `clients.yaml`, unchanged | ✅ | exit 0, first run | |
| Maestro `catalog.yaml`, unchanged | ✅ | exit 0, first run | |

The only phone number typed is the repo's fixture number.

Not checked (outside this round): the other acceptance criteria, design (none linked) and iOS.
