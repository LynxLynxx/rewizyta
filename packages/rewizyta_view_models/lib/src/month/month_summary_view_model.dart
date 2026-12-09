import 'package:equatable/equatable.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/src/catalog/service_type_view_model.dart';

/// One week bar of the month: the days it covers (Monday to Sunday, cut at the
/// month's ends) and the visits done in them.
final class const MonthWeekViewModel({
  required final int firstDay,
  required final int lastDay,
  required final int visits,
  final bool isCurrent = false,
}) with Equatable {
  /// "1–6".
  String get label => '$firstDay–$lastDay';

  @override
  List<Object?> get props => [firstDay, lastDay, visits, isCurrent];
}

/// One row of "USŁUGI": how many pieces of equipment of a service type were
/// serviced in the month.
final class const MonthServiceViewModel({
  required final ServiceTypeViewModel type,
  required final int count,
}) with Equatable {
  @override
  List<Object?> get props => [type, count];
}

/// What Podsumowanie miesiąca shows for one month, added up from the live
/// visits. Money is grosze.
final class const MonthSummaryViewModel({
  required final DateTime month,
  required final int visits,
  required final int previousVisits,
  required final bool hasEarlierVisits,
  required final int totalGrosze,
  required final int pricedVisits,
  required final List<MonthWeekViewModel> weeks,
  required final List<MonthServiceViewModel> services,
}) with Equatable {
  /// [month] is the first day of the month (`DateTime.utc(y, m)`), [today] a
  /// calendar day. A visit counts in the month of its [Visit.doneAt]; the
  /// services are counted from the items of those visits.
  factory from({
    required DateTime month,
    required DateTime today,
    required List<Visit> visits,
    required List<VisitItem> items,
    required List<Equipment> equipment,
    required List<ServiceType> serviceTypes,
  }) {
    final previous = DateTime.utc(month.year, month.month - 1);
    final inMonth = visits.where((visit) => _sameMonth(visit.doneAt, month)).toList();
    final priced = inMonth.where((visit) => visit.priceGrosze != null);

    final visitIds = {for (final visit in inMonth) visit.id};
    final typeOfEquipment = {for (final piece in equipment) piece.id: piece.serviceTypeId};
    final typesById = {for (final type in serviceTypes) type.id: type};
    final counts = <String, int>{};
    for (final item in items) {
      final typeId = typeOfEquipment[item.equipmentId];
      if (visitIds.contains(item.visitId) && typeId != null && typesById.containsKey(typeId)) {
        counts.update(typeId, (count) => count + 1, ifAbsent: () => 1);
      }
    }
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value != a.value ? b.value.compareTo(a.value) : a.key.compareTo(b.key));

    final inThisMonth = _sameMonth(today, month);
    return MonthSummaryViewModel(
      month: month,
      visits: inMonth.length,
      previousVisits: visits.where((visit) => _sameMonth(visit.doneAt, previous)).length,
      hasEarlierVisits: visits.any((visit) => visit.doneAt.isBefore(month)),
      totalGrosze: priced.fold(0, (sum, visit) => sum + visit.priceGrosze!),
      pricedVisits: priced.length,
      weeks: [
        for (final (first, last) in _weekRanges(month))
          MonthWeekViewModel(
            firstDay: first,
            lastDay: last,
            visits: inMonth.where((v) => v.doneAt.day >= first && v.doneAt.day <= last).length,
            isCurrent: inThisMonth && today.day >= first && today.day <= last,
          ),
      ],
      services: [
        for (final entry in sorted)
          MonthServiceViewModel(
            type: ServiceTypeViewModel.fromDomain(typesById[entry.key]!),
            count: entry.value,
          ),
      ],
    );
  }

  bool get isEmpty => visits == 0;

  /// The average over the visits that have a price; null when none has.
  int? get averageGrosze => pricedVisits == 0 ? null : (totalGrosze / pricedVisits).round();

  /// Visits against the month before: "+7 wobec poprz.", or "pierwszy
  /// miesiąc" when nothing was recorded before this month.
  String delta(AppLocalizations l10n) {
    if (!hasEarlierVisits) return l10n.monthFirst;
    final change = visits - previousVisits;
    return l10n.monthDelta('${change >= 0 ? '+' : '−'}${change.abs()}');
  }

  /// "Wrzesień 2026".
  String label(AppLocalizations l10n) => formatMonth(l10n, month);

  static bool _sameMonth(DateTime day, DateTime month) =>
      day.year == month.year && day.month == month.month;

  /// Monday to Sunday blocks, the first and last cut at the month's ends.
  static List<(int, int)> _weekRanges(DateTime month) {
    final lastDay = DateTime.utc(month.year, month.month + 1, 0).day;
    final ranges = <(int, int)>[];
    var first = 1;
    for (var day = 1; day <= lastDay; day++) {
      final isSunday = DateTime.utc(month.year, month.month, day).weekday == DateTime.sunday;
      if (isSunday || day == lastDay) {
        ranges.add((first, day));
        first = day + 1;
      }
    }
    return ranges;
  }

  @override
  List<Object?> get props => [
    month,
    visits,
    previousVisits,
    hasEarlierVisits,
    totalGrosze,
    pricedVisits,
    weeks,
    services,
  ];
}

const _monthKeys = [
  'jan',
  'feb',
  'mar',
  'apr',
  'may',
  'jun',
  'jul',
  'aug',
  'sep',
  'oct',
  'nov',
  'dec',
];

/// `DateTime.utc(2026, 9)` → "Wrzesień 2026".
String formatMonth(AppLocalizations l10n, DateTime month) =>
    l10n.monthYear(_monthKeys[month.month - 1], month.year);
