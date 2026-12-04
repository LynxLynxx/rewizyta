import 'package:rewizyta_models/rewizyta_models.dart';

/// Equipment at the clients, with the outbox rows for it.
abstract interface class EquipmentRepository() {
  /// All live equipment, for the status of every client on the list.
  Stream<List<Equipment>> watchAll();

  /// The client's live equipment in the order it was added; with
  /// [includeDeleted], the soft-deleted rows too, which the visit history
  /// still names.
  Stream<List<Equipment>> watchByClient(String clientId, {bool includeDeleted = false});

  /// The client's live equipment once, for use inside a transaction.
  Future<List<Equipment>> findByClient(String clientId);

  /// Any equipment by id, soft-deleted included.
  Future<Equipment?> find(String id);

  /// Live equipment of one service type, whose due dates follow its cycle;
  /// with [includeDeleted], the soft-deleted rows too, which still point at
  /// it.
  Future<List<Equipment>> findByServiceType(String serviceTypeId, {bool includeDeleted = false});

  /// Upserts the row and queues it for the push in one transaction.
  Future<void> upsert(Equipment equipment);
}
