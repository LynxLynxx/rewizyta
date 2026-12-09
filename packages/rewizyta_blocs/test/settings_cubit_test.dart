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

  group('save', () {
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
        ),
      ).thenAnswer((_) => (answer ?? () async => profile)());
    }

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
          smsTemplate: any(named: 'smsTemplate'),
          reminderOffsetsDays: any(named: 'reminderOffsetsDays'),
          workStart: any(named: 'workStart'),
          workEnd: any(named: 'workEnd'),
          slotsPerDay: any(named: 'slotsPerDay'),
          slotMinutes: any(named: 'slotMinutes'),
          travelSpeedKmh: any(named: 'travelSpeedKmh'),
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
}
