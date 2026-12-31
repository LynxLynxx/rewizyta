# Issue #126: the caller card

The card is an overlay window as large as itself, which never takes focus.

## Why not an activity

Android puts its own full-screen layer under every activity (`ActivityRecordInputSink`), so that
touches do not pass to another app's activity below. On a locked phone the gesture that answers the
call therefore never reaches the call screen, whatever the size, place and window flags of the card.
An overlay window has no such layer.

## Runs

2026-12-30 and 31, headless emulators, debug build without `.env`, role given with
`cmd role add-role-holder`, calls made with `adb emu gsm call 601234567`. API 33, 35 and 36 were
run in full or in part after the fixes for a sideways swipe (no tap) and the landscape default
place. Most of API 37 ran before those two, after which drag, landscape and the pictures were run
again. The last fix, a remembered place kept upright and sideways apart, was run on API 33; the
answered and dark pictures of API 33 and 37 and the last two states of API 35 and 36 are from it.

### The four states

"Visible" means the whole card while the phone rings; "answered" means with the phone's own control
while the card is open. `Background activity launch blocked` was counted 0 in every case.

| State | API 33 | API 35 | API 36 | API 37 |
|---|---|---|---|---|
| Unlocked, another app in front | pass | pass | pass | pass |
| Locked, screen off | pass | pass | pass | pass |
| Rewizyta in front | pass | pass | pass | pass |
| Rewizyta not running | pass | pass | pass | pass |

### The rest, on API 33 and 37

| Case | Result |
|---|---|
| S123, S124 (`am kill`), S128 (close button, answer, end, caller hangs up) | pass |
| S127, outgoing call | pass: no card |
| S127, hidden number | **not run**: the emulator's modem takes digits only |
| S129, role removed | pass: no card |
| After the answer, `STRIP`: one line, tap opens and shrinks, call controls free | pass |
| After the answer, `FULL` (long press on the app's name, and back) | pass: the whole card stays |
| Answered call longer than 60 seconds | pass: the card stays until the call ends |
| Drag up and down, stays on the screen, place remembered, also at font scale 2.0 | pass |
| A small finger movement on the close button | pass: it closes |
| Tap beside the card; back key | pass: the app below gets the tap; no "not responding" |
| Turning the phone | pass: the card stays |
| A place dragged to upright or sideways (API 33) | pass: each is remembered on its own |
| Dark theme, font scale 2.0 | pass |
| Screen off while ringing (power key) | pass: the card closes |
| Screen off after the answer (power key) | pass: the card is there when the screen returns |
| Proximity sensor (`emu sensor set proximity 0`) | **not run**: the emulator's call never turns the screen off |
| Missed call, silent ringer, locked and unlocked | pass: gone within 3 seconds |
| Call waiting behind an outgoing call | pass: a strip at once, controls free, stays when the first call ends, gone with its own |
| A second call while the first still rings | **not run**: the emulator's modem delivers one ringing call |

### `ACTION_POST_CALL`

Telecom started `PostCallActivity` after calls with and without a card. A sleeping, locked phone
stayed asleep. With another app and its keyboard in front, the app and the keyboard stayed, and
nothing appeared in recents. So it stays in; the 60 seconds are a fallback.

## Seen on the way

- In the strip the sample's long name is cut off; at a large font more so.
- A card dragged to the top lies under the heads-up call banner while it shows.
- In landscape the card is a third of the screen high, so the last visit and the address scroll.
- A new call replaces the card of the previous one: only the code says so, as the emulator never
  delivered a second incoming call.
- Android draws no overlay over Settings, permission dialogs or the contact editor.

## Without an emulator

| Claim | How |
|---|---|
| The sample client is not in the release build | `unzip -p app-release.apk 'classes*.dex' \| grep -ac Lewandowska` prints 0; the debug APK prints 1 |
| Card place, the after-answer choice, reading answer, end and screen off | `./gradlew :app:testDebugUnitTest` (in `apps/mobile/android`); CI does not run it |
| No new call permission | `dumpsys package org.rsapps.rewizyta \| grep -E 'READ_PHONE_STATE\|READ_CALL_LOG\|USE_FULL_SCREEN_INTENT'` prints nothing |

A real phone still has to prove what is on top on a locked screen, Xiaomi's and Samsung's extra
switches for background screens, the proximity sensor at the ear, and a call over the mobile
network's internet-call mode. Android 11 was not run.

## Pictures

| | API 33 | API 37 |
|---|---|---|
| Another app in front | ![](overlay-api33-front.png) | ![](overlay-api37-front.png) |
| Locked | ![](overlay-api33-locked.png) | ![](overlay-api37-locked.png) |
| Answered, strip | ![](overlay-api33-answered.png) | ![](overlay-api37-answered.png) |
| Strip tapped open | ![](overlay-api33-answered-open.png) | ![](overlay-api37-answered-open.png) |
| Dark | ![](overlay-api33-dark.png) | ![](overlay-api37-dark.png) |
| Font scale 2.0 | ![](overlay-api33-large-font.png) | ![](overlay-api37-large-font.png) |

| | API 35 | API 36 |
|---|---|---|
| Another app in front | ![](overlay-api35-front.png) | ![](overlay-api36-front.png) |
| Locked | ![](overlay-api35-locked.png) | ![](overlay-api36-locked.png) |
| Rewizyta in front | ![](overlay-api35-self.png) | ![](overlay-api36-self.png) |
| Rewizyta not running | ![](overlay-api35-dead.png) | ![](overlay-api36-dead.png) |

| Call waiting, API 37 | Landscape, API 37 |
|---|---|
| ![](overlay-api37-waiting.png) | ![](overlay-api37-landscape.png) |
