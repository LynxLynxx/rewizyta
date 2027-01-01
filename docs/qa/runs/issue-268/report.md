# QA report: issue #268, rounds 1 and 2

**Verdict (round 2):** the sliced address from round 1 is fixed: the `syncRejectedBanner` underline is now in the banner's text colour and the address is readable at font scale 1.0 and 2.0.

Branch `LynxLynxx/issue-268-text-lengths`. Round 2 at commit `c144609`, checking only the S455 notice; all other rows and warnings are from round 1 at `fed13d3` and were not re-run. Android emulator (API 33), debug build without backend.

Round 1 level Medium: S455 plus the limit, tap and restart checks only.

**The refusal was seeded.** No server refused anything. In round 1, in the running debug app, `SyncRepository.recordFailures` was called twice through the Dart VM service on the first pending outbox row (a `trades` row, not the client), with the message `23514: seeded by QA`. The database is encrypted, so it was not edited from outside.

Round 2 used the same two calls, with expression evaluation through `flutter attach`. The first attempt found the outbox of the fresh install empty and seeded nothing. One client was then added (taps through `adb input`, not Maestro) and the calls were repeated on the first pending row; its table was not checked.

## Failures

None open.

- Fixed in round 2 (found at `fed13d3`): the underline of the contact address in `syncRejectedBanner` was dark and sliced the descenders. At `c144609` it is in the text colour. It crosses the descenders as an ordinary underline does, and the letters stay whole and readable. Round 1 screenshots: [zoom](r1-notice-2.0-address-zoom.png), [2.0](r1-notice-2.0.png), [1.0](r1-notice-1.0.png).

## Warnings

- ⚠️ (`fed13d3`, seen again at `c144609`) **Bottom bar at font scale 2.0.** The tab labels are cut off at the bottom edge, above the system navigation bar. This change does not touch the bar; the base branch was not checked. [r1-notice-2.0.png](r1-notice-2.0.png), [r2-notice-2.0.png](r2-notice-2.0.png)
- ⚠️ (`fed13d3`) **Wording without a mail app.** The snackbar shows `clientLaunchFailed`, which speaks of the phone app, not a mail app, and gives no next step. The address stays on screen. [r1-notice-nomail.png](r1-notice-nomail.png)

## Results

| Criterion | Result | Commit | Notes | Screenshot |
| --- | --- | --- | --- | --- |
| S455: note near its limit, scale 1.0 | ✅ | `fed13d3` | Counter 1847/2000 under the field, nothing cut | [1.0](r1-note-1.0.png) |
| S455: note near its limit, scale 2.0 | ✅ | `fed13d3` | Counter and field readable after scrolling | [2.0](r1-note-2.0.png) |
| S455: refused-change notice, scale 1.0 | ❌ | `fed13d3` | Text complete and under the status bar; sliced address, see above | [1.0](r1-notice-1.0.png) |
| S455: refused-change notice, scale 2.0 | ❌ | `fed13d3` | Wraps to four lines, text complete; sliced address, see above | [2.0](r1-notice-2.0.png) |
| Typing cannot pass the limit | ✅ | `fed13d3` | Typed past it; field stopped at 2000/2000 | [limit](r1-note-limit.png) |
| Pasting cannot pass the limit | ✅ | `fed13d3` | At 1995, pasted a clipboard of about 160 characters from the keyboard's clipboard chip: only 5 came in, existing text kept. The text menu's paste item at 2000/2000 changed nothing | [paste](r1-note-paste.png) |
| Tapping the notice opens a mail app | ✅ | `fed13d3` | Gmail opened from a `mailto:` intent; app still running afterwards | [tap](r1-notice-tap.png) |
| Tapping without a mail app breaks nothing | ✅ | `fed13d3` | Gmail disabled for this check, then enabled: snackbar, no crash | [no mail](r1-notice-nomail.png) |
| Notice survives an app restart | ✅ | `fed13d3` | Force-stop and start: notice shown again | [1.0](r1-notice-1.0.png) |
| Design | ⏭️ | `fed13d3` | No design linked (`Design: none`) |  |
| S455: refused-change notice, scale 1.0 (round 2) | ✅ | `c144609` | `syncRejectedBanner` complete, underline in the text colour, address readable | [1.0](r2-notice-1.0.png) |
| S455: refused-change notice, scale 2.0 (round 2) | ✅ | `c144609` | Wraps to four lines, address on its own line, letters whole and readable | [2.0](r2-notice-2.0.png) |

Not checked (out of scope for this run): the other fields' limits, opening a longer stored text, offline precedence, the notice going away, a background run, the screen reader, `Verify`, docs.

Round 1: app logs were checked for errors only around the tap without a mail app (no error or warning seen there). Note entry, save, seeding, restart and the Gmail tap are effectively unchecked: the earlier log filters did not match this log's format.

Round 2: the tap on the notice, restart and everything outside the notice were not re-run. The log filter matched nothing, but the failed first seeding attempt, which should have raised an uncaught error, left no line either, so the log is not a reliable detector here. The evidence is the screenshots: no overflow stripes and the notice text complete. Font scale was restored to 1.0.
