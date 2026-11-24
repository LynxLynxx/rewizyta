import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/app/app.dart';
import 'package:rewizyta/app/theme/app_theme.dart';
import 'package:rewizyta/pages/today/today_page.dart';
import 'package:rewizyta/router/routes/routing/due_route.dart';
import 'package:rewizyta/router/routes/routing/today_route.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

import '../../helpers/pump_app.dart';

class MockTodayCubit() extends MockCubit<TodayState> implements TodayCubit;

void main() {
  final today = DateTime.utc(2026, 11, 24);
  final freeDay = TodayDayViewModel(day: today, stops: const [], canOptimise: false, isToday: true);
  final busyDay = TodayDayViewModel(
    day: today,
    stops: [
      TodayStopViewModel(
        appointmentId: 'a1',
        clientId: 'c1',
        name: 'Jan Kowalski',
        startsAt: DateTime.utc(2026, 11, 24, 8),
        status: AppointmentStatus.planned,
      ),
    ],
    canOptimise: false,
    isToday: true,
  );

  late MockTodayCubit cubit;

  setUp(() {
    cubit = MockTodayCubit();
    when(() => cubit.errorStream).thenAnswer((_) => const Stream.empty());
  });

  Widget subject() => BlocProvider<TodayCubit>.value(value: cubit, child: const TodayView());

  testWidgets('shows a spinner while loading', (tester) async {
    when(() => cubit.state).thenReturn(const TodayState());

    await tester.pumpApp(subject());

    expect(find.text('Dziś'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('shows the selected day stops', (tester) async {
    when(() => cubit.state).thenReturn(TodayState(days: [busyDay], isLoading: false));

    await tester.pumpApp(subject());

    expect(find.text('Jan Kowalski'), findsOneWidget);
    expect(find.text('Wolne.'), findsNothing);
  });

  testWidgets('an empty day says Wolne. and Otwórz terminy goes to Terminy', (tester) async {
    when(() => cubit.state).thenReturn(TodayState(days: [freeDay], isLoading: false));
    final router = GoRouter(
      initialLocation: const TodayRoute().location,
      routes: [
        GoRoute(path: const TodayRoute().location, builder: (context, state) => subject()),
        GoRoute(path: const DueRoute().location, builder: (context, state) => const Text('due')),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      MaterialApp.router(
        theme: AppTheme.light(),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Wolne.'), findsOneWidget);
    await tester.tap(find.text('Otwórz terminy'));
    await tester.pumpAndSettle();

    expect(router.state.uri.path, '/due');
    expect(find.text('due'), findsOneWidget);
  });
}
