# QA report: issue #268, rounds 1 to 3

**Verdict (round 3):** at `c1d3a2d` the refused-change notice, the snackbar without a mail app and the bottom tab bar look right in what was checked; the two warnings left open by round 2 are fixed.

Branch `LynxLynxx/issue-268-text-lengths`. Round 3 at commit `c1d3a2d`: the notice, the tap without a mail app and the tab bar only. Other rows are from round 1 (`fed13d3`) and were not re-run. Round 2 was at `c144609`. Android emulator (API 33), debug build without backend.

**The refusal was seeded.** No server refused anything. In every round `SyncRepository.recordFailures` was called twice through the Dart VM service on the first pending outbox row, with the message `23514: seeded by QA`. The database is encrypted, so it was not edited from outside. In round 3 the outbox already held a pending `trades` row, and that row was used; a client add with no phone number was tried first, the client list showed no client, and that was not investigated. In round 2 the outbox was empty on the first attempt. In round 3 the VM service address showed in logcat only after a force-stop and start.

## Failures

None open.

- Found in round 1 (`fed13d3`), fixed in round 2 (`c144609`): the underline of the contact address in `syncRejectedBanner` was dark and sliced the descenders. At `c1d3a2d`, with the new address, it is in the text colour and the letters are whole at both scales.

## Warnings

None open. Both earlier ones are fixed:

- Fixed at `c1d3a2d` (open in rounds 1 and 2): tab labels were cut off at the bottom edge at font scale 2.0. Now all four are whole, with space below. [2.0](r3-tabs-b-2.0.png)
- Fixed at `c1d3a2d` (open since round 1): without a mail app the snackbar showed `clientLaunchFailed`, which speaks of the phone app and gave no next step. It now shows `mailLaunchFailed` with the contact address. [no mail](r3-notice-nomail.png)

## Results

| Criterion | Result | Commit | Notes | Screenshot |
| --- | --- | --- | --- | --- |
| S455: note near its limit, scale 1.0 | ✅ | `fed13d3` | Counter 1847/2000 under the field, nothing cut | [1.0](r1-note-1.0.png) |
| S455: note near its limit, scale 2.0 | ✅ | `fed13d3` | Counter and field readable after scrolling | [2.0](r1-note-2.0.png) |
| Typing cannot pass the limit | ✅ | `fed13d3` | Typed past it; field stopped at 2000/2000 | [limit](r1-note-limit.png) |
| Pasting cannot pass the limit | ✅ | `fed13d3` | At 1995, pasted about 160 characters from the keyboard's clipboard chip: only 5 came in, existing text kept. The text menu's paste item at 2000/2000 changed nothing | [paste](r1-note-paste.png) |
| S455: refused-change notice, scale 1.0 (round 1) | ❌ | `fed13d3` | Text complete, below the status bar; address sliced by its underline |  |
| S455: refused-change notice, scale 2.0 (round 1) | ❌ | `fed13d3` | Four lines, text complete; address sliced by its underline |  |
| S455: refused-change notice, scale 1.0 (round 2) | ✅ | `c144609` | Complete, address readable |  |
| S455: refused-change notice, scale 2.0 (round 2) | ✅ | `c144609` | Four lines, address on its own line, letters whole |  |
| S455: refused-change notice, scale 1.0 (round 3) | ✅ | `c1d3a2d` | `syncRejectedBanner` complete in two lines, address readable | [1.0](r3-notice-1.0.png) |
| S455: refused-change notice, scale 2.0 (round 3) | ✅ | `c1d3a2d` | Five lines, address on its own line, nothing cut | [2.0](r3-notice-2.0.png) |
| Tapping the notice opens a mail app | ✅ | `fed13d3` | Gmail opened from a `mailto:` intent; app still running. Not re-run after the address changed |  |
| Tapping without a mail app breaks nothing | ✅ | `c1d3a2d` | Gmail disabled (no `mailto:` handler left), then enabled again: `mailLaunchFailed` snackbar, app still running | [no mail](r3-notice-nomail.png) |
| Notice survives an app restart | ✅ | `fed13d3` | Force-stop and start: notice shown again |  |
| Tab bar, scale 1.0, first and third tab active | ✅ | `c1d3a2d` | Accent bar on top of the active label; bar and label look centred (on an enlarged crop: about 39 px above the accent bar, 50 px below the label baseline), clear space below the label | [first](r3-tabs-a-1.0.png), [third](r3-tabs-b-1.0.png) |
| Tab bar, scale 2.0, first and third tab active | ✅ | `c1d3a2d` | Nothing cut on an enlarged crop (descenders whole, last label clear of the edge), accent bar above the active label, space below. Tab labels grow less than the page text (about 1.3 times) | [first](r3-tabs-a-2.0.png), [third](r3-tabs-b-2.0.png) |
| Design | ⏭️ | `c1d3a2d` | No design linked (`Design: none`) |  |

Screenshots of the notice from rounds 1 and 2 were removed from the branch; their findings are recorded above in words.

Not checked in round 3: note fields and limits, restart, the tap with a mail app present, other fields, offline precedence, the notice going away, a background run, the screen reader, `Verify`, docs.

Logs: after the tap without a mail app no `E flutter`, `W flutter`, unhandled or fatal line matched. The log was cleared just before that tap, so lines from the tab and font scale steps were not read. The filter format matched the seeding marker line earlier in the run. Round 1 logs were largely unchecked, so the evidence is the screenshots. `r3-tabs-a-1.0.png` is the same capture as `r3-notice-1.0.png`. Font scale was restored to 1.0.
