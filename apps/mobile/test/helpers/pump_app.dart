import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/app/app.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

class MockConnectionCubit() extends MockCubit<AppConnectionState> implements ConnectionCubit;

/// The app-wide connection, online unless [state] says otherwise. A test that
/// shows the shell through a router pumps `App(connection: connectionCubit())`.
MockConnectionCubit connectionCubit([AppConnectionState state = const AppConnectionState()]) {
  final cubit = MockConnectionCubit();
  when(() => cubit.state).thenReturn(state);
  return cubit;
}

extension PumpApp on WidgetTester {
  /// Pumps [widget] under a MaterialApp with the app theme and localizations,
  /// so `context.l10n` and `context.appColors` work in widget tests, and the
  /// app-wide [connection], online by default.
  Future<void> pumpApp(Widget widget, {ConnectionCubit? connection}) async {
    await pumpWidget(
      BlocProvider.value(
        value: connection ?? connectionCubit(),
        child: MaterialApp(
          theme: AppTheme.light(),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: widget,
        ),
      ),
    );
    await pump();
  }
}
