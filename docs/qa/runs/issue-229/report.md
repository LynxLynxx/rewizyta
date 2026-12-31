# Issue #229: open the client from the incoming-call card, QA

## Round 1

**Verdict: S374 to S378 and the extra checks passed on `emulator-5580` (API 33), and S377 passed on API 37; no failures. The "no client id in a log" check is not proven.**

Branch `LynxLynxx/issue-229-open-client`, commit `f19d933`. 2026-12-31. Debug build from
`bash tool/qa_start.sh` (no `.env`, no backend); the same APK on the API 37 emulator. Client `Jan Kowalski`
with the fixture number; calls made with the issue's call command.

### Failures

None.

### Warnings

1. ⚠️ **API 37, the strip came late after the first answer.** The call was answered at 12:46:37.8; a screenshot a
   few seconds later had no card and no strip (that picture was not kept), and the next app window surface in the log is at 12:46:54.3, when
   the strip was on screen. On a second call the answer was at 12:48:42.9 and the window changed within about 4 s.
   One slow, freshly booted emulator; the cause was not isolated. Expected: the strip soon after the answer.
   [strip](r1-s377-strip.png)
2. ⚠️ **Font scale 2.0 and landscape, seen beside the check:** the heads-up call banner lies over the card's top edge
   in landscape (the name stays visible), and in portrait the one-line address ends in "...". Neither touches the
   new button. [landscape](r1-large-font-landscape.png), [portrait](r1-large-font.png)
3. ⚠️ **Log lines in the app's processes (API 33):** `E PostHog : com.posthog.posthog.PROJECT_TOKEN must be provided!`
   (2 times, no key in this build), `Parcel : Expecting binder but got null!` (7), renderer warnings (8) and many
   `RemoteInputConnectionImpl ... inactive InputConnection` from typing with the UI driver. No visible effect seen. No crash seen: each of the seven app process
   starts followed a stop or kill made by this run. The API 37 log was not read for warnings.

### Results

| Criterion | Result | Notes | Screenshot |
|---|---|---|---|
| S374, app killed, Clock in front | ✅ | Card with the `callerCardOpen` button; strip without it; a tap opens the strip; the button opens the client, no app window left, call still `ACTIVE`; back shows the start screen. Run after `am kill` with the old task still in recents. | [ringing](r1-s374-ringing.png), [strip](r1-s374-strip.png), [open](r1-s374-open.png), [client](r1-s374-client.png), [back](r1-s374-back.png) |
| S374, app closed with no task left | ✅ | After `am stack remove`: the button while ringing started a new task on the client. | [client](r1-restart-client.png) |
| S375, unsaved new-client form | ✅ | Name typed, call, button while ringing: client opens. One back: the form still has the typed name. | [form](r1-s375-form.png), [ringing](r1-s375-ringing.png), [client](r1-s375-client.png), [back](r1-s375-back.png) |
| S376, locked with a PIN | ✅ | Ringing on the lock screen: no button. Answered and unlocked: strip, tapped open, has the button. | [locked](r1-s376-locked.png), [strip](r1-s376-unlocked.png), [open](r1-s376-open.png) |
| Locking during the call draws the card again | ✅ | Screen off and on again with the open card up: the button is gone. | [relocked](r1-s376-relocked.png) |
| A tap on a locked phone does nothing | ⏭️ | No button is drawn on a locked phone, so the race between drawing and tapping was not reproduced. | none |
| S377, API 37 (`rewizyta_call_api37`) | ✅ | App with no task and no process, Clock in front: answer, open the strip, button: client opens, card gone, call `ACTIVE`, back shows the start screen. `START ... (has extras)` from the app's uid; 0 blocked background-launch lines. | [ringing](r1-s377-ringing.png), [strip](r1-s377-strip.png), [open](r1-s377-open.png), [client](r1-s377-client.png), [back](r1-s377-back.png) |
| S378, `--es clientId ../more` | ✅ | Stopped app and running app: the start screen; crash buffer empty. | [stopped](r1-s378.png), [running](r1-s378-running.png) |
| Reviewer: the embedding's extras | ✅ | `background_mode`, `cached_engine_id`, `cached_engine_group_id`, `dart_entrypoint`, `route /more`, `destroy_engine_with_activity false`: from a stopped app, to the running app, and again after back had left it. Same pid, the start screen, crash buffer empty. | [stopped](r1-extras-stopped.png), [running](r1-extras-running.png) |
| One tap, one open: turning the phone | ✅ | Client opened from the card, back, turned to landscape and upright: stays on the start screen. | [rotated](r1-restart-rotated.png) |
| One tap, one open: activity relaunched | ✅ | `font_weight_adjustment` change: `wm_relaunch_resume_activity` and a new `onCreate`, no client. This stood in for "Don't keep activities", which did not take effect through `settings put`. | [relaunch](r1-restart-relaunch.png) |
| One tap, one open: process killed, return from recents | ✅ | `am kill`, recents card: new pid, `wm_restart_activity`, task intent still has the extras, the start screen. | [after](r1-restart-killed-recents.png) |
| One tap, one open: finished by back, killed, recents entry | ✅ | New activity started from history (`flg=0x34100000`, with extras), the start screen. | [after](r1-restart-finished-recents.png) |
| Same client already on top | ✅ | Second call and tap with the client on top: one back went to the form, not to a second client page. | [back](r1-s375-back.png) |
| Strip has no button | ✅ | On API 33 and 37. | [strip](r1-s374-strip.png) |
| A tap on the button does not also shrink the card | ✅ | After the tap on the open card of an answered call no window of the app is left, neither card nor strip. | [client](r1-s374-client.png) |
| A drag that starts on the button moves the card | ✅ | Swipe 400 px down from the button: window top 508 to 901, the Clock stays in front. | [dragged](r1-drag-from-button.png) |
| Largest font and landscape | ✅ | `font_scale 2.0` (above the 1.3 of the API 33 slider), client with a long address and a last visit. Portrait: whole card on screen. Landscape: frame `[634,450][1894,1017]` on 2400x1080, name visible; the equipment line is cut off above the button. Scrolling was not tried. | [portrait](r1-large-font.png), [landscape](r1-large-font-landscape.png) |
| No client id in a log | ⏭️ | Not sure. No UUID was found, but the coverage is too thin. API 33: the seven pids had only 14, 29, 9, 5, 17, 34 and 462 lines, so their `main` output was most likely not all in the dump (where `main` began was not checked), and the first app process was not in the pid list. API 37: only lines naming the app, Flutter or `clientId` were searched. To recheck: one call and tap, then at once `logcat -d --pid` of the app, searched for a UUID. | none |
| No new permission in the manifest | ✅ | `git diff --stat 3b0f5c8..HEAD` does not list a manifest. | none |
| Unit tests, `Verify`, S369 to S373, docs | ⏭️ | Not part of this QA task. | none |
| Design | ⏭️ | No design linked (`Design: none`). | none |

