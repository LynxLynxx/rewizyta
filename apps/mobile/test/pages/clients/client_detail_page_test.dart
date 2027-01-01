import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/app/app.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/pages/booking/booking_sheet.dart';
import 'package:rewizyta/pages/clients/client_detail_page.dart';
import 'package:rewizyta/pages/clients/widgets/client_reminder_card.dart';
import 'package:rewizyta/pages/directions/directions_sheet.dart';
import 'package:rewizyta/pages/sms/sms_sheet.dart';
import 'package:rewizyta/pages/visits/visit_sheet.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import '../../helpers/fake_url_launcher.dart';
import '../../helpers/idle_account_cubit.dart';
import '../../helpers/pump_app.dart';

class MockClientDetailCubit() extends MockCubit<ClientDetailState> implements ClientDetailCubit;

class MockVisitFormCubit() extends MockCubit<VisitFormState> implements VisitFormCubit;

class MockBookingCubit() extends MockCubit<BookingState> implements BookingCubit;

/// Registers into the get_it instance that `Dependencies` resolves from;
/// `register*` is protected to subclasses.
class _TestDependencies() extends DependencyProvider {
  void factory<T extends Object>(T Function() create) => registerFactory<T>(create);
}

const _withPhone = ClientDetailState(
  client: ClientDetailViewModel(
    id: 'c1',
    name: 'Jan',
    phone: '+48601234567',
    phoneLabel: '601 234 567',
    addressLabel: null,
    note: null,
  ),
);

