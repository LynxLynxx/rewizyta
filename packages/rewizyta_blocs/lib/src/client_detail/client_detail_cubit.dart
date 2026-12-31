import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rewizyta_blocs/src/client_detail/client_detail_state.dart';
import 'package:rewizyta_blocs/src/common/bloc_error_emitter_mixin.dart';
import 'package:rewizyta_blocs/src/common/bloc_signal_emitter_mixin.dart';
import 'package:rewizyta_blocs/src/common/subscription_manager_mixin.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// The client card and its history of visits and SMS reminders. Watches the
/// rows, so an edit shows up when the form or the visit sheet closes, and the
/// profile, whose SMS template the SMS sheet starts from.
class ClientDetailCubit(
  final ClientsService _clientsService,
  final EquipmentService _equipmentService,
  final CatalogService _catalogService,
  final VisitsService _visitsService,
  final AppointmentsService _appointmentsService,
  final ProfileService _profileService,
  final RemindersService _remindersService, {
  DateTime Function()? now,
}) extends Cubit<ClientDetailState>
    with
        SubscriptionManagerMixin<ClientDetailState>,
        BlocErrorEmitterMixin<ClientDetailState>,
        BlocSignalEmitterMixin<ClientDetailSignal, ClientDetailState> {
  this : super(const ClientDetailState());

  final DateTime Function() _now = now ?? DateTime.now;
  Client? _client;
  List<Equipment>? _equipment;
  List<ServiceType>? _serviceTypes;
  List<Visit>? _visits;
  List<VisitItem>? _visitItems;
  bool _hasBookingState = false;
  Appointment? _booking;
  bool _hasProfileState = false;
  Profile? _profile;
  bool _hasReminderState = false;
  List<Reminder>? _reminders;

  void init(String id) {
    subscribe(#client, _clientsService.watchClient(id), (client) {
      _client = client;
      _emitClient();
    }, onError: _onError);
    // Deleted equipment too: the history still names it.
    subscribe(#equipment, _equipmentService.watchByClient(id, includeDeleted: true), (
      equipment,
    ) {
      _equipment = equipment;
      _emitClient();
    }, onError: _onError);
    subscribe(#serviceTypes, _catalogService.watchServiceTypes(), (types) {
      _serviceTypes = types;
      _emitClient();
    }, onError: _onError);
    subscribe(#visits, _visitsService.watchByClient(id), (visits) {
      _visits = visits;
      _emitClient();
    }, onError: _onError);
    subscribe(#visitItems, _visitsService.watchItemsByClient(id), (items) {
      _visitItems = items;
      _emitClient();
    }, onError: _onError);
    subscribe(#booking, _appointmentsService.watchOpenBooking(id), (booking) {
      _hasBookingState = true;
      _booking = booking;
      _emitClient();
    }, onError: _onError);
    // Null until the first pull brings the profile; the stream says so at
    // once, so the card never waits on the network. A profile that fails to
    // read only costs the SMS template, never the card.
    subscribe(
      #profile,
      _profileService.watch(),
      (profile) {
        _hasProfileState = true;
        _profile = profile;
        _emitClient();
      },
      onError: (Object _, StackTrace _) {
        _hasProfileState = true;
        _profile = null;
        _emitClient();
      },
    );
    // Reminders that fail to read cost their rows, never the card, which says so.
    subscribe(
      #reminders,
      _remindersService.watchByClient(id),
      (reminders) {
        _hasReminderState = true;
        _reminders = reminders;
        _emitClient();
      },
      onError: (Object _, StackTrace _) {
        _hasReminderState = true;
        _reminders = null;
        _emitClient();
      },
    );
  }

  /// The "Cofnij" after a visit is deleted on the visit sheet.
  Future<void> restoreVisit(String id) async {
    try {
      await _visitsService.restoreVisit(id);
    } on Exception catch (error) {
      if (isClosed) return;
      emitError(LocalizedException.create(error));
    }
  }

  Future<void> deleteClient() async {
    final client = state.client;
    if (client == null) return;
    try {
      await _clientsService.deleteClient(client.id);
      if (isClosed) return;
      cancelSubscription(#client);
      cancelSubscription(#equipment);
      cancelSubscription(#serviceTypes);
      cancelSubscription(#visits);
      cancelSubscription(#visitItems);
      cancelSubscription(#booking);
      cancelSubscription(#profile);
      cancelSubscription(#reminders);
      emitSignal(ClientDetailSignal.deleted);
    } on Exception catch (error) {
      emitError(LocalizedException.create(error));
    }
  }

  /// Waits for every stream, so the card never opens half filled.
  void _emitClient() {
    final client = _client;
    final equipment = _equipment;
    final serviceTypes = _serviceTypes;
    final visits = _visits;
    final visitItems = _visitItems;
    if (isClosed ||
        client == null ||
        equipment == null ||
        serviceTypes == null ||
        visits == null ||
        visitItems == null ||
        !_hasBookingState ||
        !_hasProfileState ||
        !_hasReminderState) {
      return;
    }
    emit(
      ClientDetailState(
        client: ClientDetailViewModel.fromDomain(
          client,
          equipment: equipment,
          serviceTypes: serviceTypes,
          visits: visits,
          visitItems: visitItems,
          booking: _booking,
          profile: _profile,
          reminders: _reminders,
          today: calendarDay(_now()),
        ),
      ),
    );
  }

  void _onError(Object error, StackTrace stackTrace) {
    if (isClosed) return;
    emitError(LocalizedException.create(error));
  }
}
