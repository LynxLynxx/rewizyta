# QA report: issue #115, SMS status on the due list (round 1)

**Verdict:** all four steps of S175 pass on the emulator against the local stack; no failures and no warnings.

Branch `LynxLynxx/issue-115-due-sms-status`, commit `4c2c95d`. Scope: S175 and the due list as seen along the way. Android emulator (API 33), debug build, seeded account, the issue's two setup statements applied beforehand.

## Failures

None.

## Warnings

None. `adb logcat -d -s flutter:W` printed nothing at the checks after each step.

## Results

| Criterion | Result | Notes | Screenshot |
|---|---|---|---|
| S175.1: waiting status, subtitle without reminder state | ✅ | The `tomasz` row shows `smsStatusWaiting` next to the due status, in neutral colours. The subtitle is `dueCount` alone (5). | [waiting](r1-due-waiting.png) |
| S175.2: settings saved, subtitle gains the state | ✅ | Filled `settingsBusinessName` and `settingsPhone`, then `settingsSave`. Without a restart the subtitle is `dueCount`, a dot separator and `dueRemindersOn`. | [reminders on](r1-due-reminders-on.png) |
| S175.3: delivered after restart | ✅ | After the SQL update, force-stop and reopen (data kept), the row shows `smsStatusDelivered` in the green `done` colours. | [delivered](r1-due-delivered.png) |
| S175.4: booking replaces the SMS status | ✅ | Opened with `bookingOpen` on that row, picked the 09:00 slot of the preselected day, confirmed. The row shows the booking tag and no SMS status. | [booked](r1-due-booked.png) |
| Due list look | ✅ | Both tags fit on one line beside the call button, with no clipping or overlap. The two groups, their counts and the order of the first four rows were the same at every step; the fifth row was seen only in the step 4 screenshot, after scrolling. | [booked, scrolled](r1-due-booked.png) |
| Design: due list | ⏭️ | No design linked. | |

Not checked: the `smsStatusSent` and `smsStatusFailed` tags, the `dueRemindersOff` subtitle, and the other acceptance criteria (outside this round's scope). The grey of the waiting tag was not compared against the `later` palette, as nothing else on screen uses it.
