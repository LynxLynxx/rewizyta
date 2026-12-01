import 'package:equatable/equatable.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/src/formatters/booking_formatter.dart';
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
  }) => TodayDayViewModel(
    day: day,
    stops: [
      for (final stop in plan.stops)
        TodayStopViewModel.fromDomain(
          stop,
          equipment: equipmentByClient[stop.client.id] ?? const [],
          serviceTypes: serviceTypes,
        ),
    ],
    canOptimise: plan.optimised() != plan,
    isToday: day == today,
  );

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

  /// `25.11 · 4 wizyty · 1 zrobione`, without `· 0 zrobione`.
  String subtitle(AppLocalizations l10n) => [
    dayMonth,
    l10n.todayVisits(stops.length),
    if (doneCount > 0) l10n.todayDone(doneCount),
  ].join(' · ');

  /// `wtorek 25.11, 3 wizyty`: what a screen reader (and Maestro) reads for
  /// the strip day.
  String stripLabel(AppLocalizations l10n) =>
      '${formatWeekdayLong(l10n, _localDay)} $dayMonth, ${l10n.todayVisits(stops.length)}';

  /// [day] is a UTC date and the formatters read local time, so they get the
  /// same date at local midnight.
  DateTime get _localDay => DateTime(day.year, day.month, day.day);

  @override
  List<Object?> get props => [day, stops, canOptimise, isToday];
}
