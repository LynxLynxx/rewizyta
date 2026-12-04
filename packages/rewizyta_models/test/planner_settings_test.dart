import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:test/test.dart';

void main() {
  final t0 = DateTime.utc(2026, 11);

  /// A profile holding the schema defaults unless told otherwise.
  Profile profile({
    String workStart = '08:00:00',
    String workEnd = '16:00:00',
    int slotsPerDay = 8,
    int slotMinutes = 60,
    int travelSpeedKmh = 40,
    double? homeLat,
    double? homeLng,
  }) => Profile(
    userId: 'u1',
    smsTemplate: 'Dzień dobry',
    reminderOffsetsDays: const [30, 7],
    smsBalance: 0,
    timezone: 'Europe/Warsaw',
    workStart: workStart,
    workEnd: workEnd,
    slotsPerDay: slotsPerDay,
    slotMinutes: slotMinutes,
    travelSpeedKmh: travelSpeedKmh,
    routeMode: RouteMode.nearestNeighbour,
    homeLat: homeLat,
    homeLng: homeLng,
    createdAt: t0,
    updatedAt: t0,
  );

  group('PlannerSettings.fromProfile', () {
    test('is the schema defaults without a profile', () {
      expect(PlannerSettings.fromProfile(null), const PlannerSettings());
    });

    test('is the schema defaults for a profile that holds them', () {
      expect(PlannerSettings.fromProfile(profile()), const PlannerSettings());
    });

    test("takes the profile's hours, slots, speed and home", () {
      expect(
        PlannerSettings.fromProfile(
          profile(
            workStart: '07:30:00',
            workEnd: '15:45:00',
            slotsPerDay: 4,
            slotMinutes: 120,
            travelSpeedKmh: 50,
            homeLat: 52.2297,
            homeLng: 21.0122,
          ),
        ),
        const PlannerSettings(
          home: (lat: 52.2297, lng: 21.0122),
          workStartMinutes: 7 * 60 + 30,
          workEndMinutes: 15 * 60 + 45,
          slotsPerDay: 4,
          slotMinutes: 120,
          travelSpeedKmh: 50,
        ),
      );
    });

    test('reads hours and minutes of the time text and ignores the seconds', () {
      final settings = PlannerSettings.fromProfile(
        profile(workStart: '08:30:59.5', workEnd: '24:00:00'),
      );
      expect(settings.workStartMinutes, 8 * 60 + 30);
      expect(settings.workEndMinutes, 24 * 60);
    });

    test('falls back to the default hours for text that is not a time', () {
      final settings = PlannerSettings.fromProfile(profile(workStart: '8 am', workEnd: ''));
      expect(settings.workStartMinutes, 8 * 60);
      expect(settings.workEndMinutes, 16 * 60);
    });

    test('has no home while a coordinate is missing', () {
      expect(PlannerSettings.fromProfile(profile(homeLat: 52.2297)).home, isNull);
      expect(PlannerSettings.fromProfile(profile(homeLng: 21.0122)).home, isNull);
    });
  });
}
