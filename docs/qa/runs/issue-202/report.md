# Issue #202: QA on the emulator

Plain build (`bash tool/qa_start.sh`), `emulator-5580`, app code at `ef227ad`.

| Check | Result | How |
|---|---|---|
| S350: `moreOnboarding` has no analytics step | passed | throwaway Maestro flow: three steps, profile, caller card, source |
| `apps/mobile/.maestro/onboarding.yaml`, unchanged | passed | `maestro --device emulator-5580 test apps/mobile/.maestro/onboarding.yaml` |
| S348, S349, S382 | not checked | need the local Supabase stack |

![S350, profile step](s350-1-profile.png)

![S350, source step](s350-2-source.png)
