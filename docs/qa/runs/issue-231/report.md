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
- `apps/website/web/og-image.png` is 1200×630, shows the same card and uses the
  IBM Plex fonts.

## Commands, with Dart 3.13.2

The globally activated `melos` and `jaspr_cli` were compiled for another SDK and
refuse to run under 3.13.2, so the bodies of the `sites:*` scripts ran directly.
The jaspr CLI (0.23.5) was activated into a temporary pub cache, which leaves the
global one as it was.

| Script | Result |
|---|---|
| `sites:format` | exit 0 |
| `sites:analyze` | exit 0 |
| `sites:test` | exit 0, 52 tests |
| `sites:build` | exit 0 |
