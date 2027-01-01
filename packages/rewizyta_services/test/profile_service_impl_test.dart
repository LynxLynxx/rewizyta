import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:test/test.dart';

import 'helpers/mocks.dart';

void main() {
  final pulled = DateTime.utc(2026, 9, 28, 10);
  final now = DateTime.utc(2026, 12, 9, 10);
  late MockProfilesRepository repository;
  late MockGeocodingService geocoding;
  late ProfileServiceImpl service;

  final profile = Profile(
    userId: 'u1',
    smsTemplate: 'Dzień dobry {imie}',
    reminderOffsetsDays: const [30, 7],
    smsBalance: 12,
    smsSenderName: 'KOMINIARZ',
    timezone: 'Europe/Warsaw',
    homeLat: 52.23,
    homeLng: 21.01,
    workStart: '08:00:00',
    workEnd: '16:00:00',
    slotsPerDay: 8,
    slotMinutes: 60,
    travelSpeedKmh: 40,
    routeMode: RouteMode.nearestNeighbour,
    createdAt: pulled,
    updatedAt: pulled,
  );

  setUpAll(() => registerFallbackValue(profile));

  setUp(() {
    repository = MockProfilesRepository();
    geocoding = MockGeocodingService();
    service = ProfileServiceImpl(repository, geocoding, now: () => now);
    when(repository.watch).thenAnswer((_) => Stream.value(profile));
    when(() => repository.upsert(any())).thenAnswer((_) async {});
  });

  Future<Profile> save({
    String? businessName = 'Kominiarstwo Nowak',
    String? ownerName = 'Jan Nowak',
    String? phone = '601 234 567',
    String smsTemplate = 'Dzień dobry {imie}, {usluga} – {termin}. {firma}',
    List<int> offsets = const [7, 30],
    String workStart = '07:30',
    String workEnd = '15:00',
    int slotsPerDay = 6,
    int slotMinutes = 45,
    int travelSpeedKmh = 50,
    LatLng? home = (lat: 52.23, lng: 21.01),
  }) => service.save(
    businessName: businessName,
    ownerName: ownerName,
    phone: phone,
    smsTemplate: smsTemplate,
    reminderOffsetsDays: offsets,
    workStart: workStart,
    workEnd: workEnd,
    slotsPerDay: slotsPerDay,
    slotMinutes: slotMinutes,
    travelSpeedKmh: travelSpeedKmh,
    home: home,
  );

  Matcher invalid(ProfileValidationError error) => throwsA(
    isA<ProfileValidationException>().having((e) => e.error, 'error', error),
  );

  test('watch passes the repository through', () async {
    expect(await service.watch().first, profile);
  });

  group('locateHome', () {
    test('returns where the trimmed address is', () async {
      when(() => geocoding.locate('ul. Polna 3, Łańcut')).thenAnswer(
        (_) async => (lat: 50.07, lng: 22.23),
      );

      expect(await service.locateHome('  ul. Polna 3, Łańcut '), (lat: 50.07, lng: 22.23));
      verifyNever(() => repository.upsert(any()));
    });

    test('an address with no match, or one abroad, is not found', () async {
      when(() => geocoding.locate('Nigdzie')).thenAnswer((_) async => null);
      when(() => geocoding.locate('Paris')).thenAnswer((_) async => (lat: 48.86, lng: 2.35));

      await expectLater(
        service.locateHome('Nigdzie'),
        invalid(ProfileValidationError.homeNotFound),
      );
      await expectLater(service.locateHome('Paris'), invalid(ProfileValidationError.homeNotFound));
    });

    test('a blank address is not found and never reaches the geocoder', () async {
      await expectLater(service.locateHome('  '), invalid(ProfileValidationError.homeNotFound));
      verifyZeroInteractions(geocoding);
    });

    test('an unavailable geocoder passes through', () async {
      when(() => geocoding.locate(any())).thenThrow(const GeocoderUnavailableException());

      await expectLater(
        service.locateHome('ul. Polna 3'),
        throwsA(isA<GeocoderUnavailableException>()),
      );
    });
  });

  group('setRemindersEnabled', () {
    late Profile stored;

    setUp(() {
      stored = profile;
      when(repository.watch).thenAnswer((_) => Stream.value(stored));
      when(() => repository.upsert(any())).thenAnswer((invocation) async {
        stored = invocation.positionalArguments.single as Profile;
      });
    });

    test('S46: switches off once, and save keeps it off', () async {
      await service.setRemindersEnabled(enabled: false);

      expect(
        verify(() => repository.upsert(captureAny())).captured.single,
        profile.copyWith(remindersEnabled: false, updatedAt: now),
      );

      await service.setRemindersEnabled(enabled: false);
      verifyNever(() => repository.upsert(any()));

      expect((await save()).remindersEnabled, isFalse);
    });

    test('switches back on', () async {
      stored = profile.copyWith(remindersEnabled: false);

      await service.setRemindersEnabled(enabled: true);

      expect(stored, profile.copyWith(updatedAt: now));
    });

    test('switches a profile that save would reject', () async {
      stored = profile.copyWith(smsTemplate: '', reminderOffsetsDays: const []);

      await service.setRemindersEnabled(enabled: false);

      expect(stored.remindersEnabled, isFalse);
    });

    test('stamps just after a row that is not behind this clock', () async {
      for (final ahead in [now, now.add(const Duration(hours: 1))]) {
        stored = profile.copyWith(updatedAt: ahead);

        await service.setRemindersEnabled(enabled: false);

        expect(stored.updatedAt, ahead.add(const Duration(milliseconds: 1)));
      }
    });

    test('S47: throws for an unknown profile and writes nothing', () async {
      when(repository.watch).thenAnswer((_) => Stream.value(null));

      await expectLater(
        service.setRemindersEnabled(enabled: false),
        throwsA(isA<ProfileNotFoundException>()),
      );
      verifyNever(() => repository.upsert(any()));
    });
  });

  group('save', () {
    test('writes the settings, leaving what the server owns as pulled', () async {
      final saved = await save();

      expect(saved.businessName, 'Kominiarstwo Nowak');
      expect(saved.ownerName, 'Jan Nowak');
      expect(saved.phone, '+48601234567');
      expect(saved.smsTemplate, 'Dzień dobry {imie}, {usluga} – {termin}. {firma}');
      expect(saved.reminderOffsetsDays, [30, 7]);
      expect(saved.workStart, '07:30:00');
      expect(saved.workEnd, '15:00:00');
      expect(saved.slotsPerDay, 6);
      expect(saved.slotMinutes, 45);
      expect(saved.travelSpeedKmh, 50);
      expect(saved.updatedAt, now);
      expect(saved.smsBalance, 12);
      expect(saved.smsSenderName, 'KOMINIARZ');
      expect(saved.homeLat, 52.23);
      expect(saved.homeLng, 21.01);
      expect(verify(() => repository.upsert(captureAny())).captured.single, saved);
    });

    test('stamps past a profile that is ahead of the clock', () async {
      final ahead = now.add(const Duration(hours: 1));
      when(repository.watch).thenAnswer((_) => Stream.value(profile.copyWith(updatedAt: ahead)));

      final saved = await save();

      expect(saved.updatedAt, ahead.add(const Duration(milliseconds: 1)));
    });

    test('writes a new home, and null clears it', () async {
      final moved = await save(home: (lat: 50.0, lng: 22.0));
      expect((moved.homeLat, moved.homeLng), (50.0, 22.0));

      final cleared = await save(home: null);
      expect((cleared.homeLat, cleared.homeLng), (null, null));
    });

    test('blank names and phone clear them', () async {
      final saved = await save(businessName: '  ', ownerName: null, phone: ' ');

      expect(saved.businessName, isNull);
      expect(saved.ownerName, isNull);
      expect(saved.phone, isNull);
    });

    test('trims the template and deduplicates the offsets', () async {
      final saved = await save(smsTemplate: '  Cześć {imie}  ', offsets: [7, 14, 7, 30]);

      expect(saved.smsTemplate, 'Cześć {imie}');
      expect(saved.reminderOffsetsDays, [30, 14, 7]);
    });

    test('pads a one-digit hour', () async {
      final saved = await save(workStart: '7:05');

      expect(saved.workStart, '07:05:00');
    });

    test('throws for an unknown profile', () async {
      when(repository.watch).thenAnswer((_) => Stream.value(null));

      await expectLater(save(), throwsA(isA<ProfileNotFoundException>()));
      verifyNever(() => repository.upsert(any()));
    });

    group('rejects', () {
      test('a phone that is not a number', () async {
        await expectLater(save(phone: '12'), invalid(ProfileValidationError.phoneInvalid));
      });

      test('an empty or too long template', () async {
        await expectLater(save(smsTemplate: ' '), invalid(ProfileValidationError.templateInvalid));
        await expectLater(
          save(smsTemplate: 'a' * (Profile.maxTemplateLength + 1)),
          invalid(ProfileValidationError.templateInvalid),
        );
      });

      test('S452: a longer stored template may stay or shrink, not grow', () async {
        final long = 'a' * (Profile.maxTemplateLength + 10);
        when(
          repository.watch,
        ).thenAnswer((_) => Stream.value(profile.copyWith(smsTemplate: long)));

        expect((await save(smsTemplate: long)).smsTemplate, long);
        expect((await save(smsTemplate: long.substring(1))).smsTemplate, long.substring(1));
        await expectLater(
          save(smsTemplate: '${long}a'),
          invalid(ProfileValidationError.templateInvalid),
        );
      });

      test('no offsets, or one out of range', () async {
        await expectLater(save(offsets: []), invalid(ProfileValidationError.offsetsInvalid));
        await expectLater(save(offsets: [0]), invalid(ProfileValidationError.offsetsInvalid));
        await expectLater(save(offsets: [366]), invalid(ProfileValidationError.offsetsInvalid));
      });

      test('hours that are not times, or a day that ends before it starts', () async {
        await expectLater(save(workStart: '25:00'), invalid(ProfileValidationError.hoursInvalid));
        await expectLater(save(workEnd: 'wieczorem'), invalid(ProfileValidationError.hoursInvalid));
        await expectLater(save(workEnd: '07:30'), invalid(ProfileValidationError.hoursInvalid));
        await expectLater(save(workEnd: '07:00'), invalid(ProfileValidationError.hoursInvalid));
      });

      test('slots, slot length and travel speed out of range', () async {
        await expectLater(save(slotsPerDay: 0), invalid(ProfileValidationError.slotsPerDayInvalid));
        await expectLater(
          save(slotsPerDay: 25),
          invalid(ProfileValidationError.slotsPerDayInvalid),
        );
        await expectLater(save(slotMinutes: 4), invalid(ProfileValidationError.slotMinutesInvalid));
        await expectLater(
          save(slotMinutes: 481),
          invalid(ProfileValidationError.slotMinutesInvalid),
        );
        await expectLater(
          save(travelSpeedKmh: 4),
          invalid(ProfileValidationError.travelSpeedInvalid),
        );
        await expectLater(
          save(travelSpeedKmh: 131),
          invalid(ProfileValidationError.travelSpeedInvalid),
        );
        verifyNever(() => repository.upsert(any()));
      });
    });
  });
}
