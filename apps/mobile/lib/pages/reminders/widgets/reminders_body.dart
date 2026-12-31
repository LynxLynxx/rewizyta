import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/reminders/widgets/reminders_preview.dart';
import 'package:rewizyta/pages/reminders/widgets/reminders_status_line.dart';
import 'package:rewizyta/pages/reminders/widgets/reminders_switch.dart';
import 'package:rewizyta/pages/reminders/widgets/sliver_reminders_recent.dart';
import 'package:rewizyta/pages/reminders/widgets/sliver_reminders_upcoming.dart';
import 'package:rewizyta/router/routes/routing/more_route.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// Below the app bar: the spinner, the failed read, the note about a profile
/// that is not on the phone yet, or the reminders.
class const RemindersBody({super.key, required final ValueChanged<String> onOpenClient})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final screen = context.select<RemindersCubit, RemindersScreen>((cubit) => cubit.state.screen);
    final l10n = context.l10n;
    return switch (screen) {
      RemindersScreen.loading => const Center(child: CircularProgressIndicator()),
      RemindersScreen.failed => EmptyMessage(text: l10n.listLoadFailed),
      RemindersScreen.noProfile => Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: EmptyMessage(title: l10n.settingsMissingTitle, text: l10n.settingsMissingHint),
      ),
      RemindersScreen.ready => _Reminders(onOpenClient: onOpenClient),
    };
  }
}

class const _Reminders({required final ValueChanged<String> onOpenClient}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, 0),
          sliver: SliverList.list(
            children: [
              Text(l10n.remindersTitle, style: context.textTheme.headlineMedium),
              const SizedBox(height: AppSpacing.md),
              const RemindersSwitch(),
              const SizedBox(height: AppSpacing.sm),
              const RemindersStatusLine(),
              const SizedBox(height: AppSpacing.md),
              const RemindersPreview(),
              const SizedBox(height: AppSpacing.md),
              OutlinedButton(
                onPressed: () => const SettingsRoute().push<void>(context),
                child: Text(l10n.remindersOpenSettings),
              ),
            ],
          ),
        ),
        SliverRemindersUpcoming(onOpenClient: onOpenClient),
        SliverRemindersRecent(onOpenClient: onOpenClient),
        const SliverPadding(padding: EdgeInsets.only(bottom: AppSpacing.lg)),
      ],
    );
  }
}
