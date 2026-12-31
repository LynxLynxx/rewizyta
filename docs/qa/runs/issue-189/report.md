# Issue #189: the caller lookup, QA

## Round 1a (S276 only)

**Verdict: S276 passed.** Signed in, one card carries several names; signed out, no card and the phone rings.

Branch `LynxLynxx/issue-189-caller-lookup`, commit `251720c`. 2026-12-31, `emulator-5580` (API 33),
debug build from `bash tool/qa_start.sh --supabase`, local stack with the seed, the account from `supabase/seed.sql`.
Role given with `adb -s emulator-5580 shell cmd role add-role-holder android.app.role.CALL_SCREENING org.rsapps.rewizyta`,
calls made with `adb -s emulator-5580 emu gsm call 601234567`.

### Failures

None.

### Warnings

1. **The joined names are cut off on the card.** At font scale 1.0 the name takes two lines and ends in an
   ellipsis. Readable: seed clients `anna`, `ewa`, `katarzyna` and the start of `malgorzata`. Hidden:
   `piotr`, `tomasz`, `wspolnota`. The whole text of the view, read with `maestro hierarchy`, holds all seven.
   S276 asks for several names, so it still passes. Screenshot [card](r1a-s276-card.png).
2. **A PostHog error line on each call**, signed in and signed out, from the app's process:
   `E PostHog : com.posthog.posthog.PROJECT_TOKEN must be provided!`. It appears when the call comes in,
   at the same moment as the engine's renderer line. This build has no PostHog key. No visible effect. It was not compared with an ordinary app start.
3. **Sign-in needed a second way of typing.** At font scale 2.0 the Maestro flow (tap the field by its label,
   `inputText`) left the password field empty, and an earlier `hideKeyboard` step put the app in the
   background. A tap by coordinates and `adb shell input text` worked. Whether the app or the driver is
   the cause was not isolated.

### Results

