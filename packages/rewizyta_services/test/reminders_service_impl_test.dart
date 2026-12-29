import 'dart:async';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:test/test.dart';

/// The real repository; records every write and can fail on one of them.
final class SpyReminders(final RemindersRepository _inner) implements RemindersRepository {
  final written = <String>[];
  String? failOn;

  @override
  Stream<List<Reminder>> watchByClient(String clientId) => _inner.watchByClient(clientId);

  @override
  Stream<List<Reminder>> watchAll() => _inner.watchAll();

  @override
  Future<List<Reminder>> findPendingByClient(String clientId) =>
      _inner.findPendingByClient(clientId);

  @override
  Future<Reminder?> find(String id) => _inner.find(id);

  @override
  Future<void> upsert(Reminder reminder) {
    if (reminder.id == failOn) throw StateError('write failed');
    written.add(reminder.id);
    return _inner.upsert(reminder);
  }
}

void main() {
  final earlier = DateTime.utc(2026, 9);
  final now = DateTime.utc(2026, 10, 22, 12);
  late AppDatabase db;
  late SpyReminders reminders;
  late RemindersServiceImpl service;

  Reminder reminder(
    String id, {
    String clientId = 'c1',
    ReminderKind kind = ReminderKind.due,
    ReminderStatus status = ReminderStatus.pending,
    DateTime? sendAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
  }) => Reminder(
    id: id,
    clientId: clientId,
    kind: kind,
    status: status,
    sendAt: sendAt ?? DateTime.utc(2026, 11),
    phone: '+48601234567',
    body: 'Your service is due soon.',
    createdAt: earlier,
    updatedAt: updatedAt ?? earlier,
    deletedAt: deletedAt,
  );

  Future<void> seed(List<Reminder> rows) async {
    final repository = RemindersRepositoryImpl(db);
    for (final row in rows) {
      await repository.upsert(row);
    }
    await db.delete(db.outbox).go();
  }

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    for (final id in ['c1', 'c2']) {
      await ClientsRepositoryImpl(
        db,
      ).upsert(Client(id: id, name: id, createdAt: earlier, updatedAt: earlier));
    }
    reminders = SpyReminders(RemindersRepositoryImpl(db));
    service = RemindersServiceImpl(reminders, TransactionRunnerImpl(db), now: () => now);
  });

  tearDown(() => db.close());

  group('cancelPending', () {
    test("cancels only the client's pending reminder and writes it once", () async {
      await seed([
        for (final status in ReminderStatus.values) reminder(status.name, status: status),
        reminder('other', clientId: 'c2'),
      ]);

      await service.cancelPending('c1');

      expect(reminders.written, ['pending']);
      for (final status in ReminderStatus.values) {
        expect(
          (await reminders.find(status.name))?.status,
          status == ReminderStatus.pending ? ReminderStatus.cancelled : status,
        );
      }
      expect((await reminders.find('other'))?.status, ReminderStatus.pending);
    });

    test('changes only status and updatedAt and queues the row', () async {
      final original = reminder('r1');
      await seed([original]);

      await service.cancelPending('c1');

      expect(
        await reminders.find('r1'),
        original.copyWith(status: ReminderStatus.cancelled, updatedAt: now),
      );
      final entry = await db.select(db.outbox).getSingle();
      expect(entry.entityId, 'r1');
      expect(
        jsonDecode(entry.payload),
        allOf(
          containsPair('status', 'cancelled'),
          containsPair('phone', original.phone),
          containsPair('body', original.body),
        ),
      );
    });

    test('stamps past a row that is not older than this clock', () async {
      final ahead = now.add(const Duration(hours: 1));
      await seed([reminder('same', updatedAt: now), reminder('ahead', updatedAt: ahead)]);

      await service.cancelPending('c1');

      const tick = Duration(microseconds: 1);
      expect((await reminders.find('same'))?.updatedAt, now.add(tick));
      expect((await reminders.find('ahead'))?.updatedAt, ahead.add(tick));
    });

    test("joins the caller's transaction", () async {
      await seed([reminder('r1')]);

      await expectLater(
        TransactionRunnerImpl(db).run(() async {
          await service.cancelPending('c1');
          throw StateError('caller failed');
        }),
        throwsStateError,
      );

      expect((await reminders.find('r1'))?.status, ReminderStatus.pending);
      expect(await db.select(db.outbox).get(), isEmpty);
    });

    test('writes nothing when one of the rows fails', () async {
      await seed([reminder('r1'), reminder('r2', sendAt: DateTime.utc(2026, 10))]);
      reminders.failOn = 'r2';

      await expectLater(service.cancelPending('c1'), throwsStateError);

      expect(reminders.written, ['r1']);
      expect((await reminders.find('r1'))?.status, ReminderStatus.pending);
      expect(await db.select(db.outbox).get(), isEmpty);
    });
  });

  test('watchAll and watchByClient skip deleted rows, sort and emit after a cancel', () async {
    await seed([
      reminder('old', sendAt: DateTime.utc(2026, 9), status: ReminderStatus.sent),
      reminder('new', sendAt: DateTime.utc(2026, 12)),
      reminder('other', clientId: 'c2', sendAt: DateTime.utc(2026, 10)),
      reminder('gone', deletedAt: earlier),
    ]);
    List<(String, ReminderStatus)> rows(List<Reminder> list) => [
      for (final r in list) (r.id, r.status),
    ];
    final all = StreamIterator(service.watchAll());
    final byClient = StreamIterator(service.watchByClient('c1'));
    addTearDown(all.cancel);
    addTearDown(byClient.cancel);
    await all.moveNext();
    await byClient.moveNext();
    expect(rows(all.current), [
      ('new', ReminderStatus.pending),
      ('other', ReminderStatus.pending),
      ('old', ReminderStatus.sent),
    ]);
    expect(rows(byClient.current), [
      ('new', ReminderStatus.pending),
      ('old', ReminderStatus.sent),
    ]);

    await service.cancelPending('c1');

    await all.moveNext();
    await byClient.moveNext();
    expect(rows(all.current), [
      ('new', ReminderStatus.cancelled),
      ('other', ReminderStatus.pending),
      ('old', ReminderStatus.sent),
    ]);
    expect(rows(byClient.current), [
      ('new', ReminderStatus.cancelled),
      ('old', ReminderStatus.sent),
    ]);
  });
}
