# Issue #202: QA on the emulator

S348, S349, S382 and S350 passed on `emulator-5580`, branch `LynxLynxx/issue-202-analytics-step`.

Two runs:

- S350 and the Maestro flow: plain build (`bash tool/qa_start.sh`), app code at `ef227ad`.
- S348, S349, S382: `bash tool/qa_start.sh --supabase --analytics` (local stack, seed account), commit `7d9a5ad`.

## Failures

None.

## Warnings

None. `adb -s emulator-5580 logcat -d -s flutter:W`, read during the S348, S349 and S382 run, printed nothing.

## Results

| Criterion | Result | Notes | Screenshot | Commit |
|---|---|---|---|---|
| S348.1: `onboardingSkip` on the question | passed | Source step opens; `accountAnalytics` is off | [profile, 5 steps](r1-profile-with.png), [question](r1-question.png), [source, 5 steps](r1-source-with.png), [switch off](r1-account-off.png) | `7d9a5ad` |
| S348.2: `onboardingAnalyticsAgree` | passed | The question was there again; source step opens; switch is on | [switch on](r1-account-on.png) | `7d9a5ad` |
| S348.3: after an answer | passed | Question gone, `onboardingStep` counts 4 instead of 5, walked to the source step | [profile, 4 steps](r1-profile-without.png), [source, 4 steps](r1-source-without.png) | `7d9a5ad` |
| S349: refuse while offline | passed | Wi-Fi and mobile data off, `adb reverse` removed; source step opens. After a restart, still offline, the switch is off and the question does not come back (4 steps) | [question offline](r1-question-offline.png), [switch off offline](r1-account-off-offline.png) | `7d9a5ad` |
| S382: `onboardingSkip` on the profile step | passed | Question opens; `onboardingAnalyticsRefuse` leads to the Today tab. Next time `onboardingSkip` leads to the Today tab at once | [question](r1-question-after-skip.png), [Today after refuse](r1-today-after-refuse.png), [Today after skip](r1-today-after-skip.png) | `7d9a5ad` |
| Question step look | passed | `onboardingAnalyticsTitle` and `onboardingAnalyticsHint` shown; the two answers are the same outlined button, same width (bounds 42 to 1038), neither preselected; nothing clipped | [question](r1-question.png) | `7d9a5ad` |
| Design: question step | not checked | No design linked (the issue says `Design: none`) | | `7d9a5ad` |
| S350: `moreOnboarding` has no analytics step | passed | Throwaway Maestro flow: three steps, profile, caller card, source | [profile](s350-1-profile.png), [source](s350-2-source.png) | `ef227ad` |
| `apps/mobile/.maestro/onboarding.yaml`, unchanged | passed | `maestro --device emulator-5580 test apps/mobile/.maestro/onboarding.yaml` | | `ef227ad` |

In S348 and S349 the switch was read after an app restart, the way from the source step to the Account screen.

![Question](r1-question.png)

![S350, profile step](s350-1-profile.png)

![S350, source step](s350-2-source.png)
