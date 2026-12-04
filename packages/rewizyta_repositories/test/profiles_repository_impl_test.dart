import 'package:drift/native.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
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
}
