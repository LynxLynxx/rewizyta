import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:test/test.dart';

void main() {
  final t0 = DateTime.utc(2026, 11);
  // Thursday 12 November 2026, 10:00 local.
  final now = DateTime(2026, 11, 12, 10);
  final firstDay = DateTime(2026, 11, 12);
  const client = (lat: 0.0, lng: 0.0);
  const settings = PlannerSettings();

  /// A stop on [day] (days from 12 November) at [hour], on the equator at
  /// [lng] (0.1° is about 14.455 road km), or without coordinates; [mine] is
  /// the client being booked.
  DayStop stop(
    String id, {
    required int day,
    int hour = 8,
    double? lng,
    AppointmentStatus status = AppointmentStatus.planned,
    bool mine = false,
  }) => DayStop(
    appointment: Appointment(
      id: id,
      clientId: mine ? 'me' : 'c-$id',
      startsAt: DateTime(2026, 11, 12 + day, hour).toUtc(),
      status: status,
      createdAt: t0,
      updatedAt: t0,
    ),
    client: Client(
      id: mine ? 'me' : 'c-$id',
      name: id,
      lat: lng == null ? null : 0,
      lng: lng,
      createdAt: t0,
      updatedAt: t0,
    ),
  );

  /// [count] plans from 12 November, [stops] put on their day.
  List<DayPlan> plans(
    List<DayStop> stops, {
    int count = proposalWindowDays,
    PlannerSettings s = settings,
  }) => [
    for (var i = 0; i < count; i++)
      DayPlan.of([
        for (final stop in stops)
          if (stop.appointment.startsAt.toLocal().day == 12 + i) stop,
      ], s),
  ];

  List<DayProposal> propose(
    List<DayPlan> days, {
    LatLng? location = client,
    String? own,
    DateTime? at,
  }) => proposeDays(
    clientId: 'me',
    location: location,
    firstDay: firstDay,
    plans: days,
    now: at ?? now,
    ownAppointmentId: own,
  );

  List<DateTime> dates(List<DayProposal> proposals) => [for (final p in proposals) p.date];

  test('ranks the days by their nearest stop, with the distance', () {
    final proposals = propose(
      plans([
        stop('far', day: 1, lng: 0.5),
        stop('near', day: 3, lng: 0.1),
        stop('nearer', day: 3, hour: 9, lng: 0.05),
        stop('middle', day: 5, lng: 0.2),
      ]),
    );

    expect(dates(proposals), [
      DateTime(2026, 11, 15),
      DateTime(2026, 11, 17),
      DateTime(2026, 11, 13),
    ]);
    expect(proposals.first.km, closeTo(7.228, 0.001));
  });

  test('a tie goes to the earlier day', () {
    final proposals = propose(
      plans([stop('later', day: 4, lng: 0.1), stop('earlier', day: 2, lng: -0.1)]),
    );

    expect(dates(proposals), [DateTime(2026, 11, 14), DateTime(2026, 11, 16)]);
  });

  test('proposes at most three days', () {
    final proposals = propose(
      plans([for (var d = 1; d <= 5; d++) stop('s$d', day: d, lng: d / 10)]),
    );

    expect(dates(proposals), [for (var d = 13; d <= 15; d++) DateTime(2026, 11, d)]);
  });

  test('a client without coordinates gets none', () {
    expect(propose(plans([stop('a', day: 1, lng: 0.1)]), location: null), isEmpty);
  });

  test('skips empty days and days with only unlocated stops', () {
    final proposals = propose(plans([stop('unlocated', day: 1), stop('located', day: 2, lng: 1)]));

    expect(dates(proposals), [DateTime(2026, 11, 14)]);
  });

  test('a day with an unlocated and a located stop has the located distance', () {
    final days = [stop('unlocated', day: 1), stop('located', day: 1, hour: 9, lng: 0.1)];

    final proposals = propose(plans(days));
    expect(dates(proposals), [DateTime(2026, 11, 13)]);
    expect(proposals.single.km, closeTo(14.455, 0.001));
    // The unlocated stop still takes its slot, so with two the day is full.
    expect(propose(plans(days, s: const PlannerSettings(slotsPerDay: 2))), isEmpty);
  });

  test('skips a full day', () {
    const one = PlannerSettings(slotsPerDay: 1);
    final proposals = propose(
      plans([stop('full', day: 1, lng: 0.1)], s: one),
    );

    expect(proposals, isEmpty);
  });

  test('skips today once its hours have passed, and counts done and no-show stops', () {
    final days = plans([
      stop('done', day: 0, lng: 0.1, status: AppointmentStatus.done),
      stop('missed', day: 1, lng: 0.2, status: AppointmentStatus.noShow),
    ]);

    expect(dates(propose(days)), [DateTime(2026, 11, 12), DateTime(2026, 11, 13)]);
    expect(dates(propose(days, at: DateTime(2026, 11, 12, 16))), [DateTime(2026, 11, 13)]);
  });

  test("the client's own open booking is no stop and takes no slot", () {
    // Two slots: with its own booking the day would be full.
    const two = PlannerSettings(slotsPerDay: 2);
    final days = plans([
      stop('own', day: 1, lng: 0, mine: true),
      stop('other', day: 1, hour: 9, lng: 0.3),
      stop('alone', day: 2, lng: 0),
    ], s: two);

    expect(propose(days), [DayProposal(date: DateTime(2026, 11, 14), km: 0)]);
    final proposals = propose(days, own: 'own');
    expect(dates(proposals), [DateTime(2026, 11, 14), DateTime(2026, 11, 13)]);
    expect(proposals.last.km, closeTo(43.366, 0.001));
  });

  test("a day whose only located stop is the client's own booking is not proposed", () {
    expect(propose(plans([stop('own', day: 1, lng: 0, mine: true)]), own: 'own'), isEmpty);
  });

  test("the client's own done or no-show stop is no stop but takes its slot", () {
    final days = plans([
      stop('missed', day: 0, lng: 0, status: AppointmentStatus.noShow, mine: true),
      stop('other', day: 1, lng: 0.2),
    ]);

    expect(dates(propose(days)), [DateTime(2026, 11, 13)]);

    const two = PlannerSettings(slotsPerDay: 2);
    final full = plans([
      stop('done', day: 1, lng: 0, status: AppointmentStatus.done, mine: true),
      stop('other', day: 1, hour: 9, lng: 0.2),
    ], s: two);
    expect(propose(full), isEmpty);
  });

  test('looks only at the first fourteen days', () {
    final proposals = propose(
      plans([stop('in', day: 13, lng: 0.5), stop('out', day: 14, lng: 0.1)], count: 20),
    );

    expect(dates(proposals), [DateTime(2026, 11, 25)]);
  });
}
