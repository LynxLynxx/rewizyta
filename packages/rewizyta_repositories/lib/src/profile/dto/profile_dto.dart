import 'package:json_annotation/json_annotation.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/src/database/converters.dart';

part 'profile_dto.g.dart';

/// Wire shape of a `profiles` row for `sync_push` / `sync_pull`: keyed by
/// `user_id`, no `id`. The server never takes its own columns
/// (`sms_sender_name`, `sms_balance`, `paid_until`, `deleted_at`) from a push.
@JsonSerializable()
final class const ProfileDto({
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
  required final String routeMode,
  required final String createdAt,
  required final String updatedAt,
  final String? businessName,
  final String? ownerName,
  final String? phone,
  final String? smsSenderName,
  final double? homeLat,
  final double? homeLng,
  final String? paidUntil,
  final String? deletedAt,
  final bool remindersEnabled = true,
}) {
  factory fromJson(Map<String, dynamic> json) => _$ProfileDtoFromJson(json);

  factory fromDomain(Profile profile) => ProfileDto(
    userId: profile.userId,
    businessName: profile.businessName,
    ownerName: profile.ownerName,
    phone: profile.phone,
    smsSenderName: profile.smsSenderName,
    smsTemplate: profile.smsTemplate,
    reminderOffsetsDays: profile.reminderOffsetsDays,
    remindersEnabled: profile.remindersEnabled,
    smsBalance: profile.smsBalance,
    timezone: profile.timezone,
    homeLat: profile.homeLat,
    homeLng: profile.homeLng,
    workStart: profile.workStart,
    workEnd: profile.workEnd,
    slotsPerDay: profile.slotsPerDay,
    slotMinutes: profile.slotMinutes,
    travelSpeedKmh: profile.travelSpeedKmh,
    routeMode: enumToSql(profile.routeMode),
    paidUntil: profile.paidUntil == null ? null : formatDate(profile.paidUntil!),
    createdAt: formatTimestamp(profile.createdAt),
    updatedAt: formatTimestamp(profile.updatedAt),
    deletedAt: profile.deletedAt == null ? null : formatTimestamp(profile.deletedAt!),
  );

  Map<String, dynamic> toJson() => _$ProfileDtoToJson(this);

  Profile toDomain() => Profile(
    userId: userId,
    businessName: businessName,
    ownerName: ownerName,
    phone: phone,
    smsSenderName: smsSenderName,
    smsTemplate: smsTemplate,
    reminderOffsetsDays: reminderOffsetsDays,
    remindersEnabled: remindersEnabled,
    smsBalance: smsBalance,
    timezone: timezone,
    homeLat: homeLat,
    homeLng: homeLng,
    workStart: workStart,
    workEnd: workEnd,
    slotsPerDay: slotsPerDay,
    slotMinutes: slotMinutes,
    travelSpeedKmh: travelSpeedKmh,
    routeMode: const EnumConverter(RouteMode.values).fromSql(routeMode),
    paidUntil: paidUntil == null ? null : parseDate(paidUntil!),
    createdAt: parseTimestamp(createdAt),
    updatedAt: parseTimestamp(updatedAt),
    deletedAt: deletedAt == null ? null : parseTimestamp(deletedAt!),
  );
}
