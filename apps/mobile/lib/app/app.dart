import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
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

/// Provides [connection] to every page: the shell's offline banner and the
/// confirmations read it. Its owner closes it.
class const App({
  required final GoRouter router,
  required final ConnectionCubit connection,
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: connection,
      child: MaterialApp.router(
        onGenerateTitle: (context) => context.l10n.appTitle,
        theme: AppTheme.light(),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        // A tap on an empty place closes the keyboard, on every screen and sheet.
        builder: (context, child) => GestureDetector(
          // Without this, screen readers and UI drivers see the whole app as one button.
          excludeFromSemantics: true,
          onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
          child: child,
        ),
        routerConfig: router,
      ),
    );
  }
}
