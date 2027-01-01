import 'package:rewizyta_models/rewizyta_models.dart';

/// Client bookkeeping. Validates, stamps timestamps and ids, and delegates
/// persistence to the repository.
abstract interface class ClientsService() {
  /// Live, non-deleted clients in Polish alphabetical order.
  Stream<List<Client>> watchClients();

  /// One client as it changes. Emits [ClientNotFoundException] as an error
  /// while the id is unknown.
  Stream<Client> watchClient(String id);

  Future<Client> getClient(String id);

  /// Every live client with this number, typed any way [saveClient] takes it,
  /// in Polish alphabetical order; empty when it is not a phone number.
  Future<List<Client>> findByPhone(String phone);

  /// Creates (no [id]) or updates a client. The phone is typed the way people
  /// write it (`601 234 567`, `0048 601…`, `+48 601…`) and stored as E.164.
  /// Throws [ClientValidationException] when the name is empty or the phone
  /// is not a number. An update keeps the contact link, and the coordinates
  /// while the address stays the same (a new address has to be geocoded
  /// again).
  ///
  /// A null [remindersEnabled] keeps the stored value, and is true for a new
  /// client. A client saved with it off has its pending reminders cancelled in
  /// the same transaction; turning it on creates nothing.
  Future<Client> saveClient({
    String? id,
    required String name,
    String? phone,
    String? addressLine,
    String? town,
    String? postalCode,
    String? note,
    bool? remindersEnabled,
  });

  /// [saveClient] and the client's equipment in one transaction, as the form
  /// shows them: a draft with an id updates that row, one without adds a row,
  /// and live equipment missing from [equipment] is soft-deleted. Drafts with
  /// a [EquipmentDraft.lastVisitAt] are recorded as visits, one per day, so
  /// the due dates stay derived.
  Future<Client> saveClientWithEquipment({
    String? id,
    required String name,
    String? phone,
    String? addressLine,
    String? town,
    String? postalCode,
    String? note,
    bool? remindersEnabled,
    required List<EquipmentDraft> equipment,
  });

  /// Adds each of [contacts] as a client without equipment, in one
  /// transaction, and returns how many were added. A contact whose phone,
  /// as E.164, a live client or an earlier contact of the list already has
  /// is skipped. Throws [ClientValidationException] as [saveClient] does,
  /// and then adds nothing.
  Future<int> importContacts(List<PickedContact> contacts);

  /// Looks up and saves the coordinates of live clients that have an address
  /// and none yet. Never awaited by the UI: the client form calls it after a
  /// save, Dziś when it opens and on resume. Never throws an [Exception].
  Future<void> locateClients();

  /// Soft-deletes the client and cancels its pending reminders, both or
  /// neither.
  Future<void> deleteClient(String id);

  /// Undoes [deleteClient], except that the cancelled reminders stay
  /// cancelled.
  Future<void> restoreClient(String id);
}
