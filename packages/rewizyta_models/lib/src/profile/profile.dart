import 'package:equatable/equatable.dart';
import 'package:rewizyta_models/src/common/text_limits.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';

/// How the day planner orders the stops (docs/TRD.md, "Day planning").
enum RouteMode() {
  nearestNeighbour,
  manual,
}

/// The account's settings, one row per account, keyed by the auth user id
/// (docs/BACKEND_SCHEMA.md, "profiles"). The server creates it at sign-up and
/// the pull brings it to the phone; Ustawienia edits it.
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
  final bool remindersEnabled = true,
}) with Equatable {
  static const maxTemplateLength = TextLimits.smsTemplate;
  static const maxOffsetDays = 365;
  static const maxSlotsPerDay = 24;
  static const maxSlotMinutes = 480;
  static const maxTravelSpeedKmh = 130;

  /// The columns the settings editor owns. The server's ([smsSenderName],
  /// [smsBalance], [paidUntil]) and the identity ones stay as they are.
  /// [routeMode] stays too: nothing on the phone reads it.
  Profile copyWith({
    Optional<String>? businessName,
    Optional<String>? ownerName,
    Optional<String>? phone,
    String? smsTemplate,
    List<int>? reminderOffsetsDays,
    bool? remindersEnabled,
    Optional<double>? homeLat,
    Optional<double>? homeLng,
    String? workStart,
    String? workEnd,
    int? slotsPerDay,
    int? slotMinutes,
    int? travelSpeedKmh,
    DateTime? updatedAt,
  }) {
    return Profile(
      userId: userId,
      businessName: businessName.dataOr(this.businessName),
      ownerName: ownerName.dataOr(this.ownerName),
      phone: phone.dataOr(this.phone),
      smsSenderName: smsSenderName,
      smsTemplate: smsTemplate ?? this.smsTemplate,
      reminderOffsetsDays: reminderOffsetsDays ?? this.reminderOffsetsDays,
      remindersEnabled: remindersEnabled ?? this.remindersEnabled,
      smsBalance: smsBalance,
      timezone: timezone,
      homeLat: homeLat.dataOr(this.homeLat),
      homeLng: homeLng.dataOr(this.homeLng),
      workStart: workStart ?? this.workStart,
      workEnd: workEnd ?? this.workEnd,
      slotsPerDay: slotsPerDay ?? this.slotsPerDay,
      slotMinutes: slotMinutes ?? this.slotMinutes,
      travelSpeedKmh: travelSpeedKmh ?? this.travelSpeedKmh,
      routeMode: routeMode,
      paidUntil: paidUntil,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt,
    );
  }

  @override
  List<Object?> get props => [
    userId,
    businessName,
    ownerName,
    phone,
    smsSenderName,
    smsTemplate,
    reminderOffsetsDays,
    remindersEnabled,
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