### Notes on the run

- At the start the QA AVD had no contact and its lock screen was disabled. The role query is not supported on
  API 33 (`Unknown command`), so an earlier role holder was not looked at. `qa_start` installs the app anew.
- Added for the checks and removed again: the role, a PIN, font scale 2.0, rotation,
  `always_finish_activities`, `font_weight_adjustment`. The lock screen is disabled again, as before.
- `bash tool/qa_stop.sh` ran once. `rewizyta_call_api37` was killed and its AVD deleted. `adb devices` then
  listed neither emulator.

### Commands behind the results

`a` is `adb -s emulator-5580` (`-s emulator-5582` for S377).

| Check | Command |
|---|---|
| Calls | `a emu gsm call`, `accept`, `cancel` with the fixture number |
| App killed or closed | `a shell am kill org.rsapps.rewizyta`, `a shell am stack remove <task>`, then `a shell pidof` empty |
| Card and strip present or gone | screenshots; `a shell dumpsys window windows` (window count and frame) |
| Client in front, call goes on | `a shell dumpsys activity activities` (`topResumedActivity`), `a shell dumpsys telecom` (`state=ACTIVE`) |
| Background launch | `a logcat -d`, searched for the `START` line and for blocked background launches |
| Restarts | `a logcat -b events -d` (`wm_on_create_called`, `wm_restart_activity`, `wm_relaunch_resume_activity`, `wm_destroy_activity`) |
| S378 | `a shell am start -n org.rsapps.rewizyta/.MainActivity --es clientId ../more` |
| Embedding extras | `a shell am start -n org.rsapps.rewizyta/.MainActivity --es background_mode x --es cached_engine_id x --es cached_engine_group_id x --es dart_entrypoint x --es route /more --ez destroy_engine_with_activity false` |
| Crash buffer | `a logcat -b crash -d` (empty after S378 and the extras; cleared just before the extras) |
| Drag | `a shell input swipe 540 1133 540 1533 600` |
| Font and landscape | `a shell settings put system font_scale 2.0`, `user_rotation 1` |
| PIN | `a shell locksettings set-pin`, later `locksettings clear --old` |
