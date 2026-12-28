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

  /// The contact behind each row, with the address the row does not show.
  final Map<String, PickedContact> _contacts = {};

  Future<void> init() async {
    try {
      final contacts = await _contactsService.listContacts();
      if (isClosed) return;
      if (contacts == null) {
        emit(state.copyWith(isLoading: false, isDenied: true));
        return;
      }
      final clients = await _clientsService.watchClients().first;
      if (isClosed) return;
      final inBook = {for (final client in clients) ?normalizePhone(client.phone)};
      final rows = <ContactsImportRow>[];
      // The book comes in no order, so of two contacts with one number the
      // first by name wins.
      for (final contact in [...contacts]..sort((a, b) => comparePolish(a.name, b.name))) {
        final phone = normalizePhone(contact.phone);
        if (contact.name.trim().isEmpty || phone == null || !isE164(phone)) continue;
        if (_contacts.containsKey(phone)) continue;
        _contacts[phone] = contact;
        rows.add(
          ContactsImportRow(phone: phone, name: contact.name, isInBook: inBook.contains(phone)),
        );
      }
      emit(state.copyWith(isLoading: false, rows: rows));
    } on Exception catch (error) {
      if (isClosed) return;
      emit(state.copyWith(isLoading: false, isFailed: true));
      emitError(LocalizedException.create(error));
    }
  }

  /// Ignored for a row that is in the book, and while saving.
  void toggle(String phone) {
    if (state.isSaving) return;
    if (!state.rows.any((row) => row.phone == phone && !row.isInBook)) return;
    final selected = {...state.selected};
    if (!selected.remove(phone)) selected.add(phone);
    emit(state.copyWith(selected: selected));
  }

  /// `importContacts` with the ticked ones, then [ContactsImported].
  Future<void> submit() async {
    if (state.isSaving || state.selected.isEmpty) return;
    emit(state.copyWith(isSaving: true));
    try {
      final count = await _clientsService.importContacts([
        for (final row in state.rows)
          if (state.selected.contains(row.phone)) _contacts[row.phone]!,
      ]);
      // In the background, and whether or not the sheet is still open.
      unawaited(_clientsService.locateClients());
      if (isClosed) return;
      // isSaving stays on: the sheet closes, and a tap on the way out must not
      // import again.
      emitSignal(ContactsImported(count: count));
    } on Exception catch (error) {
      if (isClosed) return;
      emit(state.copyWith(isSaving: false));
      emitError(LocalizedException.create(error));
    }
  }
}