| Criterion | Result | Notes | Screenshot |
|---|---|---|---|
| S276, signed in | passed | After the first sync the Clients tab counts 8. The call shows one overlay window with seven names joined by commas, sorted by name; the client without a phone (`marek`) is not among them. See warning 1. | [clients](r1a-s276-clients.png), [card](r1a-s276-card.png) |
| S276, signed out | passed | Signed out in the app (`accountSignOut`), sign-in screen shown. Same call from the home screen: 62 polls of `dumpsys window windows \| grep -cE 'Window #[0-9]+ Window\{[0-9a-f]+ u0 org\.rsapps\.rewizyta\}'` over 25 s counted 0 (run offline, the pattern matches the window line taken from the open card), call state stayed ringing (`mCallState=1`). The lookup engine started (renderer line of the app's PID at the call time) and there was no `Caller card lookup failed` or `No engine` line. | [signed-out-call](r1a-s276-signed-out-call.png) |
| Logs carry no name or number (for these two calls) | passed | `logcat -d -v threadtime`, lines of the app's PID only (19 and 8 lines): no seeded first name or surname and no form of 601 234 567. The log was cleared before each call, so sign-in and first-sync lines were not examined. | none |

### Notes on the run

- The QA AVD started with system font scale 2.0, left over from earlier use. The sign-in and the Clients
  screenshot were made at 2.0; both calls ran at 1.0. It was set back to 2.0 before `bash tool/qa_stop.sh`.
  The card with several names was not looked at with a font scale of 2.0.
- Not checked in this round: every other scenario of the issue.

## Round 1b (S131, S273, S125, S274, S275, S126, S130)

**Verdict: S274 failed in its first half (the card can flash after a cancelled call); S131, S273, S125, S126 and S130 passed; S275 was only partly checked.**

Branch `LynxLynxx/issue-189-caller-lookup`, commit `251720c`. 2026-12-31, `emulator-5580` (API 33), font scale 1.0,
debug build from `bash tool/qa_start.sh` (no `.env`, no backend), release build for S273 and everything after it
(`flutter build apk --release`, no `key.properties`, so the debug key; `adb -s emulator-5580 install -r`).
One client, `Jan Kowalski`, 601234567, nothing else typed in (the form's default equipment row was saved with it).
"Card" below means an overlay window of the app in `adb -s emulator-5580 shell dumpsys window windows`
(`Window #N Window{... u0 org.rsapps.rewizyta}`), polled every 0.1 to 0.35 s; seconds are counted from just before `emu gsm call`.
"Killed" means home screen, then `am kill`, with `pidof` empty.

### Failures (round 1b)

1. ❌ **S274: a call cancelled just before the card would open can still show the card.** Killed app, call,
   `emu gsm cancel` about 1.22 to 1.25 s later (the card was due at about 1.3 to 1.6 s). Seen in 3 of 16 runs
   without screen recording that were cancelled before any card. Expected: no card within 15 s. Times of day are
   from `logcat`: Telecom's `SET_DISCONNECTED` for the call, and the app's overlay window being added
   (`CoreBackPreview: Window{... u0 org.rsapps.rewizyta}: Setting back callback`).

   | Call | `SET_DISCONNECTED` | Window added | Difference | Card first and last polled, s after the call |
   |---|---|---|---|---|
   | TC@20 | 04:12:22.660 | 04:12:22.792 | **132 ms after** (removed 04:12:23.541) | 1.47 and 2.16 |
   | TC@21 | 04:12:45.143 | 04:12:45.286 | **143 ms after** (no removal line) | 1.55 and 1.70 |
   | TC@16 | 04:10:32.306 | 04:10:32.303 | 3 ms before (removed 04:10:32.946) | 1.36 and 1.88 |

   In the first two the card opened after the phone had already dropped the call. The third is borderline: the
   cancel had only just arrived. No card in the other 13 of the 16 (cancel at 0.3 to 1.3 s), nor in 12 more runs
   made while recording the screen. No screenshot: the flash was not caught in a picture.
   The second half of S274 passed.

### Warnings (round 1b)

1. ⚠️ **The card is not visible over the system Settings app.** The overlay window exists (poll counts 1), but
   Settings shows nothing of it; over the Dialer, the lock screen and the launcher it shows. This looks like Android
   hiding app overlays over Settings; the cause was not isolated. [settings](r1b-s131-settings.png).
2. ⚠️ **`E PostHog : com.posthog.posthog.PROJECT_TOKEN must be provided!` also prints on a normal app start**
   (debug build, the process started by `qa_start.sh`, before any call), so it is not specific to the lookup engine.
   It prints for the lookup engine in the release build too.
3. ⚠️ **S275's second call never reached the phone.** With the first call answered, `emu gsm call 100000001`
   returned `OK`, but no second call appeared in Telecom and `mRingingCallState` stayed 0.
4. ⚠️ After a fast series of calls and cancels on the debug build, the system Dialer's incoming-call screen stayed on
   although the call state was idle. No app window was left (30 polls counted 0). Seen once, in the Dialer, not in the app.

### Results (round 1b)

Commands, with `a="adb -s emulator-5580"` and `p=org.rsapps.rewizyta`:

- call and cancel: `$a emu gsm call <number>`, `$a emu gsm cancel <number>`
- kill: `$a shell input keyevent KEYCODE_HOME`, `$a shell am kill $p`, `$a shell pidof $p`
- answer: `$a shell input keyevent KEYCODE_CALL`
- Dialer in front: `$a shell am start -a android.intent.action.DIAL`; lock: `$a shell input keyevent KEYCODE_POWER`
- contact: `$a shell content insert --uri content://com.android.contacts/raw_contacts --bind account_type:n: --bind account_name:n:`,
  then two `content insert --uri content://com.android.contacts/data` rows (name and phone) for that `raw_contact_id`
- permission: `$a shell pm grant $p android.permission.READ_CONTACTS`, `$a shell pm revoke $p android.permission.READ_CONTACTS`
- logs: `$a logcat -d -v threadtime`

| Criterion | Result | Notes | Screenshot | Commit |
|---|---|---|---|---|
| S131, another app in front | ✅ passed over the Dialer; not visible over Settings | The other app was the Dialer, the phone's own call app; no unrelated app was shown in front apart from Settings (warning 1). Card after about 1.0 s, only the app name, the close button and `Jan Kowalski`. | [dialer](r1b-s131-other-app.png) | 251720c |
| S131, phone locked | ✅ passed | Screen off (`mWakefulness=Asleep`), then call: card after about 1.3 s on the incoming-call screen. | [locked](r1b-s131-locked.png) | 251720c |
| S131, killed, from the home screen | ✅ passed | Three times: **1.6, 1.45 and 1.38 s** (debug build). | [killed](r1b-s131-killed-3.png) | 251720c |
| S273, release build | ✅ passed | Three times with no app process: 0.85, 0.67 and 0.49 s. Card shows `Jan Kowalski`. No `Caller card lookup failed`, no `No engine`. | [release](r1b-s273-release-3.png) | 251720c |
| S125, unknown number | ✅ passed | 100000001 with the app running and with it killed: 0 overlay windows over 15 s each (470 and 322 polls, the second with one gap of 1.2 s), call state ringing. No `Caller card lookup failed`. | [unknown](r1b-s125.png) | 251720c |
| S274, cancelled before the card | ❌ failed | See failure 1. | none | 251720c |
| S274, answered at once | ✅ passed | Three times, `input keyevent KEYCODE_CALL` done 0.6 to 0.8 s after the call, call state 2, no card yet: the strip opened 2.4 to 3.2 s after the call. | [strip](r1b-s274-answered-0.png) | 251720c |
| S275, strip stays through a second call | ⏭️ not checked | The emulator did not deliver the second call, see warning 3. Checked only: the answered client call leaves the strip, and ending it removes it (gone 0.2 s after the cancel). | [strip](r1b-s275-strip.png) | 251720c |
| S126, contact with `READ_CONTACTS` | ✅ passed | Release build. Contact `Jan Kowalski` added with `content insert`, permission granted with `pm grant`: card after about 0.6 s. | [with](r1b-s126-with.png) | 251720c |
| S126, contact without `READ_CONTACTS` | ✅ passed | Before the grant and after `pm revoke`: 0 overlay windows over 15 s (461 and 462 polls), phone rings, the app's process was not started. | [without](r1b-s126-without.png) | 251720c |
| S130, no name or number in the logs | ✅ passed for the logs examined | The issue's `grep` and a case-insensitive search of the app's PIDs (also the restarted ones) for the surname and the number: 0 lines in three dumps. Two gaps: 04:20:47 to 04:23:28 (the log had been cleared, apparently by a Maestro run; it held the S275 retry, the first fast call series on the debug build and the first save attempts) and 04:23:51 to 04:25:16 (cleared before S273; release build and reinstall, no calls). The lost debug-build calls were not repeated on that build; a similar series ran on the release build. | none | 251720c |
| Extra: nothing left over after fast call and cancel series | ✅ passed | 8 to 10 quick pairs, on the debug and on the release build: 0 overlay windows afterwards, same app process. See warning 4. | none | 251720c |
| Extra: the running app saves a client after calls | ✅ passed | Debug build: the client's name was edited and saved after the calls, confirmation `clientSaved` shown. | [saved](r1b-save-after-calls.png) | 251720c |
| Design | ⏭️ not checked | No design linked (`Design: none`). | none | 251720c |

Not checked in this round: S276 (round 1a), the command criteria and the docs criteria. `bash tool/qa_stop.sh` was run once.

## Round 2 (S274 after the fix, commit d1df58e)

2026-12-31, `emulator-5580` (API 33), debug build. The client of round 1b; `READ_CONTACTS` granted, because the
contact saved for S126 is still on the emulator. Temporary log lines (audio mode, window added and removed) were used
for the timed runs and were not committed.

**Cause of the round 1b failure.** The answer arrives while the audio mode is still "ringtone", and building the card
can take about 0.2 s. A hang-up in that gap, or one that Android has not yet reported through the audio mode, lets
the window open. It is removed when `ACTION_POST_CALL` arrives.

**Fix.** The audio mode is read once more right before the window is added.

| Measurement | Result |
|---|---|
| Before the second fix, 23 runs that added a window, cancel about 1.22 s after the call | 2 windows added after the hang-up: one with the mode already normal (the new check covers it), visible 0.10 s; one with the mode still ringing, visible 0.37 s |
| After the fix, 40 runs, cancel 1.12 and 1.22 s after the call | 2 windows added after the hang-up (1 ms and 0.27 s after it, the mode still ringing before the add), visible 0.54 s and 0.16 s |
| S274, answer about 0.8 s after the call, 3 runs, clean build | the strip opened 3 of 3 times ([strip](r2-s274-answered.png)) |

The second check did not have to hold a card in the 40 runs, so these runs do not show it working.

**S274, first half: failed in a narrow window.** A caller who hangs up in the fraction of a second before the card
opens can still see it for up to about 0.55 s. Android reports the end later than the card opens; no delay was added
to every call for it. No card stayed on the screen in any run.

**S275: still not checked.** With the first call answered and the strip open, `emu gsm call 100000001` returned `OK`,
but no second call reached Telecom (`mRingingCallState=0`); the strip stayed and went when the calls ended.
