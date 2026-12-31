import 'package:equatable/equatable.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/src/formatters/booking_formatter.dart';
import 'package:rewizyta_view_models/src/formatters/km_formatter.dart';
import 'package:rewizyta_view_models/src/today/today_stop_view_model.dart';

/// One day on Dziś: the strip chip, the day's stops and its Tydzień card.
final class const TodayDayViewModel({
  /// A calendar day as a UTC date (`calendarDay`).
  required final DateTime day,

  /// In route order.
  required final List<TodayStopViewModel> stops,

  /// "Ułóż trasę najkrócej" would change the order.
  required final bool canOptimise,
  required final bool isToday,

  /// The day's estimated road km (`DayPlan.routeKm`); null until every stop
  /// is located and there is a leg.
  final double? routeKm,

  /// What "Ułóż trasę najkrócej" would save; null when either route is
  /// unknown or it saves less than 0.05 km.
  final double? savingKm,
}) with Equatable {
  /// [plan] doesn't carry its date, so the caller passes [day]; both [day] and
  /// [today] are UTC dates. [equipmentByClient] holds live equipment by client
  /// id.
  factory fromDomain(
    DayPlan plan, {
    required DateTime day,
    required DateTime today,
    required Map<String, List<Equipment>> equipmentByClient,
    required List<ServiceType> serviceTypes,
  }) {
    final optimised = plan.optimised();
    final saving = switch ((plan.routeKm, optimised.routeKm)) {
      (final km?, final shortest?) => km - shortest,
      _ => null,
    };
    return TodayDayViewModel(
      day: day,
      stops: [
        for (final (index, stop) in plan.stops.indexed)
          TodayStopViewModel.fromDomain(
            stop,
            equipment: equipmentByClient[stop.client.id] ?? const [],
            serviceTypes: serviceTypes,
            legKm: plan.legKm(index),
            legMinutes: plan.legMinutes(index),
          ),
      ],
      canOptimise: optimised != plan,
      isToday: day == today,
      routeKm: plan.routeKm,
      // Never "0,0 km mniej".
      savingKm: saving != null && saving >= 0.05 ? saving : null,
    );
  }

  int get doneCount => stops.where((stop) => stop.status == TodayStopStatus.done).length;

  /// The card: the first planned stop in route order, and only today, because
  /// a visit can't be recorded in the future.
  TodayStopViewModel? get nextStop =>
      isToday ? stops.where((stop) => stop.status == TodayStopStatus.planned).firstOrNull : null;

  /// Today had a visit done and no stop is left planned, so a day of only
  /// no-shows doesn't say "Wszystko zrobione.".
  bool get isAllDone => isToday && doneCount > 0 && nextStop == null;

  /// `25.11`.
  String get dayMonth => formatDayMonth(_localDay);

  /// `wt`, on the strip.
  String weekday(AppLocalizations l10n) => formatWeekday(l10n, _localDay);

  /// `25.11 · 4 wizyty · ok. 18,5 km · 1 zrobione`, the km only when known
  /// and without `· 0 zrobione`.
  String subtitle(AppLocalizations l10n) {
    final count = stops.length;
    return switch ((routeKm, doneCount)) {
      (null, 0) => l10n.todaySubtitle(dayMonth, count),
      (null, final done) => l10n.todaySubtitleDone(dayMonth, count, done),
      (final km?, 0) => l10n.todaySubtitleKm(dayMonth, count, formatKm(km)),
      (final km?, final done) => l10n.todaySubtitleKmDone(dayMonth, count, formatKm(km), done),
    };
  }

  /// `Ułóż trasę najkrócej · 2,3 km mniej`, or without the saving.
  String optimiseLabel(AppLocalizations l10n) => switch (savingKm) {
    final km? => l10n.todayOptimiseSaving(formatKm(km)),
    null => l10n.todayOptimise,
  };

  /// A Tydzień card's header: `wolne`, `2 wiz.` or `2 wiz. · 7,4 km`.
  String weekSummary(AppLocalizations l10n) {
    if (stops.isEmpty) return l10n.todayWeekFree;
    return switch (routeKm) {
      final km? => l10n.todayWeekCountKm(stops.length, formatKm(km)),
      null => l10n.todayWeekCount(stops.length),
    };
  }

  /// `wtorek 25.11, 3 wizyty`: what a screen reader (and Maestro) reads for
  /// the strip day.
  String stripLabel(AppLocalizations l10n) =>
      l10n.todayStripDay(formatWeekdayLong(l10n, _localDay), dayMonth, stops.length);

  /// [day] is a UTC date and the formatters read local time, so they get the
  /// same date at local midnight.
  DateTime get _localDay => DateTime(day.year, day.month, day.day);

  @override
  List<Object?> get props => [day, stops, canOptimise, isToday, routeKm, savingKm];
}
