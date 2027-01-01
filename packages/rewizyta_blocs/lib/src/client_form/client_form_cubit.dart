import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rewizyta_blocs/src/client_form/client_form_state.dart';
import 'package:rewizyta_blocs/src/common/bloc_error_emitter_mixin.dart';
import 'package:rewizyta_blocs/src/common/bloc_signal_emitter_mixin.dart';
import 'package:rewizyta_blocs/src/common/subscription_manager_mixin.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// Add (`init(null)`) or edit (`init(id)`) a client and its equipment.
class ClientFormCubit(
  final ClientsService _clientsService,
  final EquipmentService _equipmentService,
  final CatalogService _catalogService,
  final ContactsService _contactsService, {
  DateTime Function()? now,
}) extends Cubit<ClientFormState>
    with
        BlocErrorEmitterMixin<ClientFormState>,
        BlocSignalEmitterMixin<ClientFormSaved, ClientFormState>,
        // Last, so close() cancels the streams before the error channel shuts.
        SubscriptionManagerMixin<ClientFormState> {
  this : super(const ClientFormState());

  final DateTime Function() _now = now ?? DateTime.now;
  String? _id;
  int _nextRowKey = 0;
  bool _isPickingContact = false;

  /// A new form opened before the catalogue exists (a signed-in phone whose
  /// first sync is still running) gets its first row when the types arrive.
  bool _needsFirstRow = false;

  Future<void> init(String? id) async {
    _id = id;
    emit(state.copyWith(isEditing: id != null, isLoading: true));
    try {
      await _catalogService.ensureDefaults();
      final serviceTypes = await _catalogService.watchServiceTypes().first;
      if (isClosed) return;
      emit(
        state.copyWith(serviceTypes: serviceTypes.map(ServiceTypeViewModel.fromDomain).toList()),
      );
      // Later changes too: the first sync may bring the catalogue while the
      // form is open.
      subscribe(
        #serviceTypes,
        _catalogService.watchServiceTypes(),
        _onServiceTypes,
        onError: (Object error) {
          if (!isClosed) emitError(LocalizedException.create(error));
        },
      );
      if (id == null) {
        final row = _newRow();
        _needsFirstRow = row == null;
        emit(state.copyWith(isLoading: false, equipment: [?row]));
        return;
      }
      final client = await _clientsService.getClient(id);
      final equipment = await _equipmentService.findByClient(id);
      if (isClosed) return;
      emit(
        state.copyWith(
          isLoading: false,
          name: client.name,
          phone: client.phone == null ? '' : formatPhone(client.phone!),
          addressLine: client.addressLine ?? '',
          postalCode: client.postalCode ?? '',
          town: client.town ?? '',
          note: client.note ?? '',
          remindersEnabled: client.remindersEnabled,
          equipment: equipment.map(_savedRow).toList(),
        ),
      );
    } on Exception catch (error) {
      if (isClosed) return;
      emitError(LocalizedException.create(error));
    }
  }

  /// Any edit clears the last validation error.
  void update({
    String? name,
    String? phone,
    String? addressLine,
    String? postalCode,
    String? town,
    String? note,
    bool? remindersEnabled,
  }) {
    emit(
      state.copyWith(
        name: name,
        phone: phone,
        addressLine: addressLine,
        postalCode: postalCode,
        town: town,
        note: note,
        remindersEnabled: remindersEnabled,
        error: const Optional.empty(),
      ),
    );
  }

  /// Fills the name, phone and address from a contact the user picks,
  /// replacing what was typed (a field the contact lacks is emptied). Backing
  /// out of the picker changes nothing; a second tap while it opens is ignored,
  /// since the plugin cannot run two pickers or permission prompts at once.
  Future<void> pickContact() async {
    if (_isPickingContact) return;
    _isPickingContact = true;
    try {
      final isAllowed = await _contactsService.requestPermission();
      if (isClosed) return;
      if (!isAllowed) {
        emitError(const LocalizedContactsPermissionDeniedException());
        return;
      }
      final contact = (await _contactsService.pickContact())?.withinLimits();
      if (isClosed || contact == null) return;
      emit(
        state.copyWith(
          name: contact.name,
          phone: contact.phone ?? '',
          addressLine: contact.addressLine ?? '',
          postalCode: contact.postalCode ?? '',
          town: contact.town ?? '',
          error: const Optional.empty(),
          fieldsVersion: state.fieldsVersion + 1,
        ),
      );
    } on Exception catch (error) {
      if (isClosed) return;
      emitError(LocalizedException.create(error));
    } finally {
      _isPickingContact = false;
    }
  }

  void addEquipment() {
    final row = _newRow();
    if (row != null) emit(state.copyWith(equipment: [...state.equipment, row]));
  }

  void updateEquipment(int rowKey, {String? serviceTypeId, String? label, String? lastVisit}) {
    emit(
      state.copyWith(
        equipment: [
          for (final row in state.equipment)
            if (row.rowKey == rowKey)
              _row(
                rowKey: rowKey,
                id: row.id,
                serviceTypeId: serviceTypeId ?? row.serviceTypeId,
                label: label ?? row.label,
                lastVisit: lastVisit ?? row.lastVisit,
                isLastVisitLocked: row.isLastVisitLocked,
              )
            else
              row,
        ],
      ),
    );
  }

  /// Only leaves the form; a saved row is soft-deleted when the form is saved.
  void removeEquipment(int rowKey) {
    emit(
      state.copyWith(
        equipment: state.equipment.where((row) => row.rowKey != rowKey).toList(),
      ),
    );
  }

  /// The "Cofnij" on the snackbar after [removeEquipment]. The snackbar can
  /// outlive the page.
  void restoreEquipment(ClientFormEquipmentRow row, int index) {
    if (isClosed) return;
    emit(
      state.copyWith(
        equipment: [...state.equipment]..insert(index.clamp(0, state.equipment.length), row),
      ),
    );
  }

  Future<void> save() async {
    if (!state.canSave) return;
    emit(state.copyWith(isSaving: true));
    try {
      final client = await _clientsService.saveClientWithEquipment(
        id: _id,
        name: state.name,
        phone: state.phone,
        addressLine: state.addressLine,
        postalCode: state.postalCode,
        town: state.town,
        note: state.note,
        remindersEnabled: state.remindersEnabled,
        equipment: [
          for (final row in state.equipment)
            EquipmentDraft(
              id: row.id,
              serviceTypeId: row.serviceTypeId,
              label: row.label,
              lastVisitAt: row.isLastVisitLocked ? null : parseDate(row.lastVisit),
            ),
        ],
      );
      // In the background, and whether or not the form is still open.
      unawaited(_clientsService.locateClients());
      if (isClosed) return;
      emit(state.copyWith(isSaving: false));
      emitSignal(ClientFormSaved(id: client.id, created: _id == null));
    } on ClientValidationException catch (exception) {
      if (isClosed) return;
      emit(state.copyWith(isSaving: false, error: Optional(exception.error)));
    } on Exception catch (error) {
      if (isClosed) return;
      emit(state.copyWith(isSaving: false));
      emitError(LocalizedException.create(error));
    }
  }

  void _onServiceTypes(List<ServiceType> serviceTypes) {
    if (isClosed) return;
    emit(
      state.copyWith(serviceTypes: serviceTypes.map(ServiceTypeViewModel.fromDomain).toList()),
    );
    if (!_needsFirstRow) return;
    final row = _newRow();
    if (row == null) return;
    _needsFirstRow = false;
    emit(state.copyWith(equipment: [row]));
  }

  /// A row on the first service type a picker may offer, or null without one.
  ClientFormEquipmentRow? _newRow() {
    final type = state.serviceTypes.where((type) => !type.isArchived).firstOrNull;
    if (type == null) return null;
    return _row(rowKey: _nextRowKey++, serviceTypeId: type.id);
  }

  ClientFormEquipmentRow _savedRow(Equipment equipment) => _row(
    rowKey: _nextRowKey++,
    id: equipment.id,
    serviceTypeId: equipment.serviceTypeId,
    label: equipment.label ?? '',
    lastVisit: equipment.lastVisitAt == null ? '' : formatDate(equipment.lastVisitAt!),
    isLastVisitLocked: equipment.lastVisitAt != null,
  );

  ClientFormEquipmentRow _row({
    required int rowKey,
    required String serviceTypeId,
    String? id,
    String label = '',
    String lastVisit = '',
    bool isLastVisitLocked = false,
  }) {
    final today = calendarDay(_now());
    final error = isLastVisitLocked ? null : LastVisitError.of(lastVisit, today);
    final lastVisitDate = error == null ? parseDate(lastVisit) : null;
    final type = state.serviceTypes.where((type) => type.id == serviceTypeId).firstOrNull;
    final next = lastVisitDate == null || type == null
        ? null
        : nextDue(lastVisitDate, type.cycleMonths);
    return ClientFormEquipmentRow(
      rowKey: rowKey,
      id: id,
      serviceTypeId: serviceTypeId,
      label: label,
      lastVisit: lastVisit,
      isLastVisitLocked: isLastVisitLocked,
      lastVisitError: error,
      nextDueLabel: next == null ? null : formatDate(next),
      status: next == null ? null : DueStatusViewModel.fromDate(next, today),
    );
  }
}
