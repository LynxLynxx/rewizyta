# QA report: issue #274, round 1

**Verdict:** S467 passed: the client form and the client card with the switch off show their texts in full at font scale 1.0 and 2.0, and the extra checks on the switch passed; only minor warnings.

Branch `LynxLynxx/issue-274-client-reminders-off` at commit `f0653d9`. Android emulator, debug build without backend, one invented client entered by hand on an empty database. Level Medium.

## Failures

None.

## Warnings

- ⚠️ **The switch in the off state is faint.** Its track against the page background is 2.31:1 (pixels sampled from the screenshot), under the 3:1 usual for controls. The thumb position still shows the state. [r1-form-1.0.png](r1-form-1.0.png)
- ⚠️ **A tap on the drag handle of the SMS sheet does not close it.** The handle is announced with a close label; a tap on it, and two more on a retry, left the sheet open. System back closed it. Probably not from this change. [r1-sms-sheet.png](r1-sms-sheet.png)
- ⚠️ **Line break in `clientFormReminders` at 2.0.** The label takes three lines and a one-letter word ends the second one. No word is broken. [r1-form-2.0.png](r1-form-2.0.png)
- ⚠️ **Spacing, cosmetic.** The gaps above and below the switch row look a little larger than the gaps between the text fields. [r1-form-1.0.png](r1-form-1.0.png)
- ⚠️ **Header of the card at 2.0.** The text of the back button (`back`) is visibly smaller than `clientEdit` opposite it. Probably not from this change; the base branch was not checked. [r1-card-2.0.png](r1-card-2.0.png)
- ⚠️ **Form at 2.0.** `clientFormPostalCode` wraps to two lines while `clientFormTown` stays on one, so the two fields of that row start at different heights. Probably not from this change; not checked on the base branch. [r1-form-2.0.png](r1-form-2.0.png)
- ⚠️ **Card at 2.0.** The button icons stay small beside the doubled text. Probably not from this change; not checked on the base branch. [r1-card-2.0.png](r1-card-2.0.png)

## Results

| Criterion | Result | Notes | Screenshot |
| --- | --- | --- | --- |
| S467: form, switch off, scale 1.0 | ✅ | `clientFormReminders` and `clientFormRemindersHint` match the ARB file, nothing cut | [1.0](r1-form-1.0.png) |
| S467: form, switch off, scale 2.0 | ✅ | Label and hint wrap at whole words; switch not squeezed; scrolled so the whole row shows | [2.0](r1-form-2.0.png) |
| S467: card, switch off, scale 1.0 | ✅ | `clientRemindersOff` on one line under the phone number | [1.0](r1-card-1.0.png) |
| S467: card, switch off, scale 2.0 | ✅ | `clientRemindersOff` wraps to two lines, complete; the chip below the buttons is cut by the pinned bottom button (scrolling was not tried) | [2.0](r1-card-2.0.png) |
| New client: switch starts on | ✅ | | [new](r1-new-form-default.png) |
| Toggling keeps the typed fields | ✅ | Name and phone unchanged, keyboard stayed open | [before](r1-new-form-kb.png), [after](r1-new-form-toggled-off.png) |
| Rest of the form usable with the keyboard open | ✅ | At 1.0: scrolled, typed in the town field, reached the save button with the keyboard still shown | [town](r1-new-form-kb-town.png), [save](r1-new-form-kb-save.png) |
| Saved off: card shows the line, form reopens off | ✅ | | [card](r1-card-1.0.png), [form](r1-form-1.0.png) |
| SMS button opens the sheet with the switch off | ✅ | Sheet opened; nothing was sent or handed to the messaging app. Closed with system back (see warnings) | [sheet](r1-sms-sheet.png) |
| Turned on again: line gone | ✅ | Saved with the switch on, the card has no `clientRemindersOff` | [form](r1-form-on-again.png), [card](r1-card-on-again.png) |
| Design | ⏭️ | No design linked (`Design: none`) | |

Not checked: S464 for an imported client and the cancelling of pending reminders, S462, S463, S465, `Verify`, docs, the keyboard at scale 2.0, the SMS sheet at 2.0, the screen reader.

Phone: the fixture number was typed as its nine national digits, without the country prefix, and the app shows it in national grouping; the stored format was not seen.

Logs: no overflow message was found. The log buffer had filled with the UI driver's own lines and began just before the change to scale 2.0, so it covered the 2.0 screens but not the earlier 1.0 run; for that part the evidence is the screenshots only.

Left on the emulator: the app with one client, its switch on, font scale 1.0.
