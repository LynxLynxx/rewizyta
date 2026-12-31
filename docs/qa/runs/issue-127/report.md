# Issue #127: the client's details on the incoming-call card, QA

## Round 1

**Verdict: S281, S282 and S130 passed.** No failures.

Branch `LynxLynxx/issue-127-caller-details`, commit `2ab2faa`. 2026-12-31, `emulator-5580`, **API 33**, font scale 1.0,
debug build from `bash tool/qa_start.sh` (no `.env`, no backend). Role given with
`cmd role add-role-holder android.app.role.CALL_SCREENING org.rsapps.rewizyta`, calls made with
the issue's call command (`adb -s emulator-5580 emu gsm call`).

Data: client `Jan Kowalski`, +48 601 234 567, a made-up street and town, two pieces of equipment: one labelled
`Kitchen chimney` with a last visit on 30.11.2025 (13 months before the emulator's date), one without a label and
without a visit, of a different service type.

### Failures

None.

### Warnings

1. ⚠️ **The first call, made with the issue's commands, gave no card.** The QA AVD still held a contact with this number
   from the #189 run (see S126 in that report), `READ_CONTACTS` is not granted to the app, and Telecom logged
   `contact exists`. The contact was deleted from the AVD and the call repeated. Every result below comes from after that.
2. ⚠️ **A PostHog error line in the app's process:** `E PostHog : com.posthog.posthog.PROJECT_TOKEN must be provided!`.
   This build has no PostHog key. No visible effect. The QA run of #189 saw the same line, also on a normal app start.
   The same log dump also held input-connection warnings (typing by the UI driver), two renderer errors and two
   `Parcel` warnings, judged to be noise.

### Results

| Criterion | Result | Notes | Screenshot |
|---|---|---|---|
| S281, another app in front (the Clock app) | ✅ | Card: name, the overdue tag (`dueOverdue`, 31 days), both pieces (the label first, then the service type name of the unlabelled one), `clientFormLastVisit` with 30.11.2025, the street and town. | [card](r1-front-card.png) |
| S281, another app: answered | ✅ | Answered with the call key. Strip with the name and the tag; a tap opens the full card, another tap shrinks it. | [strip](r1-front-strip.png), [opened](r1-front-opened.png), [shrunk](r1-front-shrunk.png) |
| S281, phone locked | ✅ | Swipe lock without a PIN, screen off (`mWakefulness=Asleep`, `isKeyguardShowing=true`). Same card texts, over the incoming-call screen. | [card](r1-locked-card.png) |
| S281, locked: answered | ✅ | Answered by swiping up, keyguard still showing. Strip with the name and the tag; a tap opens, another tap shrinks. | [strip](r1-locked-strip.png), [opened](r1-locked-opened.png), [shrunk](r1-locked-shrunk.png) |
| S281, same as the client card | ✅ | Name, overdue tag, equipment, last visit date, street and town match. The client card titles the labelled piece with its service type and shows the label below; the call card shows only the label, as the issue asks. | [client card](r1-client-card.png) |
| S282, no address and no equipment | ✅ | Street and town cleared, both pieces removed; the client card shows `clientNoAddress` and keeps the visit in its history. The call card shows the name, a divider and the last visit: no tag, no equipment line, no address line, no empty line. The strip after answering shows the name only. | [client card](r1-client-card-cleared.png), [card](r1-cleared-card.png), [strip](r1-cleared-strip.png) |
| S130, no name or number in the logs | ✅ | The issue's `grep` printed nothing all three times: the first two runs cover the two S281 calls, the third only the S282 call (see the notes). | none |
| Design | ⏭️ | No design linked (`Design: none`). | none |

After each call was ended, no overlay window of the app was left.

### Notes on the run

- S130 log coverage: `logcat -c` ran twice, before the call that gave no card and again before the first call with a
  card. The log of the no-card call never went through the issue's `grep`. The third dump began at 09:40:43 with a line
  of the UI driver (Maestro), so earlier lines were cleared or overwritten; which was not isolated. Where the first two
  dumps began was not checked. In the third dump, the lines of the app's process held no form of the number and no
  surname, and the one line in the whole dump that matched either was from `android.process.acore` (Android's contacts
  process), not from the app.
- The lock screen was switched on for the locked calls and switched off again afterwards, as it was before.
- `bash tool/qa_stop.sh` was run once.
- Not checked: the app process's warnings and errors during the two S281 calls (read only in the third dump), a lock
  with a PIN, and every other criterion of the issue (covered by tests, per the task).
