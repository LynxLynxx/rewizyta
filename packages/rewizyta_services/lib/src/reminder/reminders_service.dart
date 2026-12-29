import 'package:rewizyta_models/rewizyta_models.dart';

/// The SMS reminders on this phone. The server creates and sends the
/// automatic ones; the app shows them and may cancel one that is pending.
abstract interface class RemindersService() {
  /// The client's live reminders, latest first, every kind and status.
  Stream<List<Reminder>> watchByClient(String clientId);

  /// Every live reminder, latest first.
  Stream<List<Reminder>> watchAll();

  /// Cancels every pending reminder of the client and queues the changes
  /// for the server. Sent, delivered, failed and cancelled ones stay.
  /// Joins the caller's transaction when there is one.
  Future<void> cancelPending(String clientId);
}
