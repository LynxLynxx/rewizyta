import 'package:equatable/equatable.dart';
import 'package:rewizyta_models/src/planner/road_distance.dart';
import 'package:rewizyta_models/src/profile/profile.dart';

/// The day planner's settings from `profiles`, with the schema's defaults
/// (docs/BACKEND_SCHEMA.md). Working hours are minutes since midnight. Without
/// a [home] the day starts at its first located stop.
final class const PlannerSettings({
  final LatLng? home,
  final int workStartMinutes = 8 * 60,
  final int workEndMinutes = 16 * 60,
  final int slotsPerDay = 8,
  final int slotMinutes = 60,
  final int travelSpeedKmh = 40,
}) with Equatable {
  this
    : assert(travelSpeedKmh > 0, 'The travel speed divides the distance'),
      assert(slotMinutes > 0, 'The slot length steps the hour grid');

  /// The planner's view of [profile]; the schema defaults without one (no
  /// backend, or before the first pull). A home needs both coordinates.
  factory fromProfile(Profile? profile) => profile == null
      ? const PlannerSettings()
      : PlannerSettings(
          home: switch ((profile.homeLat, profile.homeLng)) {
            (final lat?, final lng?) => (lat: lat, lng: lng),
            _ => null,
          },
          workStartMinutes: _minutes(profile.workStart) ?? const PlannerSettings().workStartMinutes,
          workEndMinutes: _minutes(profile.workEnd) ?? const PlannerSettings().workEndMinutes,
          slotsPerDay: profile.slotsPerDay,
          slotMinutes: profile.slotMinutes,
          travelSpeedKmh: profile.travelSpeedKmh,
        );

  @override
  List<Object?> get props => [
    home,
    workStartMinutes,
    workEndMinutes,
    slotsPerDay,
    slotMinutes,
    travelSpeedKmh,
  ];
}

/// Minutes since midnight of a Postgres `time` as pulled (`08:00:00`, maybe
/// with a fraction): the hours and minutes, the seconds ignored. Null for text
/// that is not `HH:MM…`, which a `time` column never sends.
int? _minutes(String time) {
  final match = RegExp(r'^(\d\d):(\d\d)').firstMatch(time);
  return match == null ? null : int.parse(match[1]!) * 60 + int.parse(match[2]!);
}
