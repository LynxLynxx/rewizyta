# QA round 1, issue #113

S248 (all six steps) and S249 passed on emulator-5580 against the local stack. Branch `LynxLynxx/issue-113-reminder-lists`, commit `c34ef7d`, run on 2026-12-31. Only S248 and S249 were checked.

## Failures (❌)

None.

## Warnings (⚠️)

- Client card, after saving `+49 30 123456` in `clientFormPhone` (S248 step 4): the card shows the same digits regrouped 3-3-2 after the country code, so the grouping differs from what was typed. I did not check whether this predates the branch. [r1-s248-4-client-card.png](r1-s248-4-client-card.png)
- First reopen (S248 step 3): after `am force-stop`, a launcher-intent start (`monkey`) did not reach the reminders screen within 120 s, and my script's unguarded taps opened another app on the emulator. The second attempt, with an explicit activity start, worked, as did the two later reopens. Cause not determined.

App logs (`logcat`, tag `flutter`), read after S248 step 1 and after S249: no warnings or errors.

## Results

| Criterion | Result | Notes | Screenshot |
|---|---|---|---|
| S248.1 no business details | ✅ | `remindersNoneUpcoming` shows under `remindersUpcoming`; `remindersMissing` names both fields. | [r1-s248-1-no-details.png](r1-s248-1-no-details.png) |
| S248.2 details saved | ✅ | Two rows without a tag: `client:tomasz` on 07.01 (7 days ahead), `client:wspolnota` on 15.01 (15 days ahead). | [r1-s248-2-two-rows.png](r1-s248-2-two-rows.png) |
| S248.3 booking moved, reopen | ✅ | The `client:tomasz` row is gone, the other stays. | [r1-s248-3-booking-moved.png](r1-s248-3-booking-moved.png) |
| S248.4 foreign number | ✅ | The row tap opened the client card; after `clientFormSave` and back, the row shows `remindersForeignNumber`. | [r1-s248-4-foreign-number.png](r1-s248-4-foreign-number.png) |
| S248.5 period ends in 5 days, reopen | ✅ | The row shows `remindersAfterPeriod`, which wins over the foreign number; the status line shows the new date, 05.01.2027. | [r1-s248-5-after-period.png](r1-s248-5-after-period.png) |
| S248.6 switch off | ✅ | `remindersNoneUpcoming` shows. | [r1-s248-6-switch-off.png](r1-s248-6-switch-off.png) |
| S249 delivered yesterday, reopen | ✅ | `client:tomasz`, 30.12, `smsStatusDelivered` under `remindersRecent` (switch still off from S248.6). | [r1-s249-recent-delivered.png](r1-s249-recent-delivered.png) |
| Design | ⏭️ | No design linked. | |

The app was driven with `adb` taps and `uiautomator` element dumps; no Maestro flow was run. The emulator, the app and the local stack were left running, as instructed. The local database now holds the changes made by the S248 and S249 steps.
