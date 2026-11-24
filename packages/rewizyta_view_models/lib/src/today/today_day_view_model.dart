import 'package:equatable/equatable.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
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

  int get doneCount => stops.where((stop) => stop.status == AppointmentStatus.done).length;

  /// The card: the first planned stop in route order, and only today, because
  /// a visit can't be recorded in the future.
  TodayStopViewModel? get nextStop =>
      isToday ? stops.where((stop) => stop.status == AppointmentStatus.planned).firstOrNull : null;

  /// Today had stops and none is left planned.
  bool get isAllDone => isToday && stops.isNotEmpty && nextStop == null;

  @override
  List<Object?> get props => [day, stops, canOptimise, isToday];
}
