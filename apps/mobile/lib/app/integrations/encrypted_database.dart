import 'dart:math';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sqlite3/common.dart';

const databaseKeyName = 'database.key';

QueryExecutor openEncryptedDatabase({FlutterSecureStorage storage = const FlutterSecureStorage()}) {
  return LazyDatabase(() async {
    var key = await storage.read(key: databaseKeyName);
    if (key == null) {
      final random = Random.secure();
      key = [for (var i = 0; i < 32; i++) random.nextInt(256).toRadixString(16).padLeft(2, '0')]
          .join();
      await storage.write(key: databaseKeyName, value: key);
    }
    return driftDatabase(
      name: 'rewizyta',
      native: DriftNativeOptions(setup: _setup(key)),
    );
  });
}

void Function(CommonDatabase) _setup(String key) => (db) {
  db.execute('PRAGMA key = "x\'$key\'"');
  if (db.select('PRAGMA cipher_version').isEmpty) throw StateError('SQLCipher is missing');
};
