# Issue #126: the caller card

The card is an overlay window as large as itself, which never takes focus.

## Why not an activity

Android puts its own full-screen layer under every activity (`ActivityRecordInputSink`), so that
touches do not pass to another app's activity below. On a locked phone the gesture that answers the
call therefore never reaches the call screen, whatever the size, place and window flags of the card.
An overlay window has no such layer.

## Runs on the final build

Not run yet. The emulator runs and their pictures are added here before the pull request.

## Checked without an emulator

| Claim | How |
|---|---|
| Debug and release builds compile | `flutter build apk --debug`, `flutter build apk --release` |
| The sample client is not in the release build | `unzip -p app-release.apk 'classes*.dex' \| grep -ac Lewandowska` prints 0; the debug APK prints 1 |
| Card place, the after-answer choice, reading answer and end from the audio mode | `./gradlew :app:testDebugUnitTest` (in `apps/mobile/android`) |

CI does not run the Android unit tests.
