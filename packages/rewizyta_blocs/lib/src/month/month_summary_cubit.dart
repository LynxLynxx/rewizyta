import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rewizyta_blocs/src/common/bloc_error_emitter_mixin.dart';
import 'package:rewizyta_blocs/src/common/list_status.dart';
import 'package:rewizyta_blocs/src/common/subscription_manager_mixin.dart';
import 'package:rewizyta_blocs/src/month/month_summary_state.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// Podsumowanie miesiąca: visits, revenue, weeks and services of one month,
/// the current one to start with. Reactive, so a visit saved anywhere moves
/// the numbers; the arrows walk back to the earliest month with a visit.
class MonthSummaryCubit(
  final VisitsService _visitsService,
  final EquipmentService _equipmentService,
  final CatalogService _catalogService, {
  DateTime Function()? now,
}) extends Cubit<MonthSummaryState>
    with SubscriptionManagerMixin<MonthSummaryState>, BlocErrorEmitterMixin<MonthSummaryState> {
  this : super(const MonthSummaryState());

  final DateTime Function() _now = now ?? DateTime.now;
  late DateTime _month = _currentMonth;
  List<Visit>? _visits;
  List<VisitItem>? _items;
  List<Equipment>? _equipment;
  List<ServiceType>? _serviceTypes;

  DateTime get _currentMonth {
    final today = calendarDay(_now());
    return DateTime.utc(today.year, today.month);
  }

  void init() {
    subscribe(#visits, _visitsService.watchAll(), (visits) {
      _visits = visits;
      _emitSummary();
    }, onError: _onError);
    subscribe(#items, _visitsService.watchAllItems(), (items) {
      _items = items;
      _emitSummary();
    }, onError: _onError);
    subscribe(#equipment, _equipmentService.watchAll(), (equipment) {
      _equipment = equipment;
      _emitSummary();
    }, onError: _onError);
    subscribe(#serviceTypes, _catalogService.watchServiceTypes(), (types) {
      _serviceTypes = types;
      _emitSummary();
    }, onError: _onError);
  }

  /// The month before the shown one, while [MonthSummaryState.canGoPrevious].
  void previous() {
    if (!state.canGoPrevious) return;
    _month = DateTime.utc(_month.year, _month.month - 1);
    _emitSummary();
  }

  /// The month after the shown one, while [MonthSummaryState.canGoNext].
  void next() {
    if (!state.canGoNext) return;
    _month = DateTime.utc(_month.year, _month.month + 1);
    _emitSummary();
  }

  /// Waits for all four streams, so the numbers never show half filled.
  void _emitSummary() {
    final visits = _visits;
    final items = _items;
    final equipment = _equipment;
    final serviceTypes = _serviceTypes;
    if (isClosed || visits == null || items == null || equipment == null || serviceTypes == null) {
      return;
    }
    final current = _currentMonth;
    // The earliest month with a visit; the shown month never passes it.
    final earliest = visits.fold<DateTime?>(
      null,
      (earliest, visit) =>
          earliest == null || visit.doneAt.isBefore(earliest) ? visit.doneAt : earliest,
    );
    final first = earliest == null ? current : DateTime.utc(earliest.year, earliest.month);
    if (_month.isBefore(first)) _month = first;
    emit(
      MonthSummaryState(
        summary: MonthSummaryViewModel.from(
          month: _month,
          today: calendarDay(_now()),
          visits: visits,
          items: items,
          equipment: equipment,
          serviceTypes: serviceTypes,
        ),
        canGoPrevious: _month.isAfter(first),
        canGoNext: _month.isBefore(current),
        status: ListStatus.ready,
      ),
    );
  }

  void _onError(Object error, StackTrace stackTrace) {
    if (isClosed) return;
    emit(
      MonthSummaryState(
        summary: state.summary,
        canGoPrevious: state.canGoPrevious,
        canGoNext: state.canGoNext,
        status: state.status.afterError,
      ),
    );
    emitError(LocalizedException.create(error));
  }
}
