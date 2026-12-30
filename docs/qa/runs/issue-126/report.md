# Issue #126: the caller card

The card is an overlay window as large as itself, which never takes focus.

## Why not an activity

Android puts its own full-screen layer under every activity (`ActivityRecordInputSink`), so that
touches do not pass to another app's activity below. On a locked phone the gesture that answers the
call therefore never reaches the call screen, whatever the size, place and window flags of the card.
An overlay window has no such layer.

## Runs on the final build

Not run yet. The emulator runs and their pictures are added here before the pull request:

- The four states on API 37 and 33; unlocked and locked on 35 and 36.
- S123, S124, S127, S128, S129.
- Dragging, also with a large font or in landscape; both behaviours after answering; a second call;
  turning the phone.
- The screen going off while ringing (the card closes) and during an answered call (it stays): the
  power key, and `adb emu sensor set proximity 0` if the emulator supports it.
- An answered call held past 60 seconds.
- `ACTION_POST_CALL`: a silent ringer on a locked phone, and a call with no card ending with another
  app and its keyboard in front.

## Checked without an emulator

| Claim | How |
|---|---|
| Debug and release builds compile | `flutter build apk --debug`, `flutter build apk --release` |
| The sample client is not in the release build | `unzip -p app-release.apk 'classes*.dex' \| grep -ac Lewandowska` prints 0; the debug APK prints 1 |
| Card place, the after-answer choice, reading answer and end from the audio mode | `./gradlew :app:testDebugUnitTest` (in `apps/mobile/android`) |

CI does not run the Android unit tests.
