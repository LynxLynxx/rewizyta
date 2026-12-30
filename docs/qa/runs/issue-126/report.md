# Issue #126: proof of the caller card, second attempt

Result: **stopped**. The card is now fully visible in all sixteen cases and the banner's answer
button works, but on a locked phone the call cannot be answered while the card is open. The card
also swallows every touch outside it, and a back press makes the app stop responding. With a
silent ringer an unanswered call leaves the card open (checked on API 37).

## The card tried

One activity, no overlay, no notification. Its window is as wide as the screen and as high as the
card, in the middle of the screen, `FLAG_NOT_FOCUSABLE` and `FLAG_NOT_TOUCH_MODAL`. It closes when
the audio mode returns to normal (Android 12 and later).

Only this position, size and flag set was run. No other position or size could help, because the
layer that blocks the touches covers the whole screen whatever the card's frame is (below). Taking
focus instead would contradict the ticket, and the first attempt's focusable card blocked too.

## The sixteen results

Debug build without `.env`, role given with `cmd role add-role-holder`, calls made with
`emu gsm call 601234567`. API 33 and 36 are `google_apis` images, 35 and 37 `google_apis_playstore`.

| API | State before the call | Whole card visible | Answered with the phone's own control, card open |
|---|---|---|---|
| 33 | Unlocked, another app in front | yes | answered, but see [1] |
| 33 | Locked, screen off | yes | **no, swipe up leaves it ringing** |
| 33 | Rewizyta in front | yes | yes, banner button |
| 33 | Rewizyta not running | yes | yes, banner button |
| 35 | Unlocked, another app in front | yes | yes, banner button |
| 35 | Locked, screen off | yes | **no, swipe up leaves it ringing** |
| 35 | Rewizyta in front | yes | yes, banner button |
| 35 | Rewizyta not running | yes | yes, banner button |
| 36 | Unlocked, another app in front | yes | yes, banner button |
| 36 | Locked, screen off | yes | **no, swipe up leaves it ringing** |
| 36 | Rewizyta in front | yes | yes, banner button |
| 36 | Rewizyta not running | yes | yes, banner button |
| 37 | Unlocked, another app in front | yes | **not recorded** [2] |
| 37 | Locked, screen off | yes | **no, sliding to the answer side leaves it ringing** |
| 37 | Rewizyta in front | yes | yes, banner button |
| 37 | Rewizyta not running | yes | yes, banner button |

`adb logcat -d | grep -c 'Background activity launch blocked'` printed 0 in every case.

[1] On API 33 the call was answered by the tap on the banner button's place, but the picture taken
just before shows no banner (also seen in the first attempt). The picture here is from a later run.
[2] On API 37 the state check after the tap printed nothing in this run. The banner button did
answer in the other two unlocked states.

On API 35 and 37 the app had no process in the "another app in front" run, so those two rows differ
from "not running" only by the app on screen.

On every version, with the card closed by its button the same gesture answers the call (on 37
checked with the slider). The gestures were injected with `adb shell input`.

## Why it fails

Android adds its own full-screen layer under every activity (`ActivityRecordInputSink`), so that
touches do not pass to another app's activity below. The window flags limit the card's window, not
that layer. Seen on all versions: with the card open, a tap on a settings row under it does nothing.

Proof, on API 36 only (a developer image; API 37's image refused the override, 33 and 35 were not
tried, and there the evidence is the dead tap): after
`am compat disable ENABLE_TOUCH_OPAQUE_ACTIVITIES org.rsapps.rewizyta` the locked swipe answers the
call with the card open; with the default it does not. This is a diagnosis on a debug build, not a
fix: a released app cannot turn it off.

## The back key

A window that never takes focus leaves the phone with no focused window. On all four versions a back
press with the card open ended in `ANR ... CallerCardActivity ... does not have a focused window`.

## When the call ends

| Case | Card |
|---|---|
| Answered from the banner (the call screen covers the card) | gone |
| Caller hangs up while ringing, locked (the only unanswered hang-up checked) | gone |
| Caller hangs up with the ringer silent (checked on API 37) | **stays**, the audio mode never left normal |
| Android 11 | stays until its close button (no mode listener; not run) |

## Screenshots

The app's own screen is masked in the "Rewizyta in front" pictures.

| State | API 33 | API 35 | API 36 | API 37 |
|---|---|---|---|---|
| Another app in front | ![](api33-front.png) | ![](api35-front.png) | ![](api36-front.png) | ![](api37-front.png) |
| Locked | ![](api33-locked.png) | ![](api35-locked.png) | ![](api36-locked.png) | ![](api37-locked.png) |
| Rewizyta in front | ![](api33-self.png) | ![](api35-self.png) | ![](api36-self.png) | ![](api37-self.png) |
| Not running | ![](api33-dead.png) | ![](api35-dead.png) | ![](api36-dead.png) | ![](api37-dead.png) |

## Not checked

- S127 (hidden number, outgoing call), S129 (no role) with this build, rotation, a second call.
- A real phone, and Android 11.
- A silent ringer on versions other than 37; an unanswered hang-up on the unlocked phone.
- The three-second timing, declining, a call that ends during the wait.
- `Verify` on this commit: only the debug build ran (format, analyze and layering ran on the first
  attempt; no Dart changed).
- Tests and docs: not written, because of the stop.
