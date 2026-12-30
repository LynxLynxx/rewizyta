import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/pages/month/month_page.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

import '../../helpers/emit_states.dart';
import '../../helpers/pump_app.dart';

class MockMonthSummaryCubit() extends MockCubit<MonthSummaryState> implements MonthSummaryCubit;

void main() {
  final september = DateTime.utc(2026, 9);
  const chimney = ServiceTypeViewModel(
    id: 's1',
    cycleMonths: 12,
    name: 'Komin',
  );

  MonthSummaryViewModel summary({
    int visits = 3,
    int previousVisits = 1,
    bool hasEarlierVisits = true,
    int totalGrosze = 54000,
    int pricedVisits = 3,
    List<MonthWeekViewModel> weeks = const [
      MonthWeekViewModel(firstDay: 1, lastDay: 6, visits: 2),
      MonthWeekViewModel(firstDay: 7, lastDay: 13, visits: 1, isCurrent: true),
    ],
    List<MonthServiceViewModel>? services,
  }) => MonthSummaryViewModel(
    month: september,
    visits: visits,
    previousVisits: previousVisits,
    hasEarlierVisits: hasEarlierVisits,
    totalGrosze: totalGrosze,
    pricedVisits: pricedVisits,
    weeks: weeks,
    services: services ?? [const MonthServiceViewModel(type: chimney, count: 3)],
  );

  late MockMonthSummaryCubit cubit;

  setUp(() {
    cubit = MockMonthSummaryCubit();
    when(() => cubit.errorStream).thenAnswer((_) => const Stream.empty());
  });

  Widget subject() => BlocProvider<MonthSummaryCubit>.value(value: cubit, child: const MonthView());

  testWidgets('shows a spinner while loading', (tester) async {
    when(() => cubit.state).thenReturn(const MonthSummaryState());

    await tester.pumpApp(subject());

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('shows the month, the visits, the revenue, the weeks and the services', (
    tester,
  ) async {
    when(() => cubit.state).thenReturn(
      MonthSummaryState(summary: summary(), canGoPrevious: true, status: ListStatus.ready),
    );

    await tester.pumpApp(subject());

    expect(find.text('Wrzesień 2026'), findsOneWidget);
    expect(find.text('WIZYTY'), findsOneWidget);
    expect(find.text('3'), findsNWidgets(2)); // the visits and the service's count
    expect(find.text('+2 wobec poprz.'), findsOneWidget);
    expect(find.text('UTARG'), findsOneWidget);
    expect(find.text('540 zł'), findsOneWidget);
    expect(find.text('średnio 180 zł'), findsOneWidget);
    expect(find.text('WIZYTY W TYGODNIACH'), findsOneWidget);
    expect(find.text('1–6'), findsOneWidget);
    expect(find.text('7–13'), findsOneWidget);
    expect(find.text('USŁUGI'), findsOneWidget);
    expect(find.text('Komin'), findsOneWidget);
  });

  testWidgets('a month without visits says so and shows no charts', (tester) async {
    when(() => cubit.state).thenReturn(
      MonthSummaryState(
        summary: summary(
          visits: 0,
          previousVisits: 0,
          hasEarlierVisits: false,
          totalGrosze: 0,
          pricedVisits: 0,
          weeks: const [],
          services: const [],
        ),
        status: ListStatus.ready,
      ),
    );

    await tester.pumpApp(subject());

    expect(find.text('W tym miesiącu jeszcze bez wizyt.'), findsOneWidget);
    expect(find.text('pierwszy miesiąc'), findsOneWidget);
    expect(find.text('bez cen'), findsOneWidget);
    expect(find.text('WIZYTY W TYGODNIACH'), findsNothing);
    expect(find.text('USŁUGI'), findsNothing);
  });

  testWidgets('the arrows go to the neighbouring months, and a missing one is disabled', (
    tester,
  ) async {
    when(() => cubit.state).thenReturn(
      MonthSummaryState(summary: summary(), canGoPrevious: true, status: ListStatus.ready),
    );

    await tester.pumpApp(subject());
    await tester.tap(find.byTooltip('Poprzedni miesiąc'));

    verify(() => cubit.previous()).called(1);
    final next = tester.widget<OutlinedButton>(
      find.descendant(
        of: find.byTooltip('Następny miesiąc'),
        matching: find.byType(OutlinedButton),
      ),
    );
    expect(next.onPressed, isNull);
  });

  testWidgets('moving to another month redraws the numbers', (tester) async {
    final states = emitStates(
      cubit,
      MonthSummaryState(summary: summary(), status: ListStatus.ready),
    );
    await tester.pumpApp(subject());

    states.add(
      MonthSummaryState(
        summary: MonthSummaryViewModel(
          month: DateTime.utc(2026, 8),
          visits: 0,
          previousVisits: 0,
          hasEarlierVisits: false,
          totalGrosze: 0,
          pricedVisits: 0,
          weeks: const [],
          services: const [],
        ),
        status: ListStatus.ready,
      ),
    );
    await tester.pump();

    expect(find.text('Sierpień 2026'), findsOneWidget);
  });

  testWidgets('a failed read says so instead of the spinner', (tester) async {
    when(() => cubit.state).thenReturn(const MonthSummaryState(status: ListStatus.failed));

    await tester.pumpApp(subject());

    expect(find.text('Nie udało się wczytać danych. Uruchom aplikację ponownie.'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('W tym miesiącu jeszcze bez wizyt.'), findsNothing);
  });
}
