# Issue #148: before and after on the emulator

Before is a debug build of `origin/main` (65e8f8d), after is the branch (945d571), both on the
`rewizyta_qa` AVD. Full-resolution screenshots, compared pixel by pixel below the status bar:
all 11 pairs are identical (first run, sign-in, client form, client form bottom, client card,
booking sheet, visit sheet, Today empty, Today with the next stop, week view, catalogue).
The pairs kept here are scaled down.

The sign-in pair comes from builds with placeholder backend settings, which show the signed-out
screen. The Today next-stop pair was taken with the emulator clock set to the morning, so that a
booking for today was possible.

The six flows in `apps/mobile/.maestro` pass unchanged on the after build.

| Screen | Before | After |
|---|---|---|
| First run | ![before](before-first_run.png) | ![after](after-first_run.png) |
| Sign-in | ![before](before-sign_in.png) | ![after](after-sign_in.png) |
| Client form | ![before](before-client_form.png) | ![after](after-client_form.png) |
| Booking sheet | ![before](before-booking_sheet.png) | ![after](after-booking_sheet.png) |
| Client card | ![before](before-client_card.png) | ![after](after-client_card.png) |
| Week view | ![before](before-week.png) | ![after](after-week.png) |
| Today, next stop | ![before](before-today_stop.png) | ![after](after-today_stop.png) |
