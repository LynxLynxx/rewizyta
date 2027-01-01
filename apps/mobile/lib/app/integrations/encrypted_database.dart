import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:rewizyta/app/integrations/secure_auth_storage.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:sqlite3/common.dart';
import 'package:sqlite3/sqlite3.dart';

/// Name of the database key in the platform keystore: 64 hex characters,
/// 256 random bits, used as SQLCipher's raw key.
const databaseKeyName = 'database.key';

/// Set in the keystore when a database whose key is lost is deleted, until
/// `DatabaseResetNotice` has told the technician.
const databaseResetKey = 'database.reset';

/// SQLite's "file is not a database": what a wrong key reads as.
const _notADatabase = 26;

/// The app's database (`rewizyta.sqlite` in the documents directory),
/// encrypted with the key in [storage]. Opens on first use. Creates the key
/// for a new database, encrypts a plain one once, and starts empty when the
/// key for an existing one is lost.
QueryExecutor openEncryptedDatabase({FlutterSecureStorage storage = deviceStorage}) {
  return LazyDatabase(() async {
    final file = await _databaseFile();
    final key = await _prepare(file, storage);
    return driftDatabase(
      name: 'rewizyta',
      native: DriftNativeOptions(databasePath: () async => file.path, setup: _setup(key)),
    );
  });
}

/// The same database for a second reader, the caller card: the file is opened
/// read-only, and whatever fails, neither it nor the keystore is changed. A
/// missing key or file, a key that does not fit and a plain file throw
/// [DatabaseEncryptionException]; so does a lock held for more than a second.
QueryExecutor openEncryptedDatabaseForReading({FlutterSecureStorage storage = deviceStorage}) {
  return LazyDatabase(() async {
    final file = await _databaseFile();
    // Before the keystore: on Android a first read can generate its wrapping keys.
    if (!file.existsSync()) {
      throw const DatabaseEncryptionException(DatabaseEncryptionError.unreadable);
    }
    final key = await storage.read(key: databaseKeyName);
    if (key == null) {
      throw const DatabaseEncryptionException(DatabaseEncryptionError.unreadable);
    }
    _requireKey(key);
    final db = _guarded(DatabaseEncryptionError.unreadable, () {
      final db = sqlite3.open(file.path, mode: OpenMode.readOnly);
      try {
        _applyKey(db, key, busyTimeout: 1000);
        db.select('SELECT count(*) FROM sqlite_master');
      } on Object {
        db.close();
        rethrow;
      }
      return db;
    });
    // Drift's version check stays on: it throws on another schema version, as
    // nothing can be migrated here.
    return NativeDatabase.opened(db);
  });
}

Future<File> _databaseFile() async {
  final directory = await getApplicationDocumentsDirectory();
  return File('${directory.path}/rewizyta.sqlite');
}

void _requireKey(String stored) {
  if (!RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(stored)) {
    throw const DatabaseEncryptionException(DatabaseEncryptionError.malformedKey);
  }
}

/// Leaves [file] absent or readable with the returned key. Deletes it only when
/// its key is lost; every other failure throws and leaves the data alone.
Future<String> _prepare(File file, FlutterSecureStorage storage) async {
  // A keystore that can't answer throws here, before the file is touched.
  final stored = await storage.read(key: databaseKeyName);
  if (stored != null) _requireKey(stored);
  if (!file.existsSync()) return stored ?? await _createKey(storage);

  // Before any lost-key logic: a plain file read with a key looks like a wrong key.
  if (_isPlain(file)) {
    final key = stored ?? await _createKey(storage);
    // The data depends on a new key from the rename on: give Android's
    // background apply() time to write it first.
    if (stored == null) await Future<void>.delayed(const Duration(seconds: 1));
    _encrypt(file, key);
    return key;
  }
  if (stored != null && _isReadable(file, stored)) return stored;

  // Before the delete: a kill in between must not lose the notice.
  await storage.write(key: databaseResetKey, value: 'due');
  _delete(file);
  return stored ?? await _createKey(storage);
}

