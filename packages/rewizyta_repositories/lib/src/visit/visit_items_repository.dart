import 'package:rewizyta_models/rewizyta_models.dart';

/// What each visit serviced, with the outbox rows for it.
abstract interface class VisitItemsRepository() {
  /// Every item of the visit, soft-deleted ones included: a visit holds one
  /// row per equipment, so re-ticking an item must restore its old row.
  Future<List<VisitItem>> findByVisit(String visitId);

  /// The live items of the client's visits. Items of a deleted visit are
  /// included; match them against the live visits.
  Stream<List<VisitItem>> watchByClient(String clientId);

  /// The live items of every live visit: what the monthly summary counts per
  /// service.
  Stream<List<VisitItem>> watchAll();

  /// Upserts the row and queues it for the push in one transaction.
  Future<void> upsert(VisitItem item);
}
