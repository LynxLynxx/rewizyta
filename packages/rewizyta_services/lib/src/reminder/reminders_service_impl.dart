import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:rewizyta_services/src/common/stamp_after.dart';
import 'package:rewizyta_services/src/reminder/reminders_service.dart';

final class RemindersServiceImpl(
  final RemindersRepository _reminders,
  final TransactionRunner _transaction, {
  DateTime Function()? now,
}) implements RemindersService {
  final DateTime Function() _now = now ?? DateTime.timestamp;

  @override
  Stream<List<Reminder>> watchByClient(String clientId) => _reminders.watchByClient(clientId);

  @override
  Stream<List<Reminder>> watchAll() => _reminders.watchAll();

  @override
  Future<void> cancelPending(String clientId) => _transaction.run(() async {
    final now = _now();
    for (final reminder in await _reminders.findPendingByClient(clientId)) {
      await _reminders.upsert(
        reminder.copyWith(
          status: ReminderStatus.cancelled,
          updatedAt: stampAfter(reminder.updatedAt, now),
        ),
      );
    }
  });
}
