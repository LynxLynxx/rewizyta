import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

class MockProfileService() extends Mock implements ProfileService;

void main() {
  final stamp = DateTime.utc(2026);
  final profile = Profile(
    userId: 'u1',
    businessName: 'Kominiarstwo Nowak',
    ownerName: 'Jan Nowak',
    phone: '+48601234567',
    smsTemplate: 'Dzień dobry {imie}',
    reminderOffsetsDays: const [30, 7],
    smsBalance: 0,
    timezone: 'Europe/Warsaw',
    homeLat: 50,
    homeLng: 22,
    workStart: '08:00:00',
    workEnd: '16:00:00',
    slotsPerDay: 8,
    slotMinutes: 60,
    travelSpeedKmh: 40,
    routeMode: RouteMode.nearestNeighbour,
    createdAt: stamp,
    updatedAt: stamp,
  );

  late MockProfileService service;

  SettingsCubit build() => SettingsCubit(service);

  Future<SettingsCubit> loaded() async {
    final cubit = build();
    addTearDown(cubit.close);
    await cubit.init();
    return cubit;
  }

  setUp(() {
    service = MockProfileService();
    when(service.watch).thenAnswer((_) => Stream.value(profile));
  });

  test('starts loading, with nothing to save', () {
    final cubit = build();
    addTearDown(cubit.close);

    expect(cubit.state.isLoading, isTrue);
    expect(cubit.state.canSave, isFalse);
  });

  group('init', () {
    test('fills the form from the profile, the phone and the hours as typed', () async {
      final cubit = await loaded();

      expect(cubit.state.isLoading, isFalse);
      expect(cubit.state.hasProfile, isTrue);
      expect(cubit.state.businessName, 'Kominiarstwo Nowak');
      expect(cubit.state.ownerName, 'Jan Nowak');
      expect(cubit.state.phone, '601 234 567');
      expect(cubit.state.template, 'Dzień dobry {imie}');
      expect(cubit.state.offsets, [30, 7]);
      expect(cubit.state.workStart, '08:00');
      expect(cubit.state.workEnd, '16:00');
      expect(cubit.state.slotsPerDay, '8');
      expect(cubit.state.slotMinutes, '60');
      expect(cubit.state.travelSpeed, '40');
      expect(cubit.state.canSave, isTrue);
    });

    test('a profile without names or phone gives empty fields', () async {
      when(service.watch).thenAnswer(
        (_) => Stream.value(
          profile.copyWith(
            businessName: const Optional.empty(),
            ownerName: const Optional.empty(),
            phone: const Optional.empty(),
          ),
        ),
      );

      final cubit = await loaded();

      expect(cubit.state.businessName, isEmpty);
      expect(cubit.state.phone, isEmpty);
    });

    test('no profile yet leaves nothing to edit', () async {
      when(service.watch).thenAnswer((_) => Stream.value(null));

      final cubit = await loaded();

      expect(cubit.state, const SettingsState(isLoading: false));
      expect(cubit.state.canSave, isFalse);
    });

    test('a failing read stops the loading and goes to the error channel', () async {
      when(service.watch).thenAnswer((_) => Stream.error(Exception('boom')));
      final cubit = build();
      addTearDown(cubit.close);
      final errors = <Object>[];
      final sub = cubit.errorStream.listen(errors.add);
      addTearDown(sub.cancel);

      await cubit.init();
      await Future<void>.delayed(Duration.zero);

      expect(cubit.state, const SettingsState(isLoading: false));
      expect(errors, hasLength(1));
    });
  });

  group('editing', () {
    test('update changes only what it is given and clears the verdict', () async {
      final cubit = await loaded();
      cubit.emit(cubit.state.copyWith(error: const Optional(ProfileValidationError.phoneInvalid)));

      cubit.update(phone: '12', slotMinutes: '45');

      expect(cubit.state.phone, '12');
      expect(cubit.state.slotMinutes, '45');
      expect(cubit.state.businessName, 'Kominiarstwo Nowak');
      expect(cubit.state.error, isNull);
    });

    test('addPlaceholder appends it after a space and bumps the fields version', () async {
      final cubit = await loaded();

      cubit.addPlaceholder('termin');

      expect(cubit.state.template, 'Dzień dobry {imie} {termin}');
      expect(cubit.state.fieldsVersion, 1);
    });

    test('addPlaceholder needs no space on an empty template or after one', () async {
      final cubit = await loaded();

      cubit
        ..update(template: '')
        ..addPlaceholder('imie');
      expect(cubit.state.template, '{imie}');

      cubit
        ..update(template: 'Cześć ')
        ..addPlaceholder('firma');
      expect(cubit.state.template, 'Cześć {firma}');
    });

    test('S450: addPlaceholder does nothing when the template has no room', () async {
      final cubit = await loaded();
      final full = 'a' * Profile.maxTemplateLength;

      cubit
        ..update(template: full)
        ..addPlaceholder('imie');

      expect(cubit.state.template, full);
    });

    test('toggleOffset adds an offset in order and removes one', () async {
      final cubit = await loaded();

      cubit.toggleOffset(14);
      expect(cubit.state.offsets, [30, 14, 7]);

      cubit.toggleOffset(30);
      expect(cubit.state.offsets, [14, 7]);
    });

    test('toggleOffset keeps the last offset', () async {
      final cubit = await loaded();

      cubit
        ..toggleOffset(30)
        ..toggleOffset(7);

      expect(cubit.state.offsets, [7]);
    });

    test('canSave needs a template, numbers and no save in progress', () async {
      final cubit = await loaded();

      cubit.update(template: '  ');
      expect(cubit.state.canSave, isFalse);
      cubit.update(template: 'x', slotsPerDay: 'osiem');
      expect(cubit.state.canSave, isFalse);
      cubit.update(slotsPerDay: '8');
      expect(cubit.state.canSave, isTrue);
      cubit.emit(cubit.state.copyWith(isSaving: true));
      expect(cubit.state.canSave, isFalse);
    });
  });

  void stubSave([Future<Profile> Function()? answer]) {
    when(
      () => service.save(
        businessName: any(named: 'businessName'),
        ownerName: any(named: 'ownerName'),
        phone: any(named: 'phone'),
        smsTemplate: any(named: 'smsTemplate'),
        reminderOffsetsDays: any(named: 'reminderOffsetsDays'),
        workStart: any(named: 'workStart'),
        workEnd: any(named: 'workEnd'),
        slotsPerDay: any(named: 'slotsPerDay'),
        slotMinutes: any(named: 'slotMinutes'),
        travelSpeedKmh: any(named: 'travelSpeedKmh'),
        home: any(named: 'home'),
      ),
    ).thenAnswer((_) => (answer ?? () async => profile)());
  }

  group('save', () {
    test('sends what was typed and signals saved', () async {
      stubSave();
      final cubit = await loaded();
      final signals = <SettingsSignal>[];
      final sub = cubit.signalStream.listen(signals.add);
      addTearDown(sub.cancel);
      cubit.update(workStart: '07:30', travelSpeed: '55');

      await cubit.save();
      await Future<void>.delayed(Duration.zero);

      verify(
        () => service.save(
          businessName: 'Kominiarstwo Nowak',
          ownerName: 'Jan Nowak',
          phone: '601 234 567',
          smsTemplate: 'Dzień dobry {imie}',
          reminderOffsetsDays: [30, 7],
          workStart: '07:30',
          workEnd: '16:00',
          slotsPerDay: 8,
          slotMinutes: 60,
          travelSpeedKmh: 55,
          // Untouched, the loaded home is saved again, never dropped.
          home: (lat: 50.0, lng: 22.0),
        ),
      ).called(1);
      expect(cubit.state.isSaving, isFalse);
      expect(signals, [SettingsSignal.saved]);
    });

    test("does nothing while the form can't be saved", () async {
      stubSave();
      final cubit = await loaded();
      cubit.update(template: ' ');

      await cubit.save();

      verifyNever(
        () => service.save(
          businessName: any(named: 'businessName'),
          ownerName: any(named: 'ownerName'),
          phone: any(named: 'phone'),
          smsTemplate: any(named: 'smsTemplate'),
          reminderOffsetsDays: any(named: 'reminderOffsetsDays'),
          workStart: any(named: 'workStart'),
          workEnd: any(named: 'workEnd'),
          slotsPerDay: any(named: 'slotsPerDay'),
          slotMinutes: any(named: 'slotMinutes'),
          travelSpeedKmh: any(named: 'travelSpeedKmh'),
          home: any(named: 'home'),
        ),
      );
    });

    test("the service's verdict on a field becomes state, not an error", () async {
      stubSave(() => throw const ProfileValidationException(ProfileValidationError.hoursInvalid));
      final cubit = await loaded();
      final errors = <Object>[];
      final sub = cubit.errorStream.listen(errors.add);
      addTearDown(sub.cancel);

      await cubit.save();
      await Future<void>.delayed(Duration.zero);

      expect(cubit.state.error, ProfileValidationError.hoursInvalid);
      expect(cubit.state.isSaving, isFalse);
      expect(errors, isEmpty);

      cubit.update(workEnd: '17:00');
      expect(cubit.state.error, isNull);
    });

    test('any other failure goes to the error channel', () async {
      stubSave(() => throw const ProfileNotFoundException());
      final cubit = await loaded();
      final errors = <Object>[];
      final sub = cubit.errorStream.listen(errors.add);
      addTearDown(sub.cancel);

      await cubit.save();
      await Future<void>.delayed(Duration.zero);

      expect(errors.single, isA<LocalizedProfileNotFoundException>());
      expect(cubit.state.isSaving, isFalse);
    });
  });

  group('home', () {
    test('init loads the home from the profile', () async {
      final cubit = await loaded();

      expect(cubit.state.home, (lat: 50.0, lng: 22.0));
      expect(cubit.state.canLocateHome, isFalse);
    });

    test('locateHome makes the typed address the home and empties the field', () async {
      when(() => service.locateHome('ul. Polna 3, Łańcut')).thenAnswer(
        (_) async => (lat: 50.07, lng: 22.23),
      );
      final cubit = await loaded();
      cubit.update(homeAddress: 'ul. Polna 3, Łańcut');
      expect(cubit.state.canLocateHome, isTrue);

      await cubit.locateHome();

      expect(cubit.state.home, (lat: 50.07, lng: 22.23));
      expect(cubit.state.homeAddress, isEmpty);
      expect(cubit.state.isLocatingHome, isFalse);
      // Only the address field reads its value again; the form keeps its
      // place on the screen.
      expect(cubit.state.homeFieldVersion, 1);
      expect(cubit.state.fieldsVersion, 0);
    });

    group('while the lookup runs', () {
      late Completer<LatLng> lookup;

      setUp(() {
        lookup = Completer<LatLng>();
        when(() => service.locateHome(any())).thenAnswer((_) => lookup.future);
      });

      test('nothing can be saved or looked up again', () async {
        final cubit = await loaded();
        cubit.update(homeAddress: 'ul. Polna 3');

        final running = cubit.locateHome();
        expect(cubit.state.isLocatingHome, isTrue);
        expect(cubit.state.canSave, isFalse);
        expect(cubit.state.canLocateHome, isFalse);
        await cubit.locateHome();

        lookup.complete((lat: 50.07, lng: 22.23));
        await running;
        verify(() => service.locateHome('ul. Polna 3')).called(1);
      });

      test('an address typed meanwhile stays, and the found home is set', () async {
        final cubit = await loaded();
        cubit.update(homeAddress: 'ul. Polna 3');

        final running = cubit.locateHome();
        cubit.update(homeAddress: 'ul. Polna 5');
        lookup.complete((lat: 50.07, lng: 22.23));
        await running;

        expect(cubit.state.home, (lat: 50.07, lng: 22.23));
        expect(cubit.state.homeAddress, 'ul. Polna 5');
        expect(cubit.state.homeFieldVersion, 0);
      });

      test('a not-found answer stays off an address typed meanwhile', () async {
        final cubit = await loaded();
        cubit.update(homeAddress: 'ul. Polna 3');

        final running = cubit.locateHome();
        cubit.update(homeAddress: 'ul. Polna 3, Łańcut');
        lookup.completeError(
          const ProfileValidationException(ProfileValidationError.homeNotFound),
        );
        await running;

        expect(cubit.state.error, isNull);
        expect(cubit.state.isLocatingHome, isFalse);
        expect(cubit.state.homeAddress, 'ul. Polna 3, Łańcut');
      });

      test('clearHome waits for it, so the found home is not undone unseen', () async {
        final cubit = await loaded();
        cubit.update(homeAddress: 'ul. Polna 3');

        final running = cubit.locateHome();
        cubit.clearHome();
        expect(cubit.state.home, (lat: 50.0, lng: 22.0));
        lookup.complete((lat: 50.07, lng: 22.23));
        await running;

        expect(cubit.state.home, (lat: 50.07, lng: 22.23));
      });
    });

    test('no lookup starts while a save runs', () async {
      final saving = Completer<Profile>();
      stubSave(() => saving.future);
      final cubit = await loaded();

      final save = cubit.save();
      cubit.update(homeAddress: 'ul. Polna 3');
      expect(cubit.state.canLocateHome, isFalse);
      await cubit.locateHome();
      saving.complete(profile);
      await save;

      verifyNever(() => service.locateHome(any()));
    });

    test("an address not found is the field's verdict and keeps the home", () async {
      when(
        () => service.locateHome(any()),
      ).thenThrow(const ProfileValidationException(ProfileValidationError.homeNotFound));
      final cubit = await loaded();
      cubit.update(homeAddress: 'Nigdzie');

      await cubit.locateHome();

      expect(cubit.state.error, ProfileValidationError.homeNotFound);
      expect(cubit.state.home, (lat: 50.0, lng: 22.0));
      expect(cubit.state.homeAddress, 'Nigdzie');
    });

    test('an unavailable geocoder goes to the error channel', () async {
      when(() => service.locateHome(any())).thenThrow(const GeocoderUnavailableException());
      final cubit = await loaded();
      final errors = <Object>[];
      final sub = cubit.errorStream.listen(errors.add);
      addTearDown(sub.cancel);
      cubit.update(homeAddress: 'ul. Polna 3');

      await cubit.locateHome();
      await Future<void>.delayed(Duration.zero);

      expect(errors.single, isA<LocalizedGeocoderUnavailableException>());
      expect(cubit.state.isLocatingHome, isFalse);
    });

    test('locateHome does nothing without an address', () async {
      final cubit = await loaded();

      await cubit.locateHome();

      verifyNever(() => service.locateHome(any()));
    });

    test('clearHome drops the home, so the save clears it', () async {
      stubSave();
      final cubit = await loaded();

      cubit.clearHome();
      await cubit.save();

      expect(cubit.state.home, isNull);
      verify(
        () => service.save(
          home: null,
          businessName: any(named: 'businessName'),
          ownerName: any(named: 'ownerName'),
          phone: any(named: 'phone'),
          smsTemplate: any(named: 'smsTemplate'),
          reminderOffsetsDays: any(named: 'reminderOffsetsDays'),
          workStart: any(named: 'workStart'),
          workEnd: any(named: 'workEnd'),
          slotsPerDay: any(named: 'slotsPerDay'),
          slotMinutes: any(named: 'slotMinutes'),
          travelSpeedKmh: any(named: 'travelSpeedKmh'),
        ),
      ).called(1);
    });

    test('a located home is what the save writes', () async {
      stubSave();
      when(() => service.locateHome(any())).thenAnswer((_) async => (lat: 50.07, lng: 22.23));
      final cubit = await loaded();
      cubit.update(homeAddress: 'ul. Polna 3');

      await cubit.locateHome();
      await cubit.save();

      verify(
        () => service.save(
          home: (lat: 50.07, lng: 22.23),
          businessName: any(named: 'businessName'),
          ownerName: any(named: 'ownerName'),
          phone: any(named: 'phone'),
          smsTemplate: any(named: 'smsTemplate'),
          reminderOffsetsDays: any(named: 'reminderOffsetsDays'),
          workStart: any(named: 'workStart'),
          workEnd: any(named: 'workEnd'),
          slotsPerDay: any(named: 'slotsPerDay'),
          slotMinutes: any(named: 'slotMinutes'),
          travelSpeedKmh: any(named: 'travelSpeedKmh'),
        ),
      ).called(1);
    });

    test('a typed address never located blocks the save with a verdict', () async {
      stubSave();
      final cubit = await loaded();
      cubit.update(homeAddress: 'ul. Polna 3');

      await cubit.save();

      expect(cubit.state.error, ProfileValidationError.homePending);
      verifyNever(
        () => service.save(
          businessName: any(named: 'businessName'),
          ownerName: any(named: 'ownerName'),
          phone: any(named: 'phone'),
          smsTemplate: any(named: 'smsTemplate'),
          reminderOffsetsDays: any(named: 'reminderOffsetsDays'),
          workStart: any(named: 'workStart'),
          workEnd: any(named: 'workEnd'),
          slotsPerDay: any(named: 'slotsPerDay'),
          slotMinutes: any(named: 'slotMinutes'),
          travelSpeedKmh: any(named: 'travelSpeedKmh'),
          home: any(named: 'home'),
        ),
      );
    });
  });
}
