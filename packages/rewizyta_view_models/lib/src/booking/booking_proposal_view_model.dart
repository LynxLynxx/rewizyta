import 'package:equatable/equatable.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/src/formatters/booking_formatter.dart';
import 'package:rewizyta_view_models/src/formatters/km_formatter.dart';

/// A proposed day on the booking sheet (`proposeDays`).
final class const BookingProposalViewModel({
  /// A local calendar day.
  required final DateTime date,

  /// Road km to the day's nearest stop.
  required final double km,
}) with Equatable {
  factory fromDomain(DayProposal proposal) =>
      BookingProposalViewModel(date: proposal.date, km: proposal.km);

  /// `śr 10.12 · 2,4 km`.
  String label(AppLocalizations l10n) =>
      l10n.bookingProposal('${formatWeekday(l10n, date)} ${formatDayMonth(date)}', formatKm(km));

  /// [label] for screen readers, with the whole weekday: `środa 09.12, 2,4 km`.
  String spokenLabel(AppLocalizations l10n) => l10n.bookingProposalSpoken(
    '${formatWeekdayLong(l10n, date)} ${formatDayMonth(date)}',
    formatKm(km),
  );

  @override
  List<Object?> get props => [date, km];
}
