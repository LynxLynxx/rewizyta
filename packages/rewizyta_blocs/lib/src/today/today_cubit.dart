import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rewizyta_blocs/src/common/bloc_error_emitter_mixin.dart';
import 'package:rewizyta_blocs/src/common/bloc_signal_emitter_mixin.dart';
import 'package:rewizyta_blocs/src/common/subscription_manager_mixin.dart';
import 'package:rewizyta_blocs/src/today/today_signal.dart';
import 'package:rewizyta_blocs/src/today/today_state.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// Dziś: the week's plans from today, the selected day's stops and the
/// overdue-without-booking banner. Reactive, so a visit saved or a booking
/// made anywhere moves the stops.
class TodayCubit(
  final DayPlanService _dayPlanService,
  final ClientsService _clientsService,
  final EquipmentService _equipmentService,
  final CatalogService _catalogService,
  final AppointmentsService _appointmentsService, {
  DateTime Function()? now,
}) extends Cubit<TodayState>
    with
        SubscriptionManagerMixin<TodayState>,
        BlocErrorEmitterMixin<TodayState>,
        BlocSignalEmitterMixin<TodaySignal, TodayState> {
  this : super(const TodayState());

  static const _days = 7;

  final DateTime Function() _now = now ?? DateTime.now;
  late DateTime _today;
  List<DayPlan>? _plans;
  List<Client>? _clients;
  List<Equipment>? _equipment;
  List<ServiceType>? _serviceTypes;
  Map<String, Appointment>? _bookings;

  void init() {
    _today = calendarDay(_now());
    // The day stream joins the clients, so a located client brings its km.
    unawaited(_clientsService.locateClients());
    _watchDays();
    subscribe(#clients, _clientsService.watchClients(), (clients) {
      _clients = clients;
      _emitState();
    }, onError: _onError);
    subscribe(#equipment, _equipmentService.watchAll(), (equipment) {
      _equipment = equipment;
      _emitState();
    }, onError: _onError);
    subscribe(#serviceTypes, _catalogService.watchServiceTypes(), (types) {
      _serviceTypes = types;
      _emitState();
    }, onError: _onError);
    subscribe(#bookings, _appointmentsService.watchOpenBookings(), (bookings) {
      _bookings = bookings;
      _emitState();
    }, onError: _onError);
  }

  void selectDay(int index) {
    if (index < 0 || index >= state.days.length) return;
    emit(state.copyWith(selected: index));
  }

  /// "Ułóż trasę najkrócej" on the selected day.
  Future<void> optimise() async {
    try {
      await _dayPlanService.optimiseDay(_dayAt(state.selected));
      if (isClosed) return;
      emitSignal(const RouteOptimised());
    } on Exception catch (error) {
      if (isClosed) return;
      emitError(LocalizedException.create(error));
    }
  }

  /// Drag-and-drop on the selected day: [appointmentId] goes to [to], an index
  /// counted after its removal (what `onReorderItem` passes).
  Future<void> moveStop(String appointmentId, int to) async {
    final index = state.selected;
    final plans = _plans;
    // Null between refreshDay and the new week's first emission.
    if (plans == null || index >= plans.length) return;
    final plan = plans[index];
    final stops = [...plan.stops];
    final from = stops.indexWhere((stop) => stop.appointment.id == appointmentId);
    if (from < 0) return;
    final moving = stops.removeAt(from);
    // [to] counts the rows on screen; an emission since then may have fewer.
    stops.insert(to.clamp(0, stops.length), moving);
    final day = _dayAt(index);
    final moved = [...plans]..[index] = DayPlan(stops: stops, settings: plan.settings);
    // Shown before the write, so the dropped row does not snap back.
    _plans = moved;
    _emitState();
    try {
      await _dayPlanService.reorder(day, [for (final stop in stops) stop.appointment.id]);
    } on Exception catch (error) {
      if (isClosed) return;
      // A database emission since then is already the stored order.
      if (identical(_plans, moved)) {
        _plans = plans;
        _emitState();
      }
      emitError(LocalizedException.create(error));
    }
  }

  /// "Nie było klienta" on the card. The stop keeps its slot.
  Future<void> markNoShow(String appointmentId) async {
    if (await _setStatus(appointmentId, AppointmentStatus.noShow)) {
      emitSignal(NoShowMarked(appointmentId));
    }
  }

  /// The "Cofnij" after [markNoShow]: [appointmentId] is planned again.
  Future<void> undoNoShow(String appointmentId) async {
    await _setStatus(appointmentId, AppointmentStatus.planned);
  }

  /// The "Cofnij" after a client is deleted on a card opened from Dziś.
  Future<void> restoreClient(String id) async {
    try {
      await _clientsService.restoreClient(id);
    } on Exception catch (error) {
      if (isClosed) return;
      emitError(LocalizedException.create(error));
    }
  }

  /// On app resume: locates the clients still without coordinates (back
  /// online after a lookup failed), and after midnight starts the week again
  /// from the new today. Runs only on resume, with no timer, so a screen left
  /// in the foreground across midnight shows the old day until the app is
  /// resumed or the tab rebuilt.
  void refreshDay() {
    unawaited(_clientsService.locateClients());
    final today = calendarDay(_now());
    if (today == _today) return;
    _today = today;
    _plans = null;
    // Yesterday's week would show yesterday as today until the new one arrives.
    emit(state.copyWith(days: const [], selected: 0, isLoading: true));
    _watchDays();
  }

  /// False when the write failed (the error is out) or the cubit closed.
  Future<bool> _setStatus(String appointmentId, AppointmentStatus status) async {
    try {
      await _appointmentsService.setStatus(appointmentId, status);
      return !isClosed;
    } on Exception catch (error) {
      if (isClosed) return false;
      emitError(LocalizedException.create(error));
      return false;
    }
  }

  void _watchDays() {
    subscribe(#days, _dayPlanService.watchDays(_today, _days), (plans) {
      _plans = plans;
      _emitState();
    }, onError: _onError);
  }

  /// [_today] is a UTC date, so adding days never lands on a DST hour.
  DateTime _dayAt(int index) => _today.add(Duration(days: index));

  /// Waits for all five streams, so a row never shows half filled.
  void _emitState() {
    final plans = _plans;
    final clients = _clients;
    final equipment = _equipment;
    final serviceTypes = _serviceTypes;
    final bookings = _bookings;
    if (isClosed ||
        plans == null ||
        clients == null ||
        equipment == null ||
        serviceTypes == null ||
        bookings == null) {
      return;
    }
    final equipmentByClient = <String, List<Equipment>>{};
    for (final item in equipment) {
      (equipmentByClient[item.clientId] ??= []).add(item);
    }
    final due = DueListItemViewModel.listFrom(
      clients,
      equipment: equipment,
      serviceTypes: serviceTypes,
      bookings: bookings,
      today: _today,
    );
    emit(
      state.copyWith(
        isLoading: false,
        days: [
          for (final (index, plan) in plans.indexed)
            TodayDayViewModel.fromDomain(
              plan,
              day: _dayAt(index),
              today: _today,
              equipmentByClient: equipmentByClient,
              serviceTypes: serviceTypes,
            ),
        ],
        overdueUnbooked: due
            .where((item) => item.status.kind == DueStatusKind.overdue && item.bookingAt == null)
            .length,
      ),
    );
  }

  void _onError(Object error, StackTrace stackTrace) {
    if (isClosed) return;
    emit(state.copyWith(isLoading: false));
    emitError(LocalizedException.create(error));
  }
}
