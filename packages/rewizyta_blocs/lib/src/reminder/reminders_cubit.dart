import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rewizyta_blocs/src/common/bloc_error_emitter_mixin.dart';
import 'package:rewizyta_blocs/src/common/subscription_manager_mixin.dart';
import 'package:rewizyta_blocs/src/reminder/reminders_state.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// The SMS reminders screen: whether the automatic reminders go out, their switch,
/// and who gets one. Reactive, so a change saved anywhere or pulled from the
/// server shows.
class RemindersCubit(
  final ClientsService _clientsService,
  final EquipmentService _equipmentService,
  final AppointmentsService _appointmentsService,
  final RemindersService _remindersService,
  final ProfileService _profileService, {
  DateTime Function()? now,
}) extends Cubit<RemindersState>
    with SubscriptionManagerMixin<RemindersState>, BlocErrorEmitterMixin<RemindersState> {
  this : super(const RemindersState());

  final DateTime Function() _now = now ?? DateTime.now;
  List<Client>? _clients;
  List<Equipment>? _equipment;
  Map<String, Appointment>? _bookings;
  List<Reminder>? _reminders;

  /// Wrapped, because no profile on the phone yet is an answer too.
  ({Profile? profile})? _profile;
  bool _hasFailed = false;

  void init() {
    subscribe(#clients, _clientsService.watchClients(), (clients) {
      _clients = clients;
      _emitData();
    }, onError: _onError);
    subscribe(#equipment, _equipmentService.watchAll(), (equipment) {
      _equipment = equipment;
      _emitData();
    }, onError: _onError);
    subscribe(#bookings, _appointmentsService.watchOpenBookings(), (bookings) {
      _bookings = bookings;
      _emitData();
    }, onError: _onError);
    subscribe(#reminders, _remindersService.watchAll(), (reminders) {
      _reminders = reminders;
      _emitData();
    }, onError: _onError);
    subscribe(#profile, _profileService.watch(), (profile) {
      _profile = (profile: profile);
      _emitData();
    }, onError: _onError);
  }

  /// Writes the switch. What it shows follows the profile stream, not this call.
  /// Does nothing while a write runs: two at once can lose the last choice.
  Future<void> setEnabled({required bool enabled}) async {
    if (state.isSaving) return;
    emit(state.copyWith(isSaving: true));
    try {
      await _profileService.setRemindersEnabled(enabled: enabled);
    } on Exception catch (error) {
      if (isClosed) return;
      emitError(LocalizedException.create(error));
    } finally {
      if (!isClosed) emit(state.copyWith(isSaving: false));
    }
  }

  /// The `undo` action after a client is deleted on its card.
  Future<void> restoreClient(String id) async {
    try {
      await _clientsService.restoreClient(id);
    } on Exception catch (error) {
      if (isClosed) return;
      emitError(LocalizedException.create(error));
    }
  }

  /// No profile is known at once; the rows wait for all five streams.
  void _emitData() {
    final answer = _profile;
    if (isClosed || answer == null) return;
    final profile = answer.profile;
    if (profile == null) {
      emit(
        state.copyWith(
          screen: RemindersScreen.noProfile,
          settings: const Optional.empty(),
          upcoming: const [],
          recent: const [],
        ),
      );
      return;
    }
    final clients = _clients;
    final equipment = _equipment;
    final bookings = _bookings;
    final reminders = _reminders;
    if (clients == null || equipment == null || bookings == null || reminders == null) {
      // A stream that failed may never answer, so no spinner for it.
      emit(state.copyWith(screen: _hasFailed ? RemindersScreen.failed : RemindersScreen.loading));
      return;
    }
    final today = calendarDay(_now());
    final lists = ReminderListItemViewModel.listsFrom(
      profile: profile,
      clients: clients,
      equipment: equipment,
      bookings: bookings,
      reminders: reminders,
      today: today,
    );
    emit(
      state.copyWith(
        screen: RemindersScreen.ready,
        settings: Optional(RemindersSettingsViewModel.fromDomain(profile, today: today)),
        upcoming: lists.upcoming,
        recent: lists.recent,
      ),
    );
  }

  void _onError(Object error, StackTrace stackTrace) {
    if (isClosed) return;
    _hasFailed = true;
    // After the first answer the screen stays as it is.
    if (state.screen == RemindersScreen.loading) {
      emit(state.copyWith(screen: RemindersScreen.failed));
    }
    emitError(LocalizedException.create(error));
  }
}