void main() {
  late MockClientDetailCubit cubit;
  late FakeUrlLauncher launcher;

  setUp(() {
    launcher = FakeUrlLauncher();
    UrlLauncherPlatform.instance = launcher;
    cubit = MockClientDetailCubit();
    when(() => cubit.errorStream).thenAnswer((_) => const Stream.empty());
    when(() => cubit.signalStream).thenAnswer((_) => const Stream.empty());
  });

  Widget subject() => MultiBlocProvider(
    providers: [
      BlocProvider<ClientDetailCubit>.value(value: cubit),
      BlocProvider<AccountCubit>.value(value: idleAccountCubit()),
    ],
    child: const ClientDetailView(),
  );

  testWidgets('the deleted signal closes the card with true', (tester) async {
    final signals = StreamController<ClientDetailSignal>.broadcast();
    addTearDown(signals.close);
    when(() => cubit.state).thenReturn(_withPhone);
    when(() => cubit.signalStream).thenAnswer((_) => signals.stream);
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (context, state) => const Scaffold()),
        GoRoute(
          path: '/under',
          builder: (context, state) => const Scaffold(body: Text('under')),
        ),
        GoRoute(path: '/page', builder: (context, state) => subject()),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(App(router: router, connection: connectionCubit()));
    unawaited(router.push('/under'));
    await tester.pumpAndSettle();
    final popped = router.push<bool>('/page');
    await tester.pumpAndSettle();

    signals.add(ClientDetailSignal.deleted);
    await tester.pumpAndSettle();

    expect(find.text('under'), findsOneWidget);
    expect(await popped, isTrue);
  });

  testWidgets('a delete ending while the page closes leaves the one under it', (tester) async {
    final signals = StreamController<ClientDetailSignal>.broadcast();
    addTearDown(signals.close);
    when(() => cubit.state).thenReturn(_withPhone);
    when(() => cubit.signalStream).thenAnswer((_) => signals.stream);
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (context, state) => const Scaffold()),
        GoRoute(
          path: '/under',
          builder: (context, state) => const Scaffold(body: Text('under')),
        ),
        GoRoute(path: '/page', builder: (context, state) => subject()),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(App(router: router, connection: connectionCubit()));
    unawaited(router.push('/under'));
    await tester.pumpAndSettle();
    final popped = router.push<bool>('/page');
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(ClientDetailView), findsOneWidget);
    signals.add(ClientDetailSignal.deleted);
    await tester.pumpAndSettle();

    expect(find.byType(ClientDetailView), findsNothing);
    expect(find.text('under'), findsOneWidget);
    expect(await popped, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows a spinner until the client loads', (tester) async {
    when(() => cubit.state).thenReturn(const ClientDetailState());

    await tester.pumpApp(subject());

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Edytuj'), findsNothing);
    expect(find.text('Zapisz wizytę'), findsNothing);
  });

  testWidgets('renders the name, address, phone and note', (tester) async {
    when(() => cubit.state).thenReturn(
      const ClientDetailState(
        client: ClientDetailViewModel(
          id: 'c1',
          name: 'Jan Kowalski',
          phone: '+48601234567',
          phoneLabel: '601 234 567',
          addressLabel: 'ul. Leśna 12, Nysa',
          note: 'Pies na podwórku',
        ),
      ),
    );

    await tester.pumpApp(subject());

    expect(find.text('Jan Kowalski'), findsOneWidget);
    expect(find.text('ul. Leśna 12, Nysa'), findsOneWidget);
    expect(find.text('601 234 567'), findsOneWidget);
    expect(find.text('NOTATKA'), findsOneWidget);
    expect(find.text('Pies na podwórku'), findsOneWidget);
    expect(find.text('Edytuj'), findsOneWidget);
  });

  for (final enabled in [true, false]) {
    testWidgets('S466: with reminders on: $enabled, says when they are off', (tester) async {
      when(() => cubit.state).thenReturn(
        ClientDetailState(
          client: ClientDetailViewModel(
            id: 'c1',
            name: 'Jan',
            phone: '+48601234567',
            phoneLabel: '601 234 567',
            addressLabel: null,
            note: null,
            remindersEnabled: enabled,
          ),
        ),
      );

      await tester.pumpApp(subject());

      final l10n = tester.element(find.byType(ClientDetailView)).l10n;
      expect(find.text(l10n.clientRemindersOff), enabled ? findsNothing : findsOneWidget);
      final sms = find.ancestor(
        of: find.text(l10n.clientSms),
        matching: find.bySubtype<OutlinedButton>(),
      );
      expect(tester.widget<OutlinedButton>(sms).onPressed, isNotNull);
    });
  }

  testWidgets('says when there is no address and hides an empty note', (tester) async {
    when(() => cubit.state).thenReturn(
      const ClientDetailState(
        client: ClientDetailViewModel(
          id: 'c1',
          name: 'Jan',
          phone: null,
          phoneLabel: null,
          addressLabel: null,
          note: null,
        ),
      ),
    );

    await tester.pumpApp(subject());

    expect(find.text('Brak adresu'), findsOneWidget);
    expect(find.text('NOTATKA'), findsNothing);
    expect(find.text('Zadzwoń'), findsNothing);
    expect(find.text('SMS'), findsNothing);
  });

  testWidgets('Dojazd opens the sheet with the address, also without a phone', (tester) async {
    when(() => cubit.state).thenReturn(
      const ClientDetailState(
        client: ClientDetailViewModel(
          id: 'c1',
          name: 'Jan',
          phone: null,
          phoneLabel: null,
          addressLabel: 'ul. Polna 3, 37-100 Łańcut',
          note: null,
        ),
      ),
    );

    await tester.pumpApp(subject());
    expect(find.text('Zadzwoń'), findsNothing);
    await tester.tap(find.text('Dojazd'));
    await tester.pumpAndSettle();

    expect(find.byType(DirectionsSheet), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(DirectionsSheet),
        matching: find.text('ul. Polna 3, 37-100 Łańcut'),
      ),
      findsOneWidget,
    );
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('Zadzwoń, SMS and Dojazd fit a phone at ${scale}x text', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(360, 640)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      when(() => cubit.state).thenReturn(
        const ClientDetailState(
          client: ClientDetailViewModel(
            id: 'c1',
            name: 'Jan',
            phone: '+48601234567',
            phoneLabel: '601 234 567',
            addressLabel: 'ul. Polna 3, 37-100 Łańcut',
            note: null,
          ),
        ),
      );

      await tester.pumpApp(
        MediaQuery(
          data: MediaQueryData(size: const Size(360, 640), textScaler: TextScaler.linear(scale)),
          child: subject(),
        ),
      );

      expect(tester.takeException(), isNull);
      if (scale == 1) {
        // A label that wraps would make its button taller than the others.
        final heights = {
          for (final label in ['Zadzwoń', 'SMS', 'Dojazd', 'Umów termin'])
            tester.getSize(find.widgetWithText(OutlinedButton, label)).height,
        };
        expect(heights, hasLength(1));
      }
    });
  }

  testWidgets('has no Dojazd without an address', (tester) async {
    when(() => cubit.state).thenReturn(_withPhone);

    await tester.pumpApp(subject());

    expect(find.text('Zadzwoń'), findsOneWidget);
    expect(find.text('Dojazd'), findsNothing);
  });

  testWidgets('Zadzwoń hands the number to the phone app', (tester) async {
    when(() => cubit.state).thenReturn(_withPhone);

    await tester.pumpApp(subject());
    await tester.tap(find.text('Zadzwoń'));
    await tester.pump();

    expect(launcher.launched, ['tel:+48601234567']);
  });

  testWidgets('SMS opens the sheet with the template filled for the client', (tester) async {
    when(() => cubit.state).thenReturn(
      const ClientDetailState(
        client: ClientDetailViewModel(
          id: 'c1',
          name: 'Jan',
          phone: '+48601234567',
          phoneLabel: '601 234 567',
          addressLabel: null,
          note: null,
          sms: ClientSmsViewModel(template: 'Dzień dobry {imie}', clientName: 'Jan'),
        ),
      ),
    );

    await tester.pumpApp(subject());
    await tester.tap(find.text('SMS'));
    await tester.pumpAndSettle();

    expect(find.byType(SmsSheet), findsOneWidget);
    expect(find.text('Dzień dobry Jan'), findsOneWidget);
    expect(launcher.launched, isEmpty);
  });

  testWidgets('Zapisz wizytę is pinned below the card', (tester) async {
    when(() => cubit.state).thenReturn(_withPhone);

    await tester.pumpApp(subject());

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(
      find.descendant(
        of: find.byWidget(scaffold.bottomNavigationBar!),
        matching: find.text('Zapisz wizytę'),
      ),
      findsOneWidget,
    );
  });

  group('booking', () {
    final booked = ClientDetailState(
      client: ClientDetailViewModel(
        id: 'c1',
        name: 'Jan',
        phone: '+48601234567',
        phoneLabel: '601 234 567',
        addressLabel: null,
        note: null,
        bookingAt: DateTime(2026, 9, 29, 9, 30).toUtc(),
      ),
    );

    testWidgets('Umów termin when nothing is booked, and no tag', (tester) async {
      when(() => cubit.state).thenReturn(_withPhone);

      await tester.pumpApp(subject());

      expect(find.text('Umów termin'), findsOneWidget);
      expect(find.text('Zmień termin'), findsNothing);
      expect(find.textContaining('umówiony'), findsNothing);
    });

    testWidgets('an open booking shows as a tag and turns the button into Zmień termin', (
      tester,
    ) async {
      when(() => cubit.state).thenReturn(booked);

      await tester.pumpApp(subject());

      expect(find.text('umówiony wt 29.09, 09:30'), findsOneWidget);
      expect(find.text('Zmień termin'), findsOneWidget);
      expect(find.text('Umów termin'), findsNothing);
    });

    testWidgets('the button opens the booking sheet for the client', (tester) async {
      final bookingCubit = MockBookingCubit();
      when(() => bookingCubit.state).thenReturn(const BookingState());
      when(() => bookingCubit.errorStream).thenAnswer((_) => const Stream.empty());
      when(() => bookingCubit.signalStream).thenAnswer((_) => const Stream.empty());
      when(() => bookingCubit.init('c1')).thenReturn(null);
      _TestDependencies().factory<BookingCubit>(() => bookingCubit);
      addTearDown(() => Dependencies.instance.reset);
      when(() => cubit.state).thenReturn(_withPhone);

      await tester.pumpApp(subject());
      await tester.tap(find.text('Umów termin'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.byType(BookingSheetView), findsOneWidget);
      verify(() => bookingCubit.init('c1')).called(1);
    });
  });

  testWidgets('says so when no app can take the call', (tester) async {
    when(() => cubit.state).thenReturn(_withPhone);
    launcher.fails = true;

    await tester.pumpApp(subject());
    await tester.tap(find.text('Zadzwoń'));
    await tester.pump();

    expect(find.text('Nie udało się otworzyć aplikacji telefonu.'), findsOneWidget);
  });

  testWidgets('Usuń klienta deletes through the cubit', (tester) async {
    when(() => cubit.state).thenReturn(
      const ClientDetailState(
        client: ClientDetailViewModel(
          id: 'c1',
          name: 'Jan',
          phone: null,
          phoneLabel: null,
          addressLabel: null,
          note: null,
        ),
      ),
    );
    when(cubit.deleteClient).thenAnswer((_) async {});

    await tester.pumpApp(subject());
    await tester.ensureVisible(find.text('Usuń klienta'));
    await tester.tap(find.text('Usuń klienta'));

    verify(cubit.deleteClient).called(1);
  });

  testWidgets('shows the status and each piece of equipment', (tester) async {
    when(() => cubit.state).thenReturn(
      const ClientDetailState(
        client: ClientDetailViewModel(
          id: 'c1',
          name: 'Jan',
          phone: null,
          phoneLabel: null,
          addressLabel: null,
          note: null,
          status: DueStatusViewModel(kind: DueStatusKind.overdue, count: 2),
          equipment: [
            ClientEquipmentViewModel(
              id: 'e1',
              status: DueStatusViewModel(kind: DueStatusKind.overdue, count: 2),
              serviceType: ServiceTypeViewModel(id: 's1', name: 'Komin', cycleMonths: 12),
              label: 'Kuchnia',
              lastVisitLabel: '02.11.2025',
              nextDueLabel: '02.11.2026',
            ),
            ClientEquipmentViewModel(
              id: 'e2',
              status: DueStatusViewModel(kind: DueStatusKind.none),
              serviceType: ServiceTypeViewModel(id: 's2', name: 'Kocioł', cycleMonths: 12),
            ),
          ],
        ),
      ),
    );

    await tester.pumpApp(subject());

    expect(find.text('URZĄDZENIA'), findsOneWidget);
    expect(find.text('Komin'), findsOneWidget);
    expect(find.text('Kuchnia'), findsOneWidget);
    expect(find.text('02.11.2025'), findsOneWidget);
    expect(find.text('02.11.2026'), findsOneWidget);
    expect(find.text('Kocioł'), findsOneWidget);
    expect(find.text('po terminie 2 dni'), findsNWidgets(2));
    expect(find.text('bez terminu'), findsOneWidget);
  });

  testWidgets('hides the section for a client with no equipment', (tester) async {
    when(() => cubit.state).thenReturn(
      const ClientDetailState(
        client: ClientDetailViewModel(
          id: 'c1',
          name: 'Jan',
          phone: null,
          phoneLabel: null,
          addressLabel: null,
          note: null,
        ),
      ),
    );

    await tester.pumpApp(subject());

    expect(find.text('URZĄDZENIA'), findsNothing);
  });

  group('history', () {
    const komin = ClientEquipmentViewModel(
      id: 'e1',
      status: DueStatusViewModel(kind: DueStatusKind.later),
      serviceType: ServiceTypeViewModel(id: 's1', name: 'Komin', cycleMonths: 12),
      label: 'Kuchnia',
    );
    const withHistory = ClientDetailState(
      client: ClientDetailViewModel(
        id: 'c1',
        name: 'Jan',
        phone: null,
        phoneLabel: null,
        addressLabel: null,
        note: null,
        history: [
          ClientVisitViewModel(
            id: 'v1',
            dateLabel: '02.10.2026',
            work: [komin],
            priceLabel: '180,50',
            note: 'Sadza w kominie',
          ),
          ClientReminderViewModel(id: 'r1', dateLabel: '01.10.2026', status: SmsStatus.delivered),
          ClientReminderViewModel(
            id: 'r0',
            dateLabel: '01.09.2026',
            status: SmsStatus.failed,
            failure: SmsFailure.undelivered,
          ),
          ClientVisitViewModel(id: 'v0', dateLabel: '03.03.2025'),
        ],
      ),
    );

    final l10n = lookupAppLocalizations(const Locale('pl'));

    /// Tall enough for the lazy list to build every row.
    void tall(WidgetTester tester, {double width = 800}) {
      tester.view
        ..physicalSize = Size(width, 2000)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    ClientDetailState stateWith(List<ClientHistoryEntry> history, {bool failed = false}) =>
        ClientDetailState(
          client: ClientDetailViewModel(
            id: 'c1',
            name: 'Jan',
            phone: null,
            phoneLabel: null,
            addressLabel: null,
            note: null,
            history: history,
            remindersFailed: failed,
          ),
        );

    Finder inReminder(String text) =>
        find.descendant(of: find.byType(ClientReminderCard), matching: find.text(text));

    testWidgets('S253: shows a delivered and a failed reminder between the visits', (tester) async {
      tall(tester);
      when(() => cubit.state).thenReturn(withHistory);

      await tester.pumpApp(subject());

      double top(String date) => tester.getTopLeft(find.text(date)).dy;
      final tops = [
        for (final d in ['02.10.2026', '01.10.2026', '01.09.2026', '03.03.2025']) top(d),
      ];
      expect(tops, [...tops]..sort());
      expect(find.byType(ClientReminderCard), findsNWidgets(2));
      // The status tag says it is an SMS; no separate label.
      expect(inReminder(l10n.clientSms), findsNothing);
      expect(inReminder(l10n.smsStatusDelivered), findsOneWidget);
      expect(inReminder(l10n.smsStatusFailed), findsOneWidget);
      expect(inReminder(l10n.smsFailedUndelivered), findsOneWidget);
      expect(find.byKey(const ValueKey('r1')), findsOneWidget);
      // One item for a screen reader, and not a button.
      expect(
        tester.getSemantics(inReminder(l10n.smsStatusFailed)),
        isSemantics(
          label: '01.09.2026\n${l10n.smsStatusFailed}\n${l10n.smsFailedUndelivered}',
          hasTapAction: false,
        ),
      );
    });

    testWidgets('S253: a reminder fits a narrow phone at large text', (tester) async {
      tall(tester, width: 320);
      when(() => cubit.state).thenReturn(
        stateWith(const [
          ClientReminderViewModel(id: 'r', dateLabel: '01.10.2026', status: SmsStatus.waiting),
        ]),
      );

      await tester.pumpApp(
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: subject(),
        ),
      );

      expect(find.byType(ClientReminderCard), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('S253: only reminders and no visit is not an empty history', (tester) async {
      when(() => cubit.state).thenReturn(
        stateWith(const [
          ClientReminderViewModel(id: 'r', dateLabel: '01.10.2026', status: SmsStatus.sent),
        ]),
      );

      await tester.pumpApp(subject());

      expect(inReminder(l10n.smsStatusSent), findsOneWidget);
      expect(find.text(l10n.clientHistoryEmpty), findsNothing);
      expect(find.text(l10n.listLoadFailed), findsNothing);
    });

    testWidgets('S253: a failed read says so instead of an empty history', (tester) async {
      when(() => cubit.state).thenReturn(stateWith(const [], failed: true));

      await tester.pumpApp(subject());

      expect(find.text(l10n.listLoadFailed), findsOneWidget);
      expect(find.text(l10n.clientHistoryEmpty), findsNothing);
    });

    testWidgets('S253: a failed read keeps the visits', (tester) async {
      when(() => cubit.state).thenReturn(
        stateWith(const [ClientVisitViewModel(id: 'v', dateLabel: '02.10.2026')], failed: true),
      );

      await tester.pumpApp(subject());

      expect(find.text(l10n.listLoadFailed), findsOneWidget);
      expect(find.text('02.10.2026'), findsOneWidget);
    });

    testWidgets('lists each visit with its work, price and note', (tester) async {
      tall(tester);
      when(() => cubit.state).thenReturn(withHistory);

      await tester.pumpApp(subject());

      expect(find.text('HISTORIA'), findsOneWidget);
      expect(find.text('02.10.2026'), findsOneWidget);
      expect(find.text('180,50 zł'), findsOneWidget);
      expect(find.text('Komin · Kuchnia'), findsOneWidget);
      expect(find.text('Sadza w kominie'), findsOneWidget);
      expect(find.text('03.03.2025'), findsOneWidget);
    });

    testWidgets('says how to start an empty history', (tester) async {
      when(() => cubit.state).thenReturn(_withPhone);

      await tester.pumpApp(subject());

      expect(find.textContaining('Nie ma jeszcze wizyt.'), findsOneWidget);
    });

    group('S253: a tap opens the visit on the sheet', () {
      late MockVisitFormCubit visitCubit;
      late StreamController<VisitFormSignal> visitSignals;

      setUp(() {
        visitCubit = MockVisitFormCubit();
        visitSignals = StreamController<VisitFormSignal>.broadcast();
        when(() => visitCubit.state).thenReturn(
          const VisitFormState(isLoading: false, isEditing: true, date: '02.10.2026'),
        );
        when(() => visitCubit.errorStream).thenAnswer((_) => const Stream.empty());
        when(() => visitCubit.signalStream).thenAnswer((_) => visitSignals.stream);
        when(
          () => visitCubit.init('c1', visitId: 'v1'),
        ).thenAnswer((_) async {});
        _TestDependencies().factory<VisitFormCubit>(() => visitCubit);
      });

      tearDown(() async {
        await visitSignals.close();
        await Dependencies.instance.reset;
      });

      for (final (isOffline, toast) in [
        (false, 'Usunięto wizytę.'),
        (true, 'Usunięto wizytę. Wyślemy, gdy wróci zasięg.'),
      ]) {
        testWidgets('and a delete there offers the undo (offline: $isOffline)', (tester) async {
          when(() => cubit.state).thenReturn(withHistory);
          when(() => cubit.restoreVisit('v1')).thenAnswer((_) async {});

          await tester.pumpApp(
            subject(),
            connection: connectionCubit(
              AppConnectionState(
                banner: isOffline ? ConnectionBanner.offline : ConnectionBanner.none,
              ),
            ),
          );
          await tester.tap(find.text('02.10.2026'));
          await tester.pumpAndSettle();

          expect(find.byType(VisitSheetView), findsOneWidget);
          verify(() => visitCubit.init('c1', visitId: 'v1')).called(1);

          visitSignals.add(VisitFormSignal.deleted);
          await tester.pumpAndSettle();

          expect(find.byType(VisitSheetView), findsNothing);
          expect(find.text(toast), findsOneWidget);
          await tester.tap(find.text('Cofnij'));
          verify(() => cubit.restoreVisit('v1')).called(1);
        });
      }
    });
  });
}
