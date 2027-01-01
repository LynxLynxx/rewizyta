# Issue 130: the launch home page behind a build flag

Scope: S392 and S393, the check that the waitlist build is unchanged, and the
commands the issue lists for the site. Run on 2026-12-31 with Dart 3.13.2 and
jaspr CLI 0.23.5 (from a temporary pub cache).

## S392: pass

| Build | Check | Result |
|---|---|---|
| `LAUNCHED=` and `PLAY_APP_ID=`, both empty | exit 0, `index.html` has the form | pass |
| `LAUNCHED=true` | exit 0, `grep -rlE 'href="/?#' build/jaspr --include='*.html'` prints nothing | pass |
| `LAUNCHED=true`, `PLAY_APP_ID=com.example.app` | `index.html` links to Google Play with that id | pass |

## The waitlist build is unchanged: pass

The base commit `5f60766` (the #231 branch head, later squash-merged as
`4feca01`; built in this worktree before any edit) and the
branch were built with the same defines, and every HTML file was compared byte
for byte.

| Defines | HTML files | Differing |
|---|---|---|
| `LAUNCHED=`, `PLAY_APP_ID=` | 8 | 0 |
| `LAUNCHED=`, `PLAY_APP_ID=com.example.app` | 8 | 0 |

## S393: pass

`jaspr serve --dart-define=LAUNCHED=true` (the "soon" shots), then the same with
`PLAY_APP_ID=com.example.app` (the "play" shots), in headless Chrome driven
through the DevTools protocol. Each page was scrolled from top to bottom.

| State | Viewport | `scrollWidth` | `innerWidth` | Sticky bar | Console errors | Screenshot |
|---|---|---|---|---|---|---|
| soon | 400 px | 400 | 400 | none | none | `home-400-soon.png` |
| soon | 1280 px | 1280 | 1280 | none | none | `home-1280-soon.png` |
| play | 400 px | 400 | 400 | none | none | `home-400-play.png` |
| play | 1280 px | 1280 | 1280 | none | none | `home-1280-play.png` |

With the Play id, the second Tab press (after the logo) focuses the Google Play
button, with a visible outline, at both widths.

## Commands

`melos` ran on its own SDK with Dart 3.13.2 first on `PATH`.

| Command | Result |
|---|---|
| `melos run sites:format` | exit 0 |
| `melos run sites:analyze` | exit 0 |
| `melos run sites:test` | exit 0, 57 tests (S388 to S391 included) |
| `melos run sites:build` | exit 0 |

## Not checked

- The `LAUNCHED` and `PLAY_APP_ID` variables on GitHub; only the owner sets
  them. No workflow was run. The workflow's check of `LAUNCHED` was run by hand
  in bash (empty, `true` and `false` pass; `True` and `1` fail).

## After merging main (`d1436ad`)

Main brought a taller phone in the hero picture and a new second step. Run
again on the merged code:

- `sites:format`, `sites:analyze`, `sites:test` (57 tests): exit 0.
- `jaspr build` without defines and with `LAUNCHED=true`: exit 0; the launched
  build links to the sign-up nowhere.
- Waitlist build against `origin/main`, with and without `PLAY_APP_ID`: all 8
  HTML files identical.
- The launch page at 400 and 1280 px, served from the built files: no sideways
  scrolling, sticky bar or console error; the second Tab press reaches the
  Google Play button. The four screenshots above were renewed.
