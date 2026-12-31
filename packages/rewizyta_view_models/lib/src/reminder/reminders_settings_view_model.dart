import 'package:equatable/equatable.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/src/formatters/phone_formatter.dart';

/// Whether the automatic reminders go out, and if not, why.
enum RemindersStatus() {
  active,
  off,
  missingDetails,
  periodEnded,
}

/// What the reminders screen shows of the profile.
final class const RemindersSettingsViewModel({
  required final RemindersStatus status,

  /// Days before the due date, the earliest reminder first.
  required final List<int> offsetsDays,
  required final String template,

  /// Trimmed; empty when missing.
  required final String businessName,

  /// The way the client reads it in the SMS; empty when missing.
  required final String phone,

  /// The last day reminders are sent on, a calendar day.
  final DateTime? paidUntil,
}) with Equatable {
  /// [today] is a calendar day (`calendarDay`), the form of `paidUntil`. The
  /// first status that applies wins.
  factory fromDomain(Profile profile, {required DateTime today}) {
    final businessName = profile.businessName?.trim() ?? '';
    final phone = profile.phone?.trim() ?? '';
    return RemindersSettingsViewModel(
      status: _status(
        profile,
        hasDetails: businessName.isNotEmpty && phone.isNotEmpty,
        today: today,
      ),
      offsetsDays: [...profile.reminderOffsetsDays]..sort((a, b) => b.compareTo(a)),
      template: profile.smsTemplate,
      businessName: businessName,
      phone: phone.isEmpty ? '' : formatPhone(phone),
      paidUntil: profile.paidUntil,
    );
  }

  static RemindersStatus _status(
    Profile profile, {
    required bool hasDetails,
    required DateTime today,
  }) {
    if (!profile.remindersEnabled) return RemindersStatus.off;
    if (!hasDetails) return RemindersStatus.missingDetails;
    final paidUntil = profile.paidUntil;
    if (paidUntil == null || paidUntil.isBefore(today)) return RemindersStatus.periodEnded;
    return RemindersStatus.active;
  }

  /// The switch: on for every status but [RemindersStatus.off].
  bool get isOn => status != RemindersStatus.off;

  bool get isBusinessNameMissing => businessName.isEmpty;

  bool get isPhoneMissing => phone.isEmpty;

  @override
  List<Object?> get props => [status, offsetsDays, template, businessName, phone, paidUntil];
}
