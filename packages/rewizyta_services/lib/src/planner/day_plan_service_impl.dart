import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:rewizyta_services/src/common/stamp_after.dart';
import 'package:rewizyta_services/src/planner/day_plan_service.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';
import 'package:stream_transform/stream_transform.dart';

/// The settings come from the synced profile ([PlannerSettings.fromProfile]),
/// the schema defaults until the first pull brings it.
final class DayPlanServiceImpl(
  final AppointmentsRepository _appointments,
  final ProfilesRepository _profiles,
  final TransactionRunner _transaction, {
  DateTime Function()? now,
}) implements DayPlanService {
  final DateTime Function() _now = now ?? DateTime.timestamp;

  @override
  Stream<DayPlan> watchDay(DateTime day) {
    final (from, to) = _bounds(day);
    return _appointments.watchStopsBetween(from, to).combineLatest(_watchSettings(), DayPlan.of);
  }

  @override
  Stream<List<DayPlan>> watchDays(DateTime firstDay, int count) {
    final (from, _) = _bounds(firstDay);
    final to = DateTime(from.year, from.month, from.day + count);
    return _appointments.watchStopsBetween(from, to).combineLatest(_watchSettings(), (
      stops,
      settings,
    ) {
      final byDay = <(int, int, int), List<DayStop>>{};
      for (final stop in stops) {
        final start = stop.appointment.startsAt.toLocal();
        (byDay[(start.year, start.month, start.day)] ??= []).add(stop);
      }
      return [
        for (var i = 0; i < count; i++)
          DayPlan.of(
            byDay[_key(DateTime(from.year, from.month, from.day + i))] ?? const [],
            settings,
          ),
      ];
    });
  }

  (int, int, int) _key(DateTime day) => (day.year, day.month, day.day);

  @override
  Future<void> optimiseDay(DateTime day) => _write(day, (plan) => plan.optimised());

  @override
  Future<void> reorder(DateTime day, List<String> appointmentIds) => _write(day, (plan) {
    final byId = {for (final stop in plan.stops) stop.appointment.id: stop};
    return DayPlan(
      stops: [for (final id in appointmentIds) ?byId.remove(id), ...byId.values],
      settings: plan.settings,
    );
  });

  /// A new stream per call: a pulled profile re-plans every open one.
  Stream<PlannerSettings> _watchSettings() => _profiles.watch().map(PlannerSettings.fromProfile);

  /// Reads [day]'s plan and saves [order]'s result as route positions in one
  /// transaction: nothing when the order is the stored one, otherwise only the
  /// stops whose position changes. The settings are read before it opens.
  Future<void> _write(DateTime day, DayPlan Function(DayPlan plan) order) async {
    final (from, to) = _bounds(day);
    final now = _now();
    final settings = await _watchSettings().first;
    await _transaction.run(() async {
      final plan = DayPlan.of(await _appointments.findStopsBetween(from, to), settings);
      final next = order(plan);
      if (next == plan) {
        return;
      }
      for (final (index, stop) in next.stops.indexed) {
        final appointment = stop.appointment;
        if (appointment.routePosition != index) {
          await _appointments.upsert(
            appointment.copyWith(
              routePosition: Optional(index),
              updatedAt: stampAfter(appointment.updatedAt, now),
            ),
          );
        }
      }
    });
  }

  /// Local midnight of [day]'s date to the next local midnight, 23 or 25 hours
  /// apart on a DST change. The repository compares them as UTC instants.
  (DateTime, DateTime) _bounds(DateTime day) =>
      (DateTime(day.year, day.month, day.day), DateTime(day.year, day.month, day.day + 1));
}
