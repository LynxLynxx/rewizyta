# QA issue 123, round 1: promo code step (S265, S266)

**Verdict:** S266 passes and every S265 step gives the right outcome and date, but `promoUnknownCode` is cut off with an ellipsis, so one visible defect remains.

Branch `LynxLynxx/issue-123-promo-step`, commit `7b17038`. Android emulator-5580 (1080x2400, 420 dpi, font scale 1.0), `--supabase` build against the local stack. 2026-12-31, Europe/Warsaw. No Figma design linked.

## Failures

❌ **`promoUnknownCode` is truncated** (S265.1)
- Did: sent `REWI-9999-9999`, both with the keyboard open and closed.
- Saw: one line under the field, ending in an ellipsis in the middle of the second sentence. The user cannot read the rest of the advice to check the typed code.
- Expected: the whole `promoUnknownCode` text, wrapped if needed.
- The accessibility tree holds the full text, so only sighted users lose it. `promoCodeUsed` and `promoAccountRedeemed` fit on one line. `promoRateLimited` was not shown.
- Screenshots: [r1-promo-unknown-code.png](r1-promo-unknown-code.png), [r1-promo-online.png](r1-promo-online.png)

## Warnings

⚠️ **Cursor handle covers part of the refusal text.** After a refused send with the keyboard open, the Android text handle reappears under the field and overlaps a few letters of the error. It was not there when the field had no focus. [r1-promo-code-used.png](r1-promo-code-used.png)

⚠️ **Refusal text appears twice in the field's accessibility hint** (`onboardingPromoCode`, newline, `promoUnknownCode`, comma, `promoUnknownCode`). A screen reader may read it twice. Seen in the element tree only, not tried with TalkBack.

⚠️ **Keyboard can drop and come back during a send.** In the `REWI-4444-4444` send the keyboard was gone while the spinner showed and was back with the refusal. [r1-promo-account-redeemed.png](r1-promo-account-redeemed.png) shows the end state.

## Results

| Criterion | Result | Notes | Screenshot |
|---|---|---|---|
| S265.1 `REWI-3333-3333` gives `promoCodeUsed` | ✅ | Deleting one character cleared the error. | [used](r1-promo-code-used.png) |
| S265.1 `REWI-9999-9999` gives `promoUnknownCode` | ❌ | Right refusal, text cut off (see Failures). | [unknown](r1-promo-unknown-code.png) |
| S265.2 `rewi 2222 2222` gives `onboardingPromoDone` | ✅ | Shows 31.03.2027, which is 2026-12-31 + 90 days. Buttons `onboardingNext` and `back`. Keyboard closed, date fully readable. | [done](r1-promo-done.png) |
| S265.2 database date matches | ✅ | `paid_until` = 2027-03-31 (it was 2027-01-30 before any send). | - |
| S265.3 reopen, `REWI-4444-4444` gives `promoAccountRedeemed` | ✅ | The reopened step had an empty field and a disabled button. | [redeemed](r1-promo-account-redeemed.png) |
| S266 offline: `errorOffline` under the disabled button | ✅ | Wi-Fi and data off before opening the step. Still disabled with a code typed. | [offline](r1-promo-offline.png) |
| S266 `onboardingSkip` opens `onboardingSourceTitle` | ✅ | Step 3 of 3. System back returned to the promo step with the code kept. | [source](r1-source.png) |
| S266 network back: the button works | ✅ | Error line gone, button enabled. Sending `REWI-9999-9999` got an answer from the server. | [online](r1-promo-online.png) |
| Design: promo step | ⏭️ | No design linked. | - |

## Send time

Upper bounds: they include the start of adb `input`, and the app writes no timing to the log.

- While sending, the button shows a spinner and `onboardingSkip` is greyed out: [r1-promo-sending.png](r1-promo-sending.png).
- First send: the field asked for the keyboard again about 1.4 s after the tap. The unknown-code and account-redeemed sends: about 0.5 s by the same sign. For `REWI-4444-4444` the refusal was also on screen in a screenshot started less than 2 s after the tap.
- Successful send: progress on screen right after the tap, the result at the next look about 3 s later.

## Reading the result date

Nothing was in the way. The keyboard closed by itself, the whole `onboardingPromoDone` text with 31.03.2027 was visible, and it was still there at an element-tree read several seconds later. `onboardingNext` sits near the bottom (y about 2077), well below where `onboardingPromoUse` was with the keyboard open (y about 1256).

## Logs and environment

- No `flutter`-tag line appeared in any logcat read, so this cannot tell "no warnings" from "the app does not log to logcat". The buffer was cleared before most sends, which dropped the lines in between. The app did not crash during the run.
- Wi-Fi and mobile data were switched on again. The app is left on the promo step. In the local database `REWI-2222-2222` is now redeemed and `REWI-4444-4444` is still unused.
- Not checked: everything outside S265 and S266, including `promoRateLimited`, TalkBack announcement of the result and S267.

## Round 2: after the wrapping fix (commit 76fd63c)

Checked by the worker that built the change, not by a new independent pass.

| Check | Result | Proof |
|---|---|---|
| `promoUnknownCode` wraps and reads in full (the round 1 failure) | ✅ | [unknown](r2-promo-unknown-code.png) |
| S267: plain build, `moreOnboarding` has two steps and no code | ✅ | [two steps](r2-s267-two-steps.png) |
| `maestro ... test apps/mobile/.maestro/onboarding.yaml`, unchanged, plain build | ✅ | run output, all commands completed |