Future<String> _createKey(FlutterSecureStorage storage) async {
  final random = Random.secure();
  final key = [
    for (var i = 0; i < 32; i++) random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
  // Stored before any data is encrypted with it.
  // shortcut: Android's plugin persists with apply(), so write can return before
  // the key is on disk. A kill in that window loses the key, and after a plain
  // file was encrypted with it, all the data. The one-second wait there only
  // narrows it; move to a committing write before released data is encrypted.
  await storage.write(key: databaseKeyName, value: key);
  return key;
}

bool _isPlain(File file) {
  final reader = file.openSync();
  try {
    return String.fromCharCodes(reader.readSync(15)) == 'SQLite format 3';
  } finally {
    reader.closeSync();
  }
}

/// False only when [key] does not open [file].
bool _isReadable(File file, String key) {
  try {
    _guarded(DatabaseEncryptionError.unreadable, () {
      // Read-write, so that a journal left by a killed process is rolled back.
      final db = sqlite3.open(file.path, mode: OpenMode.readWrite);
      try {
        _applyKey(db, key);
        db.select('SELECT count(*) FROM sqlite_master');
      } finally {
        db.close();
      }
    });
    return true;
  } on DatabaseEncryptionException catch (e) {
    if (e.resultCode == _notADatabase) return false;
    rethrow;
  }
}

/// Replaces the plain [file] with an encrypted copy. The rename comes last, so
/// an interrupted run leaves the plain file, and the next open starts again.
void _encrypt(File file, String key) {
  final temporary = File('${file.path}.tmp');
  _delete(temporary);
  _guarded(DatabaseEncryptionError.encryptionFailed, () {
    // With create: ATTACH takes the connection's open flags, and the copy is new.
    final db = sqlite3.open(file.path);
    try {
      _requireCipher(db);
      // The first read also rolls back a journal, before the sidecars go.
      final version = db.userVersion;
      final path = temporary.path.replaceAll("'", "''");
      db
        ..execute("ATTACH DATABASE '$path' AS encrypted KEY \"x'$key'\"")
        ..execute("SELECT sqlcipher_export('encrypted')")
        // The export does not copy it.
        ..execute('PRAGMA encrypted.user_version = $version')
        ..execute('DETACH DATABASE encrypted');
    } finally {
      db.close();
    }
  });
  // A plain journal left next to the encrypted file would be replayed into it.
  _deleteSidecars(file);
  temporary.renameSync(file.path);
}

void _delete(File file) {
  // The database last: a journal must not outlive it.
  _deleteSidecars(file);
  if (file.existsSync()) file.deleteSync();
}

void _deleteSidecars(File file) {
  for (final suffix in ['-journal', '-wal', '-shm']) {
    final sidecar = File('${file.path}$suffix');
    if (sidecar.existsSync()) sidecar.deleteSync();
  }
}

/// Top level, so that the callback drift sends to its isolate holds the key
/// text and nothing else.
void Function(CommonDatabase) _setup(String key) =>
    (db) => _guarded(DatabaseEncryptionError.unreadable, () => _applyKey(db, key));

void _applyKey(CommonDatabase db, String key, {int busyTimeout = 5000}) {
  db
    ..execute('PRAGMA key = "x\'$key\'"')
    // Another connection's write is waited for. Not covered: a transaction that
    // reads and then writes can still get "database is locked" at once, because
    // waiting there would be a deadlock. On Linux and in debug builds on Android
    // the wait can end much sooner (likely because the Dart profiler's signals
    // cut SQLite's sleep short); a release build has not been checked.
    ..execute('PRAGMA busy_timeout = $busyTimeout');
  _requireCipher(db);
}

/// Plain SQLite ignores `PRAGMA key` without an error.
void _requireCipher(CommonDatabase db) {
  if (db.select('PRAGMA cipher_version').isEmpty) {
    throw const DatabaseEncryptionException(DatabaseEncryptionError.cipherMissing);
  }
}

/// Runs [body] so that no SqliteException gets out: its text quotes the failed
/// statement, and with it the key.
T _guarded<T>(DatabaseEncryptionError error, T Function() body) {
  try {
    return body();
  } on SqliteException catch (e) {
    throw DatabaseEncryptionException(error, e.resultCode);
  }
}
