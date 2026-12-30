import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rewizyta_blocs/src/common/bloc_error_emitter_mixin.dart';
import 'package:rewizyta_blocs/src/common/bloc_signal_emitter_mixin.dart';
import 'package:rewizyta_blocs/src/contacts_import/contacts_import_signal.dart';
import 'package:rewizyta_blocs/src/contacts_import/contacts_import_state.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// Adds ticked phone contacts as clients.
class ContactsImportCubit(
  final ContactsService _contactsService,
  final ClientsService _clientsService,
) extends Cubit<ContactsImportState>
    with
        BlocErrorEmitterMixin<ContactsImportState>,
        BlocSignalEmitterMixin<ContactsImported, ContactsImportState> {
  this : super(const ContactsImportState());

  /// The rows shown, each under its contact.
  Map<PickedContact, ContactsImportRowViewModel> _rows = const {};

  Future<void> init() async {
    try {
      final contacts = await _contactsService.listContacts();
      if (isClosed) return;
      if (contacts == null) {
        emit(state.copyWith(status: ContactsImportStatus.denied));
        return;
      }
      final clients = await _clientsService.watchClients().first;
      if (isClosed) return;
      _rows = ContactsImportRowViewModel.fromDomain(contacts, clients);
      emit(state.copyWith(status: ContactsImportStatus.ready, rows: [..._rows.values]));
    } on Exception catch (error) {
      if (isClosed) return;
      emit(state.copyWith(status: ContactsImportStatus.failed));
      emitError(LocalizedException.create(error));
    }
  }

  /// Ignored for a row that is in the book, and while saving.
  void toggle(String phone) {
    if (state.saving == ContactsImportSaving.saving) return;
    if (!state.rows.any((row) => row.phone == phone && !row.isInBook)) return;
    final selected = {...state.selected};
    if (!selected.remove(phone)) selected.add(phone);
    emit(state.copyWith(selected: selected, saving: ContactsImportSaving.idle));
  }

  /// `importContacts` with the ticked ones, then [ContactsImported].
  Future<void> submit() async {
    if (state.saving == ContactsImportSaving.saving || state.selected.isEmpty) return;
    emit(state.copyWith(saving: ContactsImportSaving.saving));
    try {
      final count = await _clientsService.importContacts([
        for (final MapEntry(key: contact, value: row) in _rows.entries)
          if (state.selected.contains(row.phone)) contact,
      ]);
      // In the background, and whether or not the sheet is still open.
      unawaited(_clientsService.locateClients());
      if (isClosed) return;
      // The state stays saving: the sheet closes, and a tap on the way out must not
      // import again.
      emitSignal(ContactsImported(count: count));
    } on Exception catch (error) {
      if (isClosed) return;
      emit(state.copyWith(saving: ContactsImportSaving.failed));
      emitError(LocalizedException.create(error));
    }
  }
}
