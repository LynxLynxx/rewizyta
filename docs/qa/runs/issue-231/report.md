# Issue 231: the call picture on the home page

Scope: S387, plus the commands the issue lists for the site. Run on 2026-12-31.

## S387: pass

The built site (`apps/website/build/jaspr`) was served on localhost and opened
in headless Chrome, with the viewport width set through the DevTools protocol.
The model was `docs/qa/runs/issue-127/r1-locked-card.png`.

| Viewport | `scrollWidth` | `innerWidth` | Screenshot |
|---|---|---|---|
| 400 px | 400 | 400 | `home-400.png` |
| 1280 px | 1280 | 1280 | `home-1280.png` |

- The card shows the same lines in the same order as the model, with nothing
  cut off. The equipment line fits on one line at both widths.
- The phone's own part shows the number and no name.
- The phone is 320×640 px (1:2) at both widths, whatever the card holds: status
  bar at the top, caller above the card, call buttons near the bottom.
- With every font size on the page doubled (a script in the page, since a
  browser's default text size does not change sizes set in pixels), the phone
  grows to 320×1106 px, nothing leaves its screen, and there is no sideways
  scrolling at either width.
- `apps/website/web/og-image.png` is 1200×630, shows the same card and uses the
  IBM Plex fonts.

## Commands, with Dart 3.13.2

The globally activated `melos` and `jaspr_cli` were compiled for another SDK, so
`melos` was started on its own SDK with Dart 3.13.2 first on `PATH`, and the
jaspr CLI (0.23.5) came from a temporary pub cache.

| Command | Result |
|---|---|
| `melos run sites:format` | exit 0 |
| `melos run sites:analyze` | exit 0 |
| `melos run sites:test` | exit 0, 52 tests |
| `melos run sites:build` | exit 0 |
