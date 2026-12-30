# Issue #126: proof of the caller card

Result: **stopped**. The card is opened in all eight cases, but on an unlocked phone the system's
incoming-call banner covers it, and on a locked phone it stops the swipe that answers the call.

Setup: debug build without `.env`; `rewizyta_qa` (API 33, `google_apis`) and a new
`rewizyta_call_api35` (API 35, `google_apis_playstore`); role given with
`cmd role add-role-holder`; calls made with `emu gsm call 601234567`. The overlay app-op was never
set by hand: the role grants it (API 33: app-op `allow`, permission flag `GRANTED_BY_ROLE`; API 35:
app-op `allow`), and without the role no card opens on either. The lock screen had a PIN for the
locked cases. Android's one-time full screen hint was switched off, because it hid the first runs.

## The eight results

| API | State before the call | Card started | Visible while ringing | `Background activity launch blocked` |
|---|---|---|---|---|
| 33 | Unlocked, another app in front | yes | **no, covered by the call banner** | 0 |
| 33 | Locked, screen off | yes | yes, **but the call cannot be swiped to answer** | 0 |
| 33 | Rewizyta in front | yes | **no, covered by the call banner** | 0 |
| 33 | Rewizyta not running (`am kill`, no pid) | yes | **no, covered by the call banner** | 0 |
| 35 | Unlocked, another app in front | yes | **no, covered by the call banner** | 0 |
| 35 | Locked, screen off | yes | yes, **but the call cannot be swiped to answer** | 0 |
| 35 | Rewizyta in front | yes | **no, covered by the call banner** | 0 |
| 35 | Rewizyta not running (`am kill`, no pid) | yes | **no, covered by the call banner** | 0 |

In the unlocked states other than "Rewizyta in front", the system log allows the start because
`SYSTEM_ALERT_WINDOW` is granted, and so for the locked case. With Rewizyta in front the app already
has a visible window (API 35 logs that as the reason; no reason was logged on API 33), so those two
rows do not test the permission.

## Screenshots

The pictures with Rewizyta in front are cut below the banner. The API 33 pictures of the three
unlocked states come from a repeat run of the same script; its per-run state lines were not kept.

| State | API 33 | API 35 |
|---|---|---|
| Another app in front | ![33 front](api33-front.png) | ![35 front](api35-front.png) |
| Locked | ![33 locked](api33-locked.png) | ![35 locked](api35-locked.png) |
| Rewizyta in front | ![33 in front](api33-self.png) | ![35 in front](api35-self.png) |
| Not running | ![33 not running](api33-dead.png) | ![35 not running](api35-dead.png) |

## Answering on a locked phone

Same swipe on the answer button each time, injected with `adb shell input swipe`. This fails S123.
Why the open card stops it (window focus or touch routing) was not isolated.

| Case | API 33 | API 35 |
|---|---|---|
| No role, so no card | answered | answered |
| Card open | **still ringing** (2 of 2) | **still ringing** (2 of 2) |
| Card closed with its button, then swipe | answered | answered |

## The banner

On API 33 the banner stayed for at least 25 s of ringing in all three unlocked states, and covered
the card in 9 of 9 further runs. In two earlier runs on API 33 (the first call after a boot, and
one call right after a locked one) no banner appeared and the card was visible; the cause is not
known.

## Also seen

- On API 33 the card stays on top of other apps after the call has ended, until it is closed or
  covered. This follows the criteria as written, which do not close it with the call.
- The app's own process log did not contain the number.
- The API 35 emulator hung twice during the session (its main loop stalled) and was restarted
  without a window. No result above comes from the hung runs.

## Not checked

- Answering from the banner's button in the unlocked states.
- S127 (hidden number, outgoing call), back, rotation, a second call, the three-second timing.
- The card after the call ends on API 35.
- Tests and docs: not written, because of the stop.
- A real phone.
