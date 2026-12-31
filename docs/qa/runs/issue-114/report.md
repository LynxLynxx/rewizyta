# QA report: issue #114, round 1

S254 passes and the reminder cards look and behave correctly at normal and 2.0 font scale; one layout defect, outside this change, shows on the same screen at 2.0 (equipment card overflow).

- Branch: `LynxLynxx/issue-114-history-sms`, commit `c92209a`
- Device: QA emulator `emulator-5580` (API 33, 1080x2400), `qa_start.sh --supabase`, local stack with the seed data and the issue's `reminders` insert

## Failures

- ❌ **Equipment card overflows at font scale 2.0 (not changed by this branch).** Opened the card of `client:tomasz` with system `font_scale` 2.0. The rows with the last visit date and the next due date run past the right edge of the card, with Flutter's stripes "RIGHT OVERFLOWED BY 90 PIXELS" and "BY 45 PIXELS"; the dates cannot be read. Expected: the dates wrap or stay inside the card. `client_equipment_card.dart` is not in this branch's diff against its merge base with `origin/main` (`3221ef4`; a diff against an older local `main` does list it). The screen was not checked on `main`. Screenshot: [r1-large-text.png](r1-large-text.png)

## Warnings

- ⚠️ **The `clientSms` label does not line up between reminder cards at normal scale.** The label sits between the date and the status tag, so its position follows the tag's width: three different horizontal positions on four cards. Nothing is cut off or overlapping. A layout choice with no design to compare against. At 2.0 it lines up, because the tag wraps below. Screenshot: [r1-card-history.png](r1-card-history.png)
- ⚠️ **The log check proves nothing in this run.** logcat showed no `flutter` or app warning or error line, but it also had no line for the overflow seen on screen.

## Results

| Criterion | Result | Notes | Screenshot |
|---|---|---|---|
| S254: history order on the card of `client:tomasz` | ✅ | From the top: 31.12.2026 `smsStatusWaiting`; 30.12.2026 `smsStatusFailed` + `smsFailedUndelivered`; 29.12.2026 `smsStatusFailed` + `smsFailedForeign`; 28.12.2026 `smsStatusDelivered`; then visits 14.01.2026 and 14.01.2025. The raw `error` text is not shown. | [r1-card-history.png](r1-card-history.png), [r1-card-top.png](r1-card-top.png) |
| Look of reminder cards among visit cards, font scale 1.0 | ⚠️ | Same card shape, padding, gaps and date style as visit cards. Nothing clipped or overlapping. See the warning about `clientSms`. | [r1-card-history.png](r1-card-history.png) |
| Reminder cards at font scale 2.0 | ✅ | The status tag wraps to its own line under the date and `clientSms`; the reason stays below it. All four cards are whole and readable. | [r1-large-text-history.png](r1-large-text-history.png), [r1-large-text.png](r1-large-text.png) |
| Equipment card on the same screen at font scale 2.0 (outside this change) | ❌ | Last visit and next due dates overflow the card. | [r1-large-text.png](r1-large-text.png) |
| Each reminder card is one accessibility item | ✅ | In the Maestro hierarchy each card is one node holding date, `clientSms`, status and reason, not clickable. TalkBack itself was not run. | |
| A tap on a reminder card does nothing | ✅ | Tapped all four; the hierarchy was unchanged each time (system notification icon ignored). | |
| A tap on a visit opens the visit sheet | ✅ | Tapped the 14.01.2026 visit; the `visitEdit` sheet opened with that date and price. Closed with Back, nothing saved. | [r1-visit-sheet.png](r1-visit-sheet.png) |
| Design: client card history | ⏭️ | no design linked | |
| Other acceptance criteria (S250 to S253, `Verify`, docs) | ⏭️ | Not in this run's scope; left to the tests | |

## Not checked

Only font scales 1.0 and 2.0 were tried: where the equipment card starts to overflow, and how the reminder cards look when only the widest tag wraps, are unknown. TalkBack was not run.

The emulator's font scale was set back to 1.0 before `qa_stop.sh`.
