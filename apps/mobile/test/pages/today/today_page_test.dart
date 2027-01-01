import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/app/app.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/pages/directions/directions_sheet.dart';
import 'package:rewizyta/pages/today/today_page.dart';
import 'package:rewizyta/pages/visits/visit_sheet.dart';
import 'package:rewizyta/router/routes/routing/due_route.dart';
import 'package:rewizyta/router/routes/routing/today_route.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import '../../helpers/emit_states.dart';
import '../../helpers/fake_url_launcher.dart';
import '../../helpers/pump_app.dart';

class MockTodayCubit() extends MockCubit<TodayState> implements TodayCubit;

class MockVisitFormCubit() extends MockCubit<VisitFormState> implements VisitFormCubit;

/// Registers into the get_it instance that `Dependencies` resolves from;
/// `register*` is protected to subclasses.
class _TestDependencies() extends DependencyProvider {
  void factory<T extends Object>(T Function() create) => registerFactory<T>(create);
}

void main() {
  // Tuesday.
  final today = DateTime.utc(2026, 11, 24);
  final tomorrow = DateTime.utc(2026, 11, 25);

  TodayStopViewModel stop(
    String id, {
    int hour = 9,
    TodayStopStatus status = TodayStopStatus.planned,
    String? phone,
    String? address,
    double? legKm,
    int? legMinutes,
  }) => TodayStopViewModel(
    appointmentId: 'a$id',
    clientId: 'c$id',
    name: 'Klient $id',
    town: 'Nysa',
    address: address,
    phone: phone,
    startsAt: DateTime(2026, 11, 24, hour).toUtc(),
    status: status,
    legKm: legKm,
    legMinutes: legMinutes,
  );

  TodayDayViewModel day(
    List<TodayStopViewModel> stops, {
    DateTime? on,
    bool canOptimise = false,
    double? routeKm,
    double? savingKm,
  }) {
    final date = on ?? today;
    return TodayDayViewModel(
      day: date,
      stops: stops,
      canOptimise: canOptimise,
      isToday: date == today,
      routeKm: routeKm,
      savingKm: savingKm,
    );
  }

  final freeDay = day(const []);
  final busyDay = day([stop('1', phone: '+48601234567'), stop('2', hour: 11)]);

  late MockTodayCubit cubit;
  late StreamController<TodaySignal> signals;

  setUp(() {
    cubit = MockTodayCubit();
    signals = StreamController<TodaySignal>.broadcast();
    when(() => cubit.errorStream).thenAnswer((_) => const Stream.empty());
    when(() => cubit.signalStream).thenAnswer((_) => signals.stream);
  });

  tearDown(() => signals.close());

  void showing(List<TodayDayViewModel> days, {int selected = 0, int overdueUnbooked = 0}) {
    when(() => cubit.state).thenReturn(
      TodayState(
        days: days,
        selected: selected,
        overdueUnbooked: overdueUnbooked,
        isLoading: false,
      ),
    );
  }

  Widget subject() => BlocProvider<TodayCubit>.value(value: cubit, child: const TodayView());

  /// Dziś under a router with Terminy and a client card that pops with
  /// `true` ("deleted") when its button is tapped.
  Future<GoRouter> pumpRouted(WidgetTester tester) async {
    final router = GoRouter(
      initialLocation: const TodayRoute().location,
      routes: [
        GoRoute(path: const TodayRoute().location, builder: (context, state) => subject()),
        GoRoute(path: const DueRoute().location, builder: (context, state) => const Text('due')),
        GoRoute(
          path: '/clients/:id',
          builder: (context, state) => TextButton(
            onPressed: () => context.pop(true),
            child: Text('card ${state.pathParameters['id']}'),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(App(router: router, connection: connectionCubit()));
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets('shows a spinner while loading', (tester) async {
    when(() => cubit.state).thenReturn(const TodayState());

    await tester.pumpApp(subject());

    expect(find.text('Dziś'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('a failed load says so and offers Terminy instead of a blank screen', (
    tester,
  ) async {
    when(() => cubit.state).thenReturn(const TodayState(isLoading: false));

    await tester.pumpApp(subject());

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Nie udało się wczytać planu.'), findsOneWidget);
    expect(find.text('Otwórz terminy'), findsOneWidget);
  });

  group('subtitle', () {
    testWidgets('leaves out 0 zrobione', (tester) async {
      showing([busyDay]);

      await tester.pumpApp(subject());

      expect(find.text('24.11 · 2 wizyty'), findsOneWidget);
    });

    testWidgets('counts the done visits', (tester) async {
      showing([
        day([stop('1', status: TodayStopStatus.done), stop('2', hour: 11)]),
      ]);

      await tester.pumpApp(subject());

      expect(find.text('24.11 · 2 wizyty · 1 zrobione'), findsOneWidget);
    });

    testWidgets('adds the route km when known', (tester) async {
      showing([
        day([stop('1'), stop('2', hour: 11)], routeKm: 18.46),
      ]);

      await tester.pumpApp(subject());

      expect(find.text('24.11 · 2 wizyty · ok. 18,5 km'), findsOneWidget);
    });
  });

  group('strip', () {
    testWidgets('reads each day with its visits, selected state included', (tester) async {
      final semantics = tester.ensureSemantics();
      showing([busyDay, day(const [], on: tomorrow)]);

      await tester.pumpApp(subject());

      expect(
        tester.getSemantics(find.bySemanticsLabel('wtorek 24.11, 2 wizyty')),
        isSemantics(label: 'wtorek 24.11, 2 wizyty', isButton: true, isSelected: true),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('środa 25.11, 0 wizyt')),
        isSemantics(label: 'środa 25.11, 0 wizyt', isButton: true, isSelected: false),
      );
      semantics.dispose();
    });

    testWidgets('each day is at least a 48 dp target', (tester) async {
      showing([busyDay]);

      await tester.pumpApp(subject());
      final chip = tester.getSize(find.byType(ChoiceChip));

      expect(chip.width, greaterThanOrEqualTo(48));
      expect(chip.height, greaterThanOrEqualTo(48));
    });

    testWidgets('a tap selects the day', (tester) async {
      showing([busyDay, day(const [], on: tomorrow)]);

      await tester.pumpApp(subject());
      await tester.tap(find.text('25'));

      verify(() => cubit.selectDay(1)).called(1);
    });
  });

  group('banner', () {
    testWidgets('is hidden at 0', (tester) async {
      showing([busyDay]);

      await tester.pumpApp(subject());

      expect(find.textContaining('po terminie bez umówionej wizyty'), findsNothing);
    });

    testWidgets('counts the overdue clients and opens Terminy', (tester) async {
      showing([busyDay], overdueUnbooked: 3);

      final router = await pumpRouted(tester);
      expect(find.text('3 klientów po terminie bez umówionej wizyty ›'), findsOneWidget);
      await tester.tap(find.textContaining('po terminie bez umówionej wizyty'));
      await tester.pumpAndSettle();

      expect(router.state.uri.path, '/due');
    });

    testWidgets('reads the words, not the glyph', (tester) async {
      final semantics = tester.ensureSemantics();
      showing([busyDay], overdueUnbooked: 1);

      await tester.pumpApp(subject());

      expect(
        find.bySemanticsLabel('1 klient po terminie bez umówionej wizyty'),
        findsOneWidget,
      );
      semantics.dispose();
    });
  });

  group('next-stop card', () {
    testWidgets("shows today's first planned stop with its actions", (tester) async {
      showing([
        day([
          stop('1', status: TodayStopStatus.done),
          stop('2', hour: 10, phone: '+48601234567'),
          stop('3', hour: 11),
        ]),
      ]);

      await tester.pumpApp(subject());

      expect(find.text('NASTĘPNA'), findsOneWidget);
      final card = find.ancestor(of: find.text('NASTĘPNA'), matching: find.byType(Card));
      expect(find.descendant(of: card, matching: find.text('Klient 2')), findsOneWidget);
      expect(find.descendant(of: card, matching: find.text('Zadzwoń')), findsOneWidget);
      expect(find.descendant(of: card, matching: find.text('Zapisz wizytę')), findsOneWidget);
      expect(find.descendant(of: card, matching: find.text('Nie było klienta')), findsOneWidget);
    });

    testWidgets('its buttons are their own button nodes', (tester) async {
      final semantics = tester.ensureSemantics();
      showing([busyDay]);

      await tester.pumpApp(subject());

      for (final label in ['Zadzwoń', 'Zapisz wizytę', 'Nie było klienta']) {
        expect(tester.getSemantics(find.text(label)), isSemantics(label: label, isButton: true));
      }
      semantics.dispose();
    });

    testWidgets('a tap on the card opens the client', (tester) async {
      showing([busyDay]);

      await pumpRouted(tester);
      await tester.tap(find.text('NASTĘPNA'));
      await tester.pumpAndSettle();

      expect(find.text('card c1'), findsOneWidget);
    });

    testWidgets('hides Zadzwoń without a phone', (tester) async {
      showing([
        day([stop('1')]),
      ]);

      await tester.pumpApp(subject());

      expect(find.text('NASTĘPNA'), findsOneWidget);
      expect(find.text('Zadzwoń'), findsNothing);
    });

    testWidgets('Zadzwoń opens the dialer', (tester) async {
      final launcher = FakeUrlLauncher();
      final previous = UrlLauncherPlatform.instance;
      UrlLauncherPlatform.instance = launcher;
      addTearDown(() => UrlLauncherPlatform.instance = previous);
      showing([busyDay]);

      await tester.pumpApp(subject());
      await tester.tap(find.text('Zadzwoń'));
      await tester.pump();

      expect(launcher.launched, ['tel:+48601234567']);
    });

    testWidgets('Dojazd opens the sheet with the address of the stop', (
      tester,
    ) async {
      showing([
        day([stop('1', address: 'ul. Polna 3, 37-100 Łańcut'), stop('2', hour: 10)]),
      ]);

      await tester.pumpApp(subject());
      await tester.tap(find.text('Dojazd'));
      await tester.pumpAndSettle();

      expect(find.byType(DirectionsSheet), findsOneWidget);
      expect(find.text('ul. Polna 3, 37-100 Łańcut'), findsOneWidget);
    });

    testWidgets('has no Dojazd without an address', (tester) async {
      showing([busyDay]);

      await tester.pumpApp(subject());

      expect(find.text('NASTĘPNA'), findsOneWidget);
      expect(find.text('Dojazd'), findsNothing);
    });

    testWidgets('is not shown on another day', (tester) async {
      showing([
        day([stop('1')], on: tomorrow),
      ]);

      await tester.pumpApp(subject());

      expect(find.text('NASTĘPNA'), findsNothing);
      expect(find.text('Klient 1'), findsOneWidget);
    });

    testWidgets('Nie było klienta marks the stop and Cofnij plans it again', (tester) async {
      showing([busyDay]);
      when(() => cubit.markNoShow(any())).thenAnswer((_) async {});
      when(() => cubit.undoNoShow(any())).thenAnswer((_) async {});

      await tester.pumpApp(subject());
      await tester.tap(find.text('Nie było klienta'));
      verify(() => cubit.markNoShow('a1')).called(1);

      signals.add(const NoShowMarked('a1'));
      await tester.pumpAndSettle();
      expect(find.text('Oznaczono: nie było klienta.'), findsOneWidget);
      await tester.tap(find.text('Cofnij'));

      verify(() => cubit.undoNoShow('a1')).called(1);
    });

    testWidgets('offline, a no show says when it goes out and keeps Cofnij', (tester) async {
      showing([busyDay]);
      when(() => cubit.undoNoShow(any())).thenAnswer((_) async {});

      await tester.pumpApp(
        subject(),
        connection: connectionCubit(const AppConnectionState(banner: ConnectionBanner.offline)),
      );
      signals.add(const NoShowMarked('a1'));
      await tester.pumpAndSettle();

      expect(
        find.text('Oznaczono: nie było klienta. Wyślemy, gdy wróci zasięg.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Cofnij'));

      verify(() => cubit.undoNoShow('a1')).called(1);
    });

    group('Zapisz wizytę', () {
      late MockVisitFormCubit visitCubit;

      setUp(() {
        visitCubit = MockVisitFormCubit();
        when(() => visitCubit.state).thenReturn(const VisitFormState(isLoading: false));
        when(() => visitCubit.errorStream).thenAnswer((_) => const Stream.empty());
        when(() => visitCubit.signalStream).thenAnswer((_) => const Stream.empty());
        when(() => visitCubit.init('c1', appointmentId: 'a1')).thenAnswer((_) async {});
        _TestDependencies().factory<VisitFormCubit>(() => visitCubit);
      });

      tearDown(() => Dependencies.instance.reset);

      testWidgets('opens the visit sheet for the stop', (tester) async {
        showing([busyDay]);

        await tester.pumpApp(subject());
        await tester.tap(find.text('Zapisz wizytę'));
        await tester.pumpAndSettle();

        expect(find.byType(VisitSheetView), findsOneWidget);
        verify(() => visitCubit.init('c1', appointmentId: 'a1')).called(1);
      });
    });
  });

  group('rows', () {
    testWidgets('show time, name, town and the status tag', (tester) async {
      showing([
        day([
          stop('1', status: TodayStopStatus.done),
          stop('2', hour: 10, status: TodayStopStatus.noShow),
          stop('3', hour: 11),
          stop('4', hour: 12),
        ]),
      ]);

      await tester.pumpApp(subject());

      expect(find.text('09:00'), findsOneWidget);
      expect(find.text('Klient 1'), findsOneWidget);
      expect(find.text('zrobione'), findsOneWidget);
      expect(find.text('nie było'), findsOneWidget);
      expect(find.text('Nysa'), findsNWidgets(4));
      // Klient 3 is the card; Klient 4 is a planned row without a tag.
      expect(find.text('Klient 4'), findsOneWidget);
    });

    testWidgets('a planned row shows the km and minutes from the stop before, a done row its tag', (
      tester,
    ) async {
      showing([
        day([
          stop('1', status: TodayStopStatus.done, legKm: 1.1, legMinutes: 2),
          stop('2', hour: 10, legKm: 2, legMinutes: 3),
          stop('3', hour: 11, legKm: 3.2, legMinutes: 5),
          stop('4', hour: 12),
        ]),
      ]);

      await tester.pumpApp(subject());

      expect(find.text('~3,2 km, ~5 min'), findsOneWidget);
      // The row reads as one merged node; the leg is in words, without tildes.
      expect(find.bySemanticsLabel(RegExp('około 3,2 km, około 5 min')), findsWidgets);
      expect(find.bySemanticsLabel(RegExp('~')), findsNothing);
      expect(find.text('zrobione'), findsOneWidget);
      expect(find.textContaining('1,1 km'), findsNothing);
      // Klient 2 is the card, which shows no km.
      expect(find.textContaining('2,0 km'), findsNothing);
      expect(find.text('Klient 4'), findsOneWidget);
      expect(find.textContaining(' km'), findsOneWidget);
    });

    testWidgets('keep the tag at the end of the row beside a long subtitle', (tester) async {
      tester.view
        ..physicalSize = const Size(360, 640)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      showing([
        day([
          TodayStopViewModel(
            appointmentId: 'a1',
            clientId: 'c1',
            name: 'Klient 1',
            town: 'Nysa',
            services: const [
              ServiceTypeViewModel(
                id: 's1',
                cycleMonths: 12,
                name: 'Przegląd przewodów kominowych',
              ),
            ],
            startsAt: DateTime(2026, 11, 24, 9).toUtc(),
            status: TodayStopStatus.done,
          ),
        ]),
      ]);

      await tester.pumpApp(subject());

      final tag = tester.getRect(find.text('zrobione'));
      expect(tag.left, greaterThan(tester.getRect(find.textContaining('Przegląd')).right));
      // The row's padding and the tag's own end padding before the screen edge.
      expect(tag.right, closeTo(360 - AppSpacing.md - AppSpacing.sm, 1));
    });

    testWidgets('a tap opens the client, and a delete there offers Cofnij', (tester) async {
      showing([
        day([stop('1', status: TodayStopStatus.done)]),
      ]);
      when(() => cubit.restoreClient('c1')).thenAnswer((_) async {});

      await pumpRouted(tester);
      await tester.tap(find.text('Klient 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('card c1'));
      await tester.pumpAndSettle();

      expect(find.text('Usunięto klienta.'), findsOneWidget);
      await tester.tap(find.text('Cofnij'));
      verify(() => cubit.restoreClient('c1')).called(1);
    });
  });

  group('drag', () {
    final threeTomorrow = day([stop('1'), stop('2', hour: 10), stop('3', hour: 11)], on: tomorrow);

    setUp(() => when(() => cubit.moveStop(any(), any())).thenAnswer((_) async {}));

    /// Presses at [from], waits [hold], then moves 50 px down in steps: past
    /// the next row's middle, short of the one after it.
    Future<void> dragDown(WidgetTester tester, Offset from, {Duration hold = Duration.zero}) async {
      final gesture = await tester.startGesture(from);
      await tester.pump(hold);
      for (var i = 0; i < 5; i++) {
        await gesture.moveBy(const Offset(0, 10));
        await tester.pump();
      }
      await gesture.up();
      await tester.pumpAndSettle();
    }

    testWidgets('a long press and a drag move the stop through the cubit', (tester) async {
      showing([threeTomorrow]);

      await tester.pumpApp(subject());
      await dragDown(
        tester,
        tester.getCenter(find.text('Klient 1')),
        hold: const Duration(seconds: 1),
      );

      verify(() => cubit.moveStop('a1', 1)).called(1);
    });

    testWidgets('a swipe from the right edge of a stop scrolls and never moves it', (tester) async {
      showing([threeTomorrow]);

      await tester.pumpApp(subject());
      // Where a right thumb scrolls, and where an instant drag handle used to sit.
      final width = tester.getSize(find.byType(TodayView)).width;
      await dragDown(tester, Offset(width - 24, tester.getCenter(find.text('Klient 1')).dy));

      verifyNever(() => cubit.moveStop(any(), any()));
    });

    testWidgets('a tap on the held row, above the provider, throws nothing', (tester) async {
      showing([threeTomorrow]);

      await pumpRouted(tester);
      final drag = await tester.startGesture(tester.getCenter(find.text('Klient 1')));
      await tester.pump(const Duration(seconds: 1));
      await drag.moveBy(const Offset(0, 30));
      await tester.pump();
      // The held row is now the proxy in the overlay.
      await tester.tap(find.text('Klient 1'), pointer: 7);
      await drag.up();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });

    testWidgets('the next-stop card is dragged by its text and the space beside it', (
      tester,
    ) async {
      showing([busyDay]);

      await tester.pumpApp(subject());
      final width = tester.getSize(find.byType(TodayView)).width;
      final label = tester.getRect(find.text('NASTĘPNA'));
      final gesture = await tester.startGesture(Offset(width - 48, label.center.dy));
      await tester.pump(const Duration(seconds: 1));
      // The card is today's first stop: past the row below it.
      for (var i = 0; i < 30; i++) {
        await gesture.moveBy(const Offset(0, 10));
        await tester.pump();
      }
      await gesture.up();
      await tester.pumpAndSettle();

      verify(() => cubit.moveStop('a1', 1)).called(1);
    });

    testWidgets('a slow press on a card button still presses it', (tester) async {
      showing([busyDay]);
      when(() => cubit.markNoShow(any())).thenAnswer((_) async {});

      await tester.pumpApp(subject());
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Nie było klienta')),
      );
      await tester.pump(const Duration(seconds: 1));
      await gesture.up();
      await tester.pumpAndSettle();

      verify(() => cubit.markNoShow(any())).called(1);
    });

    testWidgets('a long press released in place neither moves the stop nor opens the client', (
      tester,
    ) async {
      showing([threeTomorrow]);

      final router = await pumpRouted(tester);
      final gesture = await tester.startGesture(tester.getCenter(find.text('Klient 1')));
      await tester.pump(const Duration(seconds: 1));
      await gesture.up();
      await tester.pumpAndSettle();

      verifyNever(() => cubit.moveStop(any(), any()));

      expect(router.state.uri.path, const TodayRoute().location);
    });
  });

  testWidgets('an empty day says Wolne. under the strip and Otwórz terminy goes to Terminy', (
    tester,
  ) async {
    showing([freeDay]);

    final router = await pumpRouted(tester);
    expect(find.text('Wolne.'), findsOneWidget);
    expect(find.textContaining('Zadzwoń do kogoś z listy terminów'), findsOneWidget);
    expect(find.text('wt'), findsOneWidget);
    await tester.tap(find.text('Otwórz terminy'));
    await tester.pumpAndSettle();

    expect(router.state.uri.path, '/due');
    expect(find.text('due'), findsOneWidget);
  });

  testWidgets('says all done today once nothing is planned, and keeps the rows', (tester) async {
    showing([
      day([
        stop('1', status: TodayStopStatus.done),
        stop('2', hour: 10, status: TodayStopStatus.noShow),
      ]),
    ]);

    await tester.pumpApp(subject());

    expect(find.text('Wszystko zrobione.'), findsOneWidget);
    expect(find.text('NASTĘPNA'), findsNothing);
    expect(find.text('Klient 1'), findsOneWidget);
    expect(find.text('Klient 2'), findsOneWidget);
  });

  group('Ułóż trasę najkrócej', () {
    testWidgets('is hidden when the order would not change', (tester) async {
      showing([busyDay]);

      await tester.pumpApp(subject());

      expect(find.text('Ułóż trasę najkrócej'), findsNothing);
    });

    testWidgets('optimises the day and says so', (tester) async {
      showing([
        day([stop('1'), stop('2', hour: 11)], canOptimise: true),
      ]);
      when(() => cubit.optimise()).thenAnswer((_) async {});

      await tester.pumpApp(subject());
      await tester.tap(find.text('Ułóż trasę najkrócej'));
      signals.add(const RouteOptimised());
      await tester.pump();

      verify(() => cubit.optimise()).called(1);
      expect(find.text('Trasa ułożona'), findsOneWidget);
    });

    testWidgets('offline, says when the new order goes out', (tester) async {
      showing([busyDay]);

      await tester.pumpApp(
        subject(),
        connection: connectionCubit(const AppConnectionState(banner: ConnectionBanner.offline)),
      );
      signals.add(const RouteOptimised());
      await tester.pumpAndSettle();

      expect(find.text('Trasa ułożona. Wyślemy, gdy wróci zasięg.'), findsOneWidget);
    });

    testWidgets('names the km it saves', (tester) async {
      showing([
        day([stop('1'), stop('2', hour: 11)], canOptimise: true, routeKm: 12, savingKm: 2.3),
      ]);

      await tester.pumpApp(subject());

      expect(find.text('Ułóż trasę najkrócej · 2,3 km mniej'), findsOneWidget);
    });
  });

  group('Tydzień', () {
    testWidgets('shows a card per day with its count or wolne, and its stops', (tester) async {
      showing([busyDay, day(const [], on: tomorrow)]);

      await tester.pumpApp(subject());
      await tester.tap(find.text('Tydzień'));
      await tester.pump();

      expect(find.text('wt 24.11'), findsOneWidget);
      expect(find.text('2 wiz.'), findsOneWidget);
      expect(find.text('Klient 1 · Nysa'), findsOneWidget);
      expect(find.text('11:00'), findsOneWidget);
      expect(find.text('śr 25.11'), findsOneWidget);
      expect(find.text('wolne'), findsOneWidget);
      // Dzień's strip and card are gone.
      expect(find.byType(ChoiceChip), findsNothing);
      expect(find.text('NASTĘPNA'), findsNothing);
    });

    testWidgets('adds the route km to the count when known', (tester) async {
      showing([
        day([stop('1'), stop('2', hour: 11)], routeKm: 7.36),
      ]);

      await tester.pumpApp(subject());
      await tester.tap(find.text('Tydzień'));
      await tester.pump();

      expect(find.text('2 wiz. · 7,4 km'), findsOneWidget);
    });

    testWidgets('a card tap selects that day and goes back to Dzień', (tester) async {
      showing([busyDay, day(const [], on: tomorrow)]);

      await tester.pumpApp(subject());
      await tester.tap(find.text('Tydzień'));
      await tester.pump();
      await tester.tap(find.text('śr 25.11'));
      await tester.pump();

      verify(() => cubit.selectDay(1)).called(1);
      expect(find.text('wolne'), findsNothing);
      expect(find.byType(ChoiceChip), findsNWidgets(2));
    });

    testWidgets("highlights today's header", (tester) async {
      showing([busyDay, day(const [], on: tomorrow)]);

      await tester.pumpApp(subject());
      await tester.tap(find.text('Tydzień'));
      await tester.pump();

      Color? header(String label) =>
          (tester
                      .widget<DecoratedBox>(
                        find
                            .ancestor(of: find.text(label), matching: find.byType(DecoratedBox))
                            .first,
                      )
                      .decoration
                  as BoxDecoration)
              .color;
      final selected = AppTheme.light().extension<AppColors>()!.selectedBackground;
      expect(header('wt 24.11'), selected);
      expect(header('śr 25.11'), isNot(selected));
    });
  });

  group('fits a phone at 200% text', () {
    /// A full week on a 360 × 640 screen at 200% text.
    Future<void> pumpLargeText(WidgetTester tester) async {
      tester.view
        ..physicalSize = const Size(360, 640)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      showing(
        [
          day(
            [
              stop('1', status: TodayStopStatus.done, legKm: 4.2, legMinutes: 6),
              stop(
                '2',
                hour: 10,
                phone: '+48601234567',
                address: 'ul. Polna 3, 37-100 Łańcut',
                legKm: 8.1,
                legMinutes: 12,
              ),
              stop('3', hour: 11, status: TodayStopStatus.noShow, legKm: 11.7, legMinutes: 18),
              stop('4', hour: 12, legKm: 123.4, legMinutes: 185),
            ],
            canOptimise: true,
            routeKm: 147.4,
            savingKm: 22.8,
          ),
          for (var i = 1; i < 7; i++)
            day([stop('x$i')], on: today.add(Duration(days: i)), routeKm: 123.4),
        ],
        overdueUnbooked: 12,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: subject(),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    }

    testWidgets('on Dzień', (tester) async {
      await pumpLargeText(tester);

      // The list builds lazily: scroll to the card and the footer to lay them out.
      final list = find
          .descendant(of: find.byType(ReorderableListView), matching: find.byType(Scrollable))
          .first;
      for (final text in [
        'NASTĘPNA',
        'Dojazd',
        '~123,4 km, ~185 min',
        'Ułóż trasę najkrócej · 22,8 km mniej',
      ]) {
        await tester.scrollUntilVisible(find.text(text), 200, scrollable: list);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('on Tydzień', (tester) async {
      await pumpLargeText(tester);
      await tester.tap(find.text('Tydzień'));
      await tester.pump();
      expect(tester.takeException(), isNull);

      final week = find
          .descendant(of: find.byType(ListView), matching: find.byType(Scrollable))
          .first;
      await tester.scrollUntilVisible(find.text('Klient x6 · Nysa'), 200, scrollable: week);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('a week emptied under mounted chips and cards does not throw', (tester) async {
    final states = StreamController<TodayState>.broadcast();
    addTearDown(states.close);
    final week = TodayState(
      days: [
        busyDay,
        day(const [], on: tomorrow),
      ],
      isLoading: false,
    );
    whenListen(cubit, states.stream, initialState: week);
    await tester.pumpApp(subject());

    for (final view in ['Dzień', 'Tydzień']) {
      states.add(week);
      await tester.pump();
      await tester.tap(find.text(view));
      await tester.pump();
      // What `refreshDay` emits after midnight.
      states.add(const TodayState());
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    }
  });

  group('follows the next state', () {
    final dayAfter = DateTime.utc(2026, 11, 26);
    final first = day([stop('1')]);
    final second = day([stop('2')], on: tomorrow);
    final before = TodayState(
      days: [
        first,
        day(const [], on: tomorrow),
      ],
      isLoading: false,
    );

    testWidgets('on Dzień: the stops, the strip and the banner', (tester) async {
      final states = emitStates(cubit, before);
      await tester.pumpApp(subject());

      states.add(
        TodayState(days: [first, second], selected: 1, overdueUnbooked: 3, isLoading: false),
      );
      await tester.pump();

      expect(find.text('Klient 1'), findsNothing);
      expect(find.text('Klient 2'), findsOneWidget);
      expect(
        tester.widgetList<ChoiceChip>(find.byType(ChoiceChip)).map((chip) => chip.selected),
        [false, true],
      );
      expect(find.text('3 klientów po terminie bez umówionej wizyty ›'), findsOneWidget);

      states.add(
        TodayState(
          days: [
            first,
            second,
            day(const [], on: dayAfter),
          ],
          isLoading: false,
        ),
      );
      await tester.pump();

      expect(find.byType(ChoiceChip), findsNWidgets(3));
    });

    testWidgets('on Tydzień: the cards and their number', (tester) async {
      final states = emitStates(cubit, before);
      await tester.pumpApp(subject());
      await tester.tap(find.text('Tydzień'));
      await tester.pump();

      states.add(TodayState(days: [first, second], isLoading: false));
      await tester.pump();

      expect(find.text('Klient 2 · Nysa'), findsOneWidget);

      states.add(
        TodayState(
          days: [
            first,
            second,
            day([stop('3')], on: dayAfter),
          ],
          isLoading: false,
        ),
      );
      await tester.pump();

      expect(find.text('Klient 3 · Nysa'), findsOneWidget);
    });
  });

  testWidgets('a resume asks the cubit to check the date', (tester) async {
    showing([busyDay]);

    await tester.pumpApp(subject());
    // The listener asserts each step, so go through every state, out and back.
    const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ].forEach(tester.binding.handleAppLifecycleStateChanged);

    verify(() => cubit.refreshDay()).called(1);
  });
}
