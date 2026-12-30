import 'package:drift/drift.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/src/database/app_database.dart';

/// `profiles` row ↔ [Profile], shared by its repository and the sync.
extension ProfileRowMapping on ProfileRow {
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
    routeMode: routeMode,
    paidUntil: paidUntil,
    createdAt: createdAt,
    updatedAt: updatedAt,
    deletedAt: deletedAt,
  );
}

extension ProfileCompanionMapping on Profile {
  ProfilesCompanion toCompanion() => ProfilesCompanion.insert(
    userId: userId,
    businessName: Value(businessName),
    ownerName: Value(ownerName),
    phone: Value(phone),
    smsSenderName: Value(smsSenderName),
    smsTemplate: smsTemplate,
    reminderOffsetsDays: reminderOffsetsDays,
    remindersEnabled: Value(remindersEnabled),
    smsBalance: smsBalance,
    timezone: timezone,
    homeLat: Value(homeLat),
    homeLng: Value(homeLng),
    workStart: workStart,
    workEnd: workEnd,
    slotsPerDay: slotsPerDay,
    slotMinutes: slotMinutes,
    travelSpeedKmh: travelSpeedKmh,
    routeMode: routeMode,
    paidUntil: Value(paidUntil),
    createdAt: createdAt.toUtc(),
    updatedAt: updatedAt.toUtc(),
    deletedAt: Value(deletedAt?.toUtc()),
  );
}
