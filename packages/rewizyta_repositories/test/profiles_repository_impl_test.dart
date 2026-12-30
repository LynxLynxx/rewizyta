import 'package:drift/native.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';
import 'package:test/test.dart';

import 'helpers/fixtures.dart';

void main() {
  late AppDatabase db;
  late ProfilesRepositoryImpl profiles;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    profiles = ProfilesRepositoryImpl(db);
  });

  tearDown(() => db.close());

  test('watch is null before the first pull, then the pulled profile', () async {
    expect(await profiles.watch().first, isNull);

    await SyncRepositoryImpl(db).applyPulled({
      'profiles': [profileJson()],
    });

    final profile = await profiles.watch().first;
    expect(profile?.userId, 'u1');
    expect(profile?.businessName, 'Kominiarstwo Nowak');
    expect(profile?.workEnd, '16:00:00');
    expect(profile?.homeLat, 52.23);
  });

  test('upsert replaces the profile and queues it for the push', () async {
    await SyncRepositoryImpl(db).applyPulled({
      'profiles': [profileJson()],
    });
    final pulled = (await profiles.watch().first)!;

    await profiles.upsert(
      pulled.copyWith(
        businessName: const Optional('Kominiarstwo Kowalski'),
        smsTemplate: 'Dzień dobry {imie}',
        reminderOffsetsDays: [14, 3],
        workStart: '07:30:00',
        updatedAt: DateTime.utc(2026, 12, 9, 10),
      ),
    );

    final saved = (await profiles.watch().first)!;
    expect(saved.businessName, 'Kominiarstwo Kowalski');
    expect(saved.reminderOffsetsDays, [14, 3]);
    expect(saved.workStart, '07:30:00');
    // What the settings editor does not own stays as pulled.
    expect(saved.smsBalance, pulled.smsBalance);
    expect(saved.homeLat, pulled.homeLat);
    final entry = await (db.select(
      db.outbox,
    )..where((o) => o.entity.equals('profiles'))).getSingle();
    expect(entry.entityId, 'u1');
    expect(
      entry.payload,
      allOf(
        contains('"business_name":"Kominiarstwo Kowalski"'),
        contains('"reminder_offsets_days":[14,3]'),
        contains('"work_start":"07:30:00"'),
      ),
    );
  });

  test('upsert keeps automatic reminders turned off, in the row and the push', () async {
    await SyncRepositoryImpl(db).applyPulled({
      'profiles': [profileJson()],
    });
    final pulled = (await profiles.watch().first)!;

    await profiles.upsert(
      pulled.copyWith(remindersEnabled: false, updatedAt: DateTime.utc(2026, 12, 29, 10)),
    );

    expect((await profiles.watch().first)!.remindersEnabled, isFalse);
    final entry = await (db.select(
      db.outbox,
    )..where((o) => o.entity.equals('profiles'))).getSingle();
    expect(entry.payload, contains('"reminders_enabled":false'));
  });
}
