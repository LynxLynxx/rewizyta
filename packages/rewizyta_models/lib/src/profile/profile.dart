import 'package:equatable/equatable.dart';

/// How the day planner orders the stops (docs/TRD.md, "Day planning").
enum RouteMode() {
  nearestNeighbour,
  manual,
}

/// The account's settings, one row per account, keyed by the auth user id
/// (docs/BACKEND_SCHEMA.md, "profiles"). The server creates it at sign-up and
/// the pull brings it to the phone; nothing on the phone edits it yet (M7).
///
/// Every column the pull sends is kept, the server-owned ones too
/// ([smsSenderName], [smsBalance], [paidUntil]): an incremental pull sends the
/// row again only when it changes. [workStart] and [workEnd] are the
/// Postgres `time` text as pulled (`08:00:00`); `PlannerSettings` counts
/// minutes and parses them when it reads the profile.
final class const Profile({
  required final String userId,
  required final String smsTemplate,
  required final List<int> reminderOffsetsDays,
  required final int smsBalance,
  required final String timezone,
  required final String workStart,
  required final String workEnd,
  required final int slotsPerDay,
  required final int slotMinutes,
  required final int travelSpeedKmh,
  required final RouteMode routeMode,
  required final DateTime createdAt,
  required final DateTime updatedAt,
  final String? businessName,
  final String? ownerName,
  final String? phone,
  final String? smsSenderName,
  final double? homeLat,
  final double? homeLng,
  final DateTime? paidUntil,
  final DateTime? deletedAt,
}) with Equatable {
  @override
  List<Object?> get props => [
    userId,
    businessName,
    ownerName,
    phone,
    smsSenderName,
    smsTemplate,
    reminderOffsetsDays,
    smsBalance,
    timezone,
    homeLat,
    homeLng,
    workStart,
    workEnd,
    slotsPerDay,
    slotMinutes,
    travelSpeedKmh,
    routeMode,
    paidUntil,
    createdAt,
    updatedAt,
    deletedAt,
  ];
}
