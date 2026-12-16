import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/shell/widgets/offline_banner.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The tabs, in the order of the shell branches in `Routes`.
enum AppTab() {
  today,
  due,
  clients,
  more;

  String label(AppLocalizations l10n) => switch (this) {
    AppTab.today => l10n.todayTitle,
    AppTab.due => l10n.dueTitle,
    AppTab.clients => l10n.clientsTitle,
    AppTab.more => l10n.moreTitle,
  };
}

/// The bottom navigation: a Material [NavigationBar] with text tabs, no icons;
/// the active one in ink, 600, under a 3 px accent bar (`docs/DESIGN_BRIEF.md`,
/// "The app"). Colours and label styles come from the theme's `navigationBarTheme`.
///
/// Offline, every tab's page sits under the [OfflineBanner].
///
/// Back on a tab root other than Dziś goes to Dziś; back on Dziś leaves the
/// app (`docs/APP_FLOW.md`). go_router pops a route pushed inside a tab first.
class const AppShell({
  super.key,
  required final AppTab current,
  required final ValueChanged<AppTab> onSelect,
  required final Widget child,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    const bar = SizedBox(width: AppSpacing.xl, height: 3);
    return PopScope(
      canPop: current == AppTab.today,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) onSelect(AppTab.today);
      },
      child: Scaffold(
        body: OfflineBanner(child: child),
        bottomNavigationBar: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: context.colorScheme.outlineVariant)),
          ),
          child: NavigationBar(
            selectedIndex: current.index,
            onDestinationSelected: (index) => onSelect(AppTab.values[index]),
            destinations: [
              for (final tab in AppTab.values)
                NavigationDestination(
                  icon: bar,
                  selectedIcon: ColoredBox(color: context.appColors.accent, child: bar),
                  label: tab.label(context.l10n),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
