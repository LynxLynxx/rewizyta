import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// Use this, not `AppLocalizations.localizationsDelegates`: on Flutter 3.50
/// gen-l10n still emits flutter_localizations' Material and Cupertino
/// delegates, which material_ui widgets do not read, so Polish would have no
/// `MaterialLocalizations`. Go back to the generated list once gen-l10n emits
/// the material_ui ones.
const appLocalizationsDelegates = <LocalizationsDelegate<dynamic>>[
  AppLocalizations.delegate,
  ...GlobalMaterialLocalizations.delegates,
];

class const App({required final GoRouter router, super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      onGenerateTitle: (context) => context.l10n.appTitle,
      theme: AppTheme.light(),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: router,
    );
  }
}
