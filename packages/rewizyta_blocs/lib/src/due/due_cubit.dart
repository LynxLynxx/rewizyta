import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rewizyta_blocs/src/common/bloc_error_emitter_mixin.dart';
import 'package:rewizyta_blocs/src/common/list_status.dart';
import 'package:rewizyta_blocs/src/common/subscription_manager_mixin.dart';
import 'package:rewizyta_blocs/src/due/due_state.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// The due list (Terminy): clients overdue or due within 60 days. Reactive
/// like the client list, so a visit saved anywhere moves the row and a
/// booking made anywhere tags it.
class DueCubit(
  final ClientsService _clientsService,
  final EquipmentService _equipmentService,
  final CatalogService _catalogService,
  final AppointmentsService _appointmentsService,
  final RemindersService _remindersService,
  final ProfileService _profileService, {
  DateTime Function()? now,
}) extends Cubit<DueState>
    with SubscriptionManagerMixin<DueState>, BlocErrorEmitterMixin<DueState> {
  this : super(const DueState());

  final DateTime Function() _now = now ?? DateTime.now;
  List<Client>? _clients;
  List<Equipment>? _equipment;
  List<ServiceType>? _serviceTypes;
  Map<String, Appointment>? _bookings;
  List<Reminder>? _reminders;

  /// Wrapped, because no profile on the phone yet is an answer too.
  ({Profile? profile})? _profile;

  void init() {
    subscribe(#clients, _clientsService.watchClients(), (clients) {
      _clients = clients;
      _emitItems();
    }, onError: _onError);
    subscribe(#equipment, _equipmentService.watchAll(), (equipment) {
      _equipment = equipment;
      _emitItems();
    }, onError: _onError);
    subscribe(#serviceTypes, _catalogService.watchServiceTypes(), (types) {
      _serviceTypes = types;
      _emitItems();
    }, onError: _onError);
    subscribe(#bookings, _appointmentsService.watchOpenBookings(), (bookings) {
      _bookings = bookings;
      _emitItems();
    }, onError: _onError);
    subscribe(#reminders, _remindersService.watchAll(), (reminders) {
      _reminders = reminders;
      _emitItems();
    }, onError: _onError);
    subscribe(#profile, _profileService.watch(), (profile) {
      _profile = (profile: profile);
      _emitItems();
    }, onError: _onError);
  }

  /// The "Cofnij" after a client is deleted on its card.
  Future<void> restoreClient(String id) async {
    try {
      await _clientsService.restoreClient(id);
    } on Exception catch (error) {
      emitError(LocalizedException.create(error));
    }
  }

  /// Waits for all six streams, so a row never shows half filled.
  void _emitItems() {
    final clients = _clients;
    final equipment = _equipment;
    final serviceTypes = _serviceTypes;
    final bookings = _bookings;
    final reminders = _reminders;
    final profile = _profile;
    if (isClosed ||
        clients == null ||
        equipment == null ||
        serviceTypes == null ||
        bookings == null ||
        reminders == null ||
        profile == null) {
      return;
    }
    final today = calendarDay(_now());
    final items = DueListItemViewModel.listFrom(
      clients,
      equipment: equipment,
      serviceTypes: serviceTypes,
      bookings: bookings,
      reminders: reminders,
      today: today,
    );
    // Most overdue first, soonest first; [DueStatusViewModel.count] is days
    // past the date in the first group and days to it in the second.
    final overdue = items.where((item) => item.status.kind == DueStatusKind.overdue).toList()
      ..sort((a, b) => _byName(b.status.count.compareTo(a.status.count), a, b));
    final upcoming = items.where((item) => item.status.kind != DueStatusKind.overdue).toList()
      ..sort((a, b) => _byName(a.status.count.compareTo(b.status.count), a, b));
    emit(
      DueState(
        overdue: overdue,
        upcoming: upcoming,
        status: ListStatus.ready,
        autoReminders: _autoReminders(profile.profile, today),
      ),
    );
  }

  /// On only with everything the server needs to send, so the subtitle never
  /// promises an SMS that will not go out.
  static AutoReminders _autoReminders(Profile? profile, DateTime today) {
    if (profile == null) return AutoReminders.unknown;
    if (!profile.remindersEnabled) return AutoReminders.off;
    final paidUntil = profile.paidUntil;
    final ready =
        _isFilled(profile.businessName) &&
        _isFilled(profile.phone) &&
        paidUntil != null &&
        !calendarDay(paidUntil).isBefore(today);
    return ready ? AutoReminders.on : AutoReminders.unknown;
  }

  static bool _isFilled(String? text) => text != null && text.trim().isNotEmpty;

  /// Ties go by name, because `sort` is not stable.
  static int _byName(int byCount, DueListItemViewModel a, DueListItemViewModel b) =>
      byCount != 0 ? byCount : comparePolish(a.name, b.name);

  void _onError(Object error, StackTrace stackTrace) {
    if (isClosed) return;
    emit(
      DueState(
        overdue: state.overdue,
        upcoming: state.upcoming,
        status: state.status.afterError,
        autoReminders: state.autoReminders,
      ),
    );
    emitError(LocalizedException.create(error));
  }
}
