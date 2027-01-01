# Issue 131: the help and account deletion pages for launch

Run on 2026-12-31 with Dart 3.13.2 and jaspr CLI 0.23.5 (from a temporary pub
cache). Sentences are named by the English names from the assignment and by ARB
keys.

## S399: pass

`jaspr serve --dart-define=LAUNCHED=true`, headless Chrome driven through the
DevTools protocol.

| Page | Width | `scrollWidth` | Console errors | Screenshot |
|---|---|---|---|---|
| `/pomoc/` | 400 px | 400 | none | `help-400.png` |
| `/pomoc/` | 1280 px | 1280 | none | `help-1280.png` |
| `/usun-konto/` | 400 px | 400 | none | `deletion-400.png` |
| `/usun-konto/` | 1280 px | 1280 | none | `deletion-1280.png` |

1. Nothing speaks of a launch to come. The only plan mentioned is the later
   iPhone version ("phones answer").
2. The link in "price answer" opens `/#cennik` at the pricing section, at both
   widths.
3. The footer link opens `/usun-konto/` from `/pomoc/` and from `/prywatnosc/`,
   at both widths.

## S400: the deletion page against `docs/TRD.md`, "Account export and deletion"

"Step" is a numbered step of that section. "Holds with a limit" refers to the
notes below the table.

| Promise on the page | TRD | Result |
|---|---|---|
| "deletion path": `moreTitle`, `moreAccount`, `accountDelete`; needs the internet | step 1 | holds |
| "deletion steps": export offered, then password and the confirmation word | steps 1, 2 | holds |
| Deleted at once, cannot be undone | steps 3, 4; no grace period | holds |
| By e-mail: confirmation from the account address, no password or documents, within a month, written reply | "By e-mail" | holds |
| All account data is deleted | step 3 | holds with a limit (A) |
| No scheduled SMS goes out | step 3 | holds with a limit (B) |
| "deleted statistics" | step 6 | holds with a limit (C) |
| "deleted on this phone" | step 8 | holds |
| Backups within 30 days | step 9 | holds |
| Record of the deletion: date and hash, no personal data | step 3 | holds with a limit (D) |
| "kept on other phones" | step 8 | holds with a limit (E) |
| "kept error reports" | step 6; "Third-party adapters" | holds with a limit (F) |
| "kept SMS log" | step 6 | holds; the period is not confirmed |
| Deleting only a part: gone from the server after 30 days | "Offline-first sync", "Purge" | holds with a limit (G) |

Limits:

- A. A per-account rate-limit counter for code attempts stays about a day. A
  waiting-list row is not account data: it stays, with its link to the account
  emptied, until the list's own retention ends.
- B. A message the sender has already claimed can still leave seconds after the
  deletion.
- C. The request to PostHog is one try; a failure is logged and repeated by
  hand. After a deletion by e-mail the whole step is manual
  (`supabase/README.md`, "Deleting an account on request", step 4).
- D. The record also holds the request date and a reason code.
- E. If the other phone has unsent changes, the next account is asked before the
  old data is wiped. The phone signs out only once it reaches the server.
- F. A report can carry the table and row id of a row the sync skipped, which
  can be a client's id. It holds no name, number, address or account id.
- G. Counted from when the deletion reaches the server. SMS history can stay up
  to 12 months.

## Help page, "code answer"

The code is said to work once, for 12 months from the launch, and only 30 more
days after its owner leaves the list. `waitlist_purge()` deletes a list row, and
its code, at whichever of the two comes first. The sentence about leaving the
list was approved and added after the review.

## Commands

`melos` ran with Dart 3.13.2 first on `PATH`, on the code with the added sentence, and again after
the merge of `main`.

| Command | Result |
|---|---|
| `melos run sites:format` | exit 0 |
| `melos run sites:analyze` | exit 0 |
| `melos run sites:test` | exit 0, 65 tests (S394 to S398 included) |
| `jaspr build`, what `sites:build` runs | exit 0 |
| `jaspr build --dart-define=LAUNCHED=true` | exit 0 |

The launched build now has one link to a home page section, in
`pomoc/index.html` ("price answer"), so issue 130's S392 grep lists that file.
No page links to the sign-up.

## Not checked

- The period SMSAPI keeps its records.
- The deletion of a PostHog person against a real project.
