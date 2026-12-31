import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/router/routes/routing/more_route.dart';
import 'package:rewizyta/router/routes/routing/onboarding_route.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';

/// Więcej: the screens used rarely. Przypomnienia SMS, Usługi i cykle,
/// Podsumowanie miesiąca, Ustawienia, Konto, Pierwsze uruchomienie and
/// `moreLicenses` (`docs/APP_FLOW.md`).
class const MorePage({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.moreTitle)),
      body: ListView(
        children: [
          ListTile(
            title: Text(l10n.remindersTitle),
            trailing: const ExcludeSemantics(child: Text('›')),
            onTap: () => const RemindersRoute().push<void>(context),
          ),
          ListTile(
            title: Text(l10n.catalogTitle),
            trailing: const ExcludeSemantics(child: Text('›')),
            onTap: () => const CatalogRoute().push<void>(context),
          ),
          ListTile(
            title: Text(l10n.moreSummary),
            trailing: const ExcludeSemantics(child: Text('›')),
            onTap: () => const MonthRoute().push<void>(context),
          ),
          ListTile(
            title: Text(l10n.moreSettings),
            trailing: const ExcludeSemantics(child: Text('›')),
            onTap: () => const SettingsRoute().push<void>(context),
          ),
          ListTile(
            title: Text(l10n.moreAccount),
            trailing: const ExcludeSemantics(child: Text('›')),
            onTap: () => const AccountRoute().push<void>(context),
          ),
          ListTile(
            title: Text(l10n.moreOnboarding),
            trailing: const ExcludeSemantics(child: Text('›')),
            onTap: () => const OnboardingRoute().push<void>(context),
          ),
          ListTile(
            title: Text(l10n.moreLicenses),
            trailing: const ExcludeSemantics(child: Text('›')),
            onTap: () => const LicensesRoute().push<void>(context),
          ),
        ],
      ),
    );
  }
}
