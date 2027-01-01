import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/pages/booking/booking_sheet.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

import '../../helpers/emit_states.dart';
import '../../helpers/pump_app.dart';

class MockBookingCubit() extends MockCubit<BookingState> implements BookingCubit;

void main() {
  // 29 September 2026 is a Tuesday.
  final days = [
    for (var i = 0; i < 7; i++)
      BookingDayViewModel(date: DateTime(2026, 9, 29 + i), visitCount: i == 1 ? 3 : 0),
  ];
  final nine = DateTime(2026, 9, 29, 9).toUtc();
  final ten = DateTime(2026, 9, 29, 10).toUtc();
  final loaded = BookingState(isLoading: false, days: days, slots: [nine, ten]);

  late MockBookingCubit cubit;
  late StreamController<BookingSignal> signals;

  setUpAll(() => registerFallbackValue(DateTime.utc(2026)));

  setUp(() {
    cubit = MockBookingCubit();
    signals = StreamController<BookingSignal>.broadcast();
    when(() => cubit.errorStream).thenAnswer((_) => const Stream.empty());
    when(() => cubit.signalStream).thenAnswer((_) => signals.stream);
    when(cubit.book).thenAnswer((_) async {});
    when(cubit.cancel).thenAnswer((_) async {});
  });

  tearDown(() => signals.close());

  Widget subject() => BlocProvider<BookingCubit>.value(
    value: cubit,
    child: const Scaffold(body: BookingSheetView()),
  );

  /// The sheet over a Scaffold of its own, which the snackbar shows on.
  Widget opened() => Scaffold(
    body: Builder(
      builder: (context) => TextButton(
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          builder: (sheetContext) => BlocProvider<BookingCubit>.value(
            value: cubit,
            child: const BookingSheetView(),
          ),
        ),
        child: const Text('open'),
      ),
    ),
  );

  testWidgets('shows a spinner while loading', (tester) async {
    when(() => cubit.state).thenReturn(const BookingState());

    await tester.pumpApp(subject());

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('a chip per day with its visit count, and a chip per free hour', (tester) async {
    // Wide enough for the whole week: the day strip builds only what is near.
    tester.view.physicalSize = const Size(1400, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    when(() => cubit.state).thenReturn(loaded);

    await tester.pumpApp(subject());

    expect(find.text('Umów termin'), findsNWidgets(2));
    expect(find.text('wt 29.09'), findsOneWidget);
    expect(find.text('3 wiz.'), findsOneWidget);
    expect(find.text('wolne'), findsNWidgets(6));
    expect(find.text('09:00'), findsOneWidget);
    expect(find.text('10:00'), findsOneWidget);
    expect(find.text('Odwołaj wizytę'), findsNothing);
  });

  testWidgets('tapping a day, an hour and the switch goes to the cubit', (tester) async {
    when(() => cubit.state).thenReturn(loaded);

    await tester.pumpApp(subject());
    await tester.tap(find.text('3 wiz.'));
    await tester.tap(find.text('10:00'));
    await tester.tap(find.byType(Switch));

    verify(() => cubit.selectDay(1)).called(1);
    verify(() => cubit.selectSlot(ten)).called(1);
    verify(() => cubit.setTimeFixed(value: true)).called(1);
  });

  testWidgets('a phone with large text scrolls to the last day', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    when(() => cubit.state).thenReturn(loaded);

    await tester.pumpApp(subject());
    await tester.scrollUntilVisible(
      find.text('pn 05.10'),
      100,
      scrollable: find.descendant(of: find.byType(ChipStrip), matching: find.byType(Scrollable)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'pn 05.10'));

    expect(tester.takeException(), isNull);
    verify(() => cubit.selectDay(6)).called(1);
  });

  group('proposals', () {
    // 2 October 2026 is a Friday.
    final proposals = [
      BookingProposalViewModel(date: DateTime(2026, 10, 2), km: 2.44),
      BookingProposalViewModel(date: DateTime(2026, 10, 6), km: 7),
    ];

    testWidgets('are hidden when there are none', (tester) async {
      when(() => cubit.state).thenReturn(loaded);

      await tester.pumpApp(subject());

      expect(find.text('PROPONOWANE'), findsNothing);
      expect(find.byType(ActionChip), findsNothing);
    });

    testWidgets('show each day with its km, and a tap selects it', (tester) async {
      when(() => cubit.state).thenReturn(
        BookingState(isLoading: false, days: days, slots: [nine], proposals: proposals),
      );

      await tester.pumpApp(subject());

      expect(find.text('PROPONOWANE'), findsOneWidget);
      expect(find.text('pt 02.10 · 2,4 km'), findsOneWidget);
      expect(find.text('wt 06.10 · 7,0 km'), findsOneWidget);
      expect(find.bySemanticsLabel('wtorek 06.10, 7,0 km'), findsOneWidget);
      await tester.tap(find.text('wt 06.10 · 7,0 km'));
      verify(() => cubit.selectDate(DateTime(2026, 10, 6))).called(1);
    });
  });

  testWidgets('the button waits for an hour', (tester) async {
    when(() => cubit.state).thenReturn(loaded);

    await tester.pumpApp(subject());

    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
  });

  testWidgets('the picked hour names the booking on the button', (tester) async {
    when(() => cubit.state).thenReturn(
      BookingState(isLoading: false, days: days, slots: [nine, ten], selectedSlot: nine),
    );

    await tester.pumpApp(subject());

    expect(find.text('Umów na wt 29.09, 09:00'), findsOneWidget);
    await tester.tap(find.byType(FilledButton));
    verify(cubit.book).called(1);
  });

  testWidgets('says so when the day has no free hour', (tester) async {
    when(() => cubit.state).thenReturn(BookingState(isLoading: false, days: days));

    await tester.pumpApp(subject());

    expect(find.text('Brak wolnych godzin tego dnia.'), findsOneWidget);
  });

  final back = find.widgetWithIcon(IconButton, Icons.chevron_left);
  final forward = find.widgetWithIcon(IconButton, Icons.chevron_right);

  testWidgets('the arrow forward moves the week, back waits for a later one', (tester) async {
    when(() => cubit.state).thenReturn(loaded);

    await tester.pumpApp(subject());

    expect(tester.widget<IconButton>(back).onPressed, isNull);
    await tester.tap(forward);
    verify(cubit.nextWeek).called(1);
  });

  testWidgets('the arrow back is on from the second week', (tester) async {
    when(() => cubit.state).thenReturn(
      BookingState(isLoading: false, days: days, slots: [nine], canGoBack: true),
    );

    await tester.pumpApp(subject());
    await tester.tap(back);

    verify(cubit.previousWeek).called(1);
  });

  testWidgets('a client with a booking moves it or cancels it', (tester) async {
    when(() => cubit.state).thenReturn(
      BookingState(isLoading: false, days: days, slots: [nine], hasBooking: true),
    );

    await tester.pumpApp(subject());

    expect(find.text('Zmień termin'), findsNWidgets(2));
    await tester.ensureVisible(find.text('Odwołaj wizytę'));
    await tester.tap(find.text('Odwołaj wizytę'));
    verify(cubit.cancel).called(1);
  });

  testWidgets('a save ending while the sheet closes leaves the opener', (tester) async {
    when(() => cubit.state).thenReturn(loaded);
    Object? result;
    await tester.pumpApp(
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showModalBottomSheet<Object>(
              context: context,
              isScrollControlled: true,
              builder: (sheetContext) => BlocProvider<BookingCubit>.value(
                value: cubit,
                child: const BookingSheetView(),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(BookingSheetView), findsOneWidget);
    signals.add(BookingSignal.booked);
    await tester.pumpAndSettle();

    expect(find.byType(BookingSheetView), findsNothing);
    expect(find.text('open'), findsOneWidget);
    expect(find.text(tester.element(find.text('open')).l10n.bookingBooked), findsOneWidget);
    expect(result, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a booked signal closes the sheet and says so', (tester) async {
    when(() => cubit.state).thenReturn(loaded);
    await tester.pumpApp(opened());
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    signals.add(BookingSignal.booked);
    await tester.pumpAndSettle();

    expect(find.byType(BookingSheetView), findsNothing);
    expect(find.text('Umówiono wizytę.'), findsOneWidget);
  });

  testWidgets('offline, a booked signal says when it goes out', (tester) async {
    when(() => cubit.state).thenReturn(loaded);
    await tester.pumpApp(
      opened(),
      connection: connectionCubit(const AppConnectionState(banner: ConnectionBanner.offline)),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    signals.add(BookingSignal.booked);
    await tester.pumpAndSettle();

    expect(find.text('Umówiono wizytę. Wyślemy, gdy wróci zasięg.'), findsOneWidget);
  });

  testWidgets('a cancelled signal closes the sheet and says so', (tester) async {
    when(() => cubit.state).thenReturn(loaded);
    await tester.pumpApp(opened());
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    signals.add(BookingSignal.cancelled);
    await tester.pumpAndSettle();

    expect(find.byType(BookingSheetView), findsNothing);
    expect(find.text('Odwołano wizytę.'), findsOneWidget);
  });

  testWidgets('offline, a cancelled signal says when it goes out', (tester) async {
    when(() => cubit.state).thenReturn(loaded);
    await tester.pumpApp(
      opened(),
      connection: connectionCubit(const AppConnectionState(banner: ConnectionBanner.offline)),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    signals.add(BookingSignal.cancelled);
    await tester.pumpAndSettle();

    expect(find.text('Odwołano wizytę. Wyślemy, gdy wróci zasięg.'), findsOneWidget);
  });

  testWidgets('the spinner, the hours and the footer follow the next state', (tester) async {
    final states = emitStates(cubit, const BookingState());
    await tester.pumpApp(subject());
    bool isPicked(String hour) =>
        tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, hour)).selected;
    VoidCallback? book() => tester.widget<FilledButton>(find.byType(FilledButton)).onPressed;

    states.add(loaded);
    await tester.pump();

    expect(isPicked('09:00'), isFalse);
    expect(book(), isNull);

    final picked = BookingState(
      isLoading: false,
      days: days,
      slots: [nine, ten],
      selectedSlot: nine,
      isTimeFixed: true,
    );
    states.add(picked);
    await tester.pump();

    expect(isPicked('09:00'), isTrue);
    expect(book(), isNotNull);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);

    final eleven = DateTime(2026, 9, 29, 11).toUtc();
    states.add(BookingState(isLoading: false, days: days, slots: [nine, ten, eleven]));
    await tester.pump();

    expect(find.widgetWithText(ChoiceChip, '11:00'), findsOneWidget);
  });

  testWidgets('shorter lists emitted under mounted chips do not throw', (tester) async {
    final states = StreamController<BookingState>.broadcast();
    addTearDown(states.close);
    whenListen(
      cubit,
      states.stream,
      initialState: BookingState(
        isLoading: false,
        days: days,
        slots: [nine, ten],
        proposals: [BookingProposalViewModel(date: DateTime(2026, 10, 2), km: 2)],
      ),
    );
    await tester.pumpApp(subject());

    states.add(BookingState(isLoading: false, days: [days.first], slots: [nine]));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(ChoiceChip), findsNWidgets(2));

    states.add(const BookingState(isLoading: false));
    await tester.pumpAndSettle();
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.byType(ActionChip), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
