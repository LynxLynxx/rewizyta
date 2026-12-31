# QA report, issue #112, round 1

**Verdict:** the three emulator scenarios S240, S241 and S242 pass, with no failures and one warning (S241 needed a repeat, for a cause on the test side).

Branch `LynxLynxx/issue-112-reminders-screen`, commit `a57cd68`. Android emulator, debug build against the local Supabase stack, seeded account.
UI texts are named by their ARB key.

## Failures

None.

## Warnings

- S241 needed three attempts. First: the network commands did not run (test script error), so the switch was turned on while online; not counted. Second: offline, the tap did nothing and the database stayed false; the offline banner had moved the switch row down, below the fixed tap point. Third: offline, tapped by label, worked at once; this is the run in the table. Screenshot: [r1-reminders-offline-on.png](r1-reminders-offline-on.png).

Logs: no lines from `flutter` at warning level or above, and no `E flutter`, unhandled or fatal lines. Info-level lines, where errors caught by the framework can appear, were not searched.

## Results

| Criterion | Result | Notes | Screenshot |
|---|---|---|---|
| More tab, first row | ✅ | `remindersTitle` is the first row under `moreTitle`; the screen opens under the tab bar | [r1-more.png](r1-more.png) |
| S240.1 missing details | ✅ | `remindersMissing` names `settingsBusinessName` and `settingsPhone`; switch on; offsets (30 and 7 days) with `settingsWhenHint` | [r1-reminders-missing.png](r1-reminders-missing.png) |
| S240.2 saved in Settings | ✅ | `remindersOpenSettings`, filled both, `settingsSave`: back on the screen, `remindersActiveUntil` (30.01.2027) and both values in the preview, without reopening | [r1-reminders-active.png](r1-reminders-active.png) |
| S240.3 off survives a force stop | ✅ | `remindersOff`; after `am force-stop` and a cold start the switch is still off (database also false) | [r1-reminders-off.png](r1-reminders-off.png), [r1-reminders-off-after-restart.png](r1-reminders-off-after-restart.png) |
| S241 offline switch and sync | ⚠️ passed | Offline banner shown; the switch turned on within the 3 s wait, one change queued; database still false after 10 s offline; true 3 s after the network came back | [r1-reminders-offline-on.png](r1-reminders-offline-on.png) |
| S242 period ended | ✅ | After the SQL update, force stop and cold start: `remindersPeriodEnded`; switch stays on | [r1-reminders-period-ended.png](r1-reminders-period-ended.png) |
| Design | ⏭️ | no design linked | |

## Notes

- Run rules: `qa_stop.sh` ran twice, not once. An early `--help` probe executed it (it ignores arguments) with no emulator on the port and no pid file, so it had nothing to stop. The first element dump ran outside the shared lock.
- S241: besides Wi-Fi and mobile data, the `adb reverse` of the API port was removed while offline and restored with the network. Without that, the emulator still reaches the local stack over adb.
- Not a criterion: with no phone saved, the preview's contact sentence ends with an empty value (visible in r1-reminders-missing.png).
- Not checked here (covered by tests or out of scope): loading, failed and no-profile states, the more-than-three-SMS warning on this screen, a failed write, the `Verify` command, docs.
