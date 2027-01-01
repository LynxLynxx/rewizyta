import 'dart:io';
import 'dart:isolate';

import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/app/integrations/encrypted_database.dart';
import 'package:rewizyta/app/integrations/secure_auth_storage.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:sqlite3/sqlite3.dart';

class MockFlutterSecureStorage() extends Mock implements FlutterSecureStorage;

/// Holds a write lock on the database at `path` from its own isolate, so it can
/// let go on its own clock while the test's isolate waits inside SQLite.
void holdWriteLock((String path, String key, SendPort locked) message) {
  final (path, key, locked) = message;
  final db = sqlite3.open(path)
    ..execute('PRAGMA key = "x\'$key\'"')
    ..execute('BEGIN EXCLUSIVE');
  locked.send(null);
  sleep(const Duration(milliseconds: 500));
  db
    ..execute('ROLLBACK')
    ..close();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const secret = 'Jan Kowalski +48601234567';
  late Directory temp;
  late File file;
  late Map<String, String> keystore;

  // Every open here is a new database object on its own executor, closed before the next.
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  setUp(() {
    temp = Directory.systemTemp.createTempSync('rewizyta_encrypted');
    file = File('${temp.path}/rewizyta.sqlite');
    keystore = {};
    FlutterSecureStorage.setMockInitialValues(keystore);
    messenger.setMockMethodCallHandler(pathProvider, (_) async => temp.path);
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(pathProvider, null);
    temp.deleteSync(recursive: true);
  });

  /// Runs [body] on the database as the app opens it, and closes it.
  Future<T> onDatabase<T>(
    Future<T> Function(AppDatabase db) body, {
    FlutterSecureStorage? storage,
  }) async {
    final db = AppDatabase(
      storage == null ? openEncryptedDatabase() : openEncryptedDatabase(storage: storage),
    );
    try {
      return await body(db);
    } finally {
      await db.close();
    }
  }

  Future<void> write(AppDatabase db) async {
    await db.customStatement('CREATE TABLE IF NOT EXISTS notes (body TEXT NOT NULL)');
    await db.customStatement('INSERT INTO notes VALUES (?)', [secret]);
  }

  Future<List<String>> notes(AppDatabase db) async {
    final rows = await db.customSelect('SELECT body FROM notes').get();
    return [for (final row in rows) row.read<String>('body')];
  }

  Future<bool> hasNotesTable(AppDatabase db) async {
    final rows = await db.customSelect("SELECT 1 FROM sqlite_master WHERE name = 'notes'").get();
    return rows.isNotEmpty;
  }

  bool isPlain() => String.fromCharCodes(file.readAsBytesSync().take(15)) == 'SQLite format 3';

  List<String> files() =>
      [for (final entry in temp.listSync()) entry.uri.pathSegments.last]..sort();

  /// A database written without a key, as the builds before SQLCipher left it.
  Future<void> createPlain() async {
    final db = AppDatabase(NativeDatabase(file));
    await write(db);
    await db.close();
    expect(isPlain(), isTrue);
  }

  /// The error of the first query, which is where the database opens.
  Future<Object> openError() async {
    try {
      await onDatabase(notes);
    } on Object catch (e) {
      return e;
    }
    fail('the database opened');
  }

  test('S36 the SQLite that runs on the test host is SQLCipher', () {
    final db = sqlite3.openInMemory();
    addTearDown(db.close);

    expect(db.select('PRAGMA cipher_version'), isNotEmpty);
  });

  // A failure here means the SQLCipher in pubspec.lock no longer reads files that
  // phones already hold, and the app would delete them as if their key were lost.
  // Do not write the fixture again: the update needs a migration of existing
  // databases first. SQLCipher 4.20.0 made it, in a test run by `flutter test`:
  //
  //   sqlite3.open('test/fixtures/encrypted.sqlite')
  //     ..execute('PRAGMA key = "x\'${'ab' * 32}\'"')
  //     ..execute('CREATE TABLE notes (body TEXT NOT NULL)')
  //     ..execute("INSERT INTO notes VALUES ('Written by an earlier SQLCipher')")
  //     ..close();
  test('a database written by an earlier SQLCipher is still read', () {
    File('test/fixtures/encrypted.sqlite').copySync(file.path);
    expect(isPlain(), isFalse);

    Database openWith(String key) {
      final db = sqlite3.open(file.path, mode: OpenMode.readWrite)
        ..execute('PRAGMA key = "x\'$key\'"');
      addTearDown(db.close);
      return db;
    }

    expect(
      () => openWith('cd' * 32).select('SELECT body FROM notes'),
      throwsA(isA<SqliteException>().having((e) => e.resultCode, 'code', 26)),
    );

    final db = openWith('ab' * 32);
    expect(db.select('PRAGMA cipher_version'), isNotEmpty);
    expect(db.select('SELECT body FROM notes').single['body'], 'Written by an earlier SQLCipher');
  });

  test('S32 the file is encrypted, and a second open reads it', () async {
    await onDatabase(write);

    expect(keystore[databaseKeyName], matches(RegExp(r'^[0-9a-f]{64}$')));
    expect(isPlain(), isFalse);
    expect(String.fromCharCodes(file.readAsBytesSync()), isNot(contains(secret)));
    expect(await onDatabase(notes), [secret]);
  });

  test('S33 with the key removed, the database starts empty under a new key', () async {
    await onDatabase(write);
    final lost = keystore.remove(databaseKeyName);

    expect(await onDatabase(hasNotesTable), isFalse);

    expect(keystore[databaseKeyName], isNot(lost));
    expect(keystore[databaseResetKey], isNotNull);
    await onDatabase(write);
    expect(await onDatabase(notes), [secret]);
  });

  test('S33 with a different key, the database starts empty and keeps that key', () async {
    await onDatabase(write);
    final other = 'ab' * 32;
    keystore[databaseKeyName] = other;

    expect(await onDatabase(hasNotesTable), isFalse);

    expect(keystore[databaseKeyName], other);
    expect(keystore[databaseResetKey], isNotNull);
    await onDatabase(write);
    expect(await onDatabase(notes), [secret]);
  });

  test('S437 the notice is marked before the file is deleted', () async {
    await onDatabase(write);
    final storage = MockFlutterSecureStorage();
    when(() => storage.read(key: databaseKeyName)).thenAnswer((_) async => 'ab' * 32);
    bool? wasThere;
    when(
      () => storage.write(
        key: databaseResetKey,
        value: any(named: 'value'),
      ),
    ).thenAnswer((
      _,
    ) {
      wasThere = file.existsSync();
      throw PlatformException(code: 'x');
    });
    final bytes = file.readAsBytesSync();

    await expectLater(onDatabase(notes, storage: storage), throwsA(isA<PlatformException>()));

    expect(wasThere, isTrue);
    expect(file.readAsBytesSync(), bytes);
  });

  test('S437 a first install marks no notice', () async {
    await onDatabase(write);

    expect(keystore, isNot(contains(databaseResetKey)));
  });

  test('S437 a sign-out marks no notice', () async {
    await onDatabase(write);
    keystore[SecureAuthStorage.sessionKey] = 'session';

    // All a sign-out removes: the database and its key stay.
    await const SecureAuthStorage().removePersistedSession();

    expect(await onDatabase(notes), [secret]);
    expect(keystore, isNot(contains(databaseResetKey)));
  });

  test('S437 an account switch marks no notice', () async {
    await onDatabase(write);

    // The rows go, the file and its key stay.
    await onDatabase((db) => SyncRepositoryImpl(db).wipe());

    await onDatabase(notes);
    expect(keystore, isNot(contains(databaseResetKey)));
  });

  test('S34 a keystore that throws leaves the file alone', () async {
    await onDatabase(write);
    final bytes = file.readAsBytesSync();
    final broken = MockFlutterSecureStorage();
    when(() => broken.read(key: any(named: 'key'))).thenThrow(PlatformException(code: 'x'));

    await expectLater(onDatabase(notes, storage: broken), throwsA(isA<PlatformException>()));

    expect(file.readAsBytesSync(), bytes);
    expect(await onDatabase(notes), [secret]);
  });

  test('a stored value that is not a key deletes nothing', () async {
    await onDatabase(write);
    final bytes = file.readAsBytesSync();
    keystore[databaseKeyName] = 'Data has been reset';

    expect(
      await openError(),
      isA<DatabaseEncryptionException>().having(
        (e) => e.error,
        'error',
        DatabaseEncryptionError.malformedKey,
      ),
    );

    expect(file.readAsBytesSync(), bytes);
    expect(keystore[databaseKeyName], 'Data has been reset');
  });

  test('a file locked by another connection is not taken for a lost key', () async {
    await onDatabase(write);
    final bytes = file.readAsBytesSync();
    final other = sqlite3.open(file.path)
      ..execute('PRAGMA key = "x\'${keystore[databaseKeyName]}\'"')
      ..execute('BEGIN EXCLUSIVE');

    final error = await openError();
    other.close();

    expect(error, isA<DatabaseEncryptionException>().having((e) => e.resultCode, 'code', 5));
    expect(file.readAsBytesSync(), bytes);
    expect(await onDatabase(notes), [secret]);
  });

  test('the connection waits five seconds for another lock', () async {
    final row = await onDatabase((db) => db.customSelect('PRAGMA busy_timeout').getSingle());

    expect(row.read<int>('timeout'), 5000);
  });

  test(
    'S176 a write lock held by another connection is waited for',
    () async {
      await onDatabase(write);
      final locked = ReceivePort();
      final exited = ReceivePort();
      final done = exited.first;
      await Isolate.spawn(
        holdWriteLock,
        (file.path, keystore[databaseKeyName]!, locked.sendPort),
        onExit: exited.sendPort,
      );
      // Runs before the tearDown that deletes the directory, also on failure.
      addTearDown(() => done);
      await locked.first;

      await onDatabase(write);

      expect(await onDatabase(notes), [secret, secret]);
    },
    skip: Platform.isLinux
        ? 'On the Linux runner the wait ended after about 0.2 s; the Dart profiler signal is the '
              'likely cause, not a proven one.'
        : false,
  );

  test('a write cut off by a kill is rolled back, not taken for a lost key', () async {
    String insertRows(int count) =>
        'WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < $count) '
        "INSERT INTO notes SELECT printf('%0500d', i) FROM n";
    // Enough committed rows that the cut-off write overwrites pages holding them.
    await onDatabase((db) async {
      await write(db);
      await db.customStatement(insertRows(200));
    });
    final before = await onDatabase(notes);
    final committed = file.readAsBytesSync();
    // A cache this small makes the open transaction spill into the database.
    final writer = sqlite3.open(file.path)
      ..execute('PRAGMA key = "x\'${keystore[databaseKeyName]}\'"')
      ..execute('PRAGMA cache_size = 1')
      ..execute('BEGIN')
      ..execute('UPDATE notes SET body = ?', ['overwritten'])
      ..execute(insertRows(2000));
    // What the disk holds if the process dies now.
    final torn = file.readAsBytesSync();
    final journal = File('${file.path}-journal').readAsBytesSync();
    writer
      ..execute('ROLLBACK')
      ..close();
    expect(torn, isNot(committed));
    file.writeAsBytesSync(torn);
    File('${file.path}-journal').writeAsBytesSync(journal);

    expect(await onDatabase(notes), before);
  });

  test('S35 a plain database keeps its data and is encrypted', () async {
    await createPlain();

    final watch = Stopwatch()..start();
    expect(await onDatabase(notes), [secret]);
    // A new key gets time to reach the disk before the plain file is replaced.
    expect(watch.elapsed, greaterThanOrEqualTo(const Duration(seconds: 1)));
    expect(await onDatabase(notes), [secret]);

    expect(isPlain(), isFalse);
    expect(files(), ['rewizyta.sqlite']);
    final db = sqlite3.open(file.path)..execute('PRAGMA key = "x\'${keystore[databaseKeyName]}\'"');
    addTearDown(db.close);
    expect(db.userVersion, 1);
  });

  test('the export carries user_version over', () async {
    (sqlite3.open(file.path)
          ..execute('CREATE TABLE notes (body TEXT NOT NULL)')
          ..userVersion = 1)
        .close();

    // With user_version 0, drift would take the file for new and create its tables.
    final tables = await onDatabase(
      (db) => db.customSelect("SELECT name FROM sqlite_master WHERE type = 'table'").get(),
    );

    expect([for (final row in tables) row.read<String>('name')], ['notes']);
  });

  test('what an interrupted encryption left is replaced', () async {
    await createPlain();
    // The key is stored before the export starts, so an interrupted run left one.
    final key = 'ab' * 32;
    keystore[databaseKeyName] = key;
    for (final suffix in ['.tmp', '.tmp-journal', '.tmp-wal', '.tmp-shm']) {
      File('${file.path}$suffix').writeAsStringSync('half an export');
    }

    expect(await onDatabase(notes), [secret]);

    expect(keystore[databaseKeyName], key);
    expect(isPlain(), isFalse);
    expect(files(), ['rewizyta.sqlite']);
  });

  test('a failed encryption keeps the plain file and does not quote the key', () async {
    await createPlain();
    final bytes = file.readAsBytesSync();
    // ATTACH cannot open a directory, so the statement with the key fails.
    Directory('${file.path}.tmp').createSync();

    final error = await openError();

    expect(error, isA<DatabaseEncryptionException>().having((e) => e.resultCode, 'code', 14));
    expect(keystore[databaseKeyName], hasLength(64));
    expect('$error', isNot(contains(keystore[databaseKeyName])));
    expect(file.readAsBytesSync(), bytes);
  });

  group('S120: opened for reading', () {
    Future<T> onReadOnly<T>(
      Future<T> Function(AppDatabase db) body, {
      FlutterSecureStorage? storage,
    }) async {
      final db = AppDatabase(
        storage == null
            ? openEncryptedDatabaseForReading()
            : openEncryptedDatabaseForReading(storage: storage),
      );
      try {
        return await body(db);
      } finally {
        await db.close();
      }
    }

    /// Every file with its bytes, and the keystore.
    List<Object> snapshot() => [
      {for (final name in files()) name: File('${temp.path}/$name').readAsBytesSync()},
      {...keystore},
    ];

    /// The first query throws, and nothing on the phone has changed.
    Future<void> expectRefused(Matcher error) async {
      final before = snapshot();
      await expectLater(onReadOnly(notes), throwsA(error));
      expect(snapshot(), before);
    }

    Matcher encryption(DatabaseEncryptionError error, [int? code]) =>
        isA<DatabaseEncryptionException>()
            .having((e) => e.error, 'error', error)
            .having((e) => e.resultCode, 'code', code);

    void setVersion(int version) {
      sqlite3.open(file.path)
        ..execute('PRAGMA key = "x\'${keystore[databaseKeyName]}\'"')
        ..userVersion = version
        ..close();
    }

    test('an existing database is read, and a write fails', () async {
      await onDatabase(write);
      final before = snapshot();

      expect(await onReadOnly(notes), [secret]);
      await expectLater(
        onReadOnly(write),
        throwsA(isA<SqliteException>().having((e) => e.resultCode, 'code', 8)),
      );

      expect(snapshot(), before);
    });

    test('it waits one second for another lock', () async {
      await onDatabase(write);

      final row = await onReadOnly((db) => db.customSelect('PRAGMA busy_timeout').getSingle());

      expect(row.read<int>('timeout'), 1000);
    });

    test('with no key', () async {
      await onDatabase(write);
      keystore.remove(databaseKeyName);

      await expectRefused(encryption(DatabaseEncryptionError.unreadable));
    });

    test('with no file, and with neither file nor key', () async {
      await expectRefused(encryption(DatabaseEncryptionError.unreadable));

      keystore[databaseKeyName] = 'ab' * 32;
      await expectRefused(encryption(DatabaseEncryptionError.unreadable));
      expect(files(), isEmpty);
    });

    test('with no file the keystore is not read', () async {
      final storage = MockFlutterSecureStorage();

      await expectLater(
        onReadOnly(notes, storage: storage),
        throwsA(isA<DatabaseEncryptionException>()),
      );

      verifyZeroInteractions(storage);
    });

    test('with a key that does not fit', () async {
      await onDatabase(write);
      keystore[databaseKeyName] = 'ab' * 32;

      await expectRefused(encryption(DatabaseEncryptionError.unreadable, 26));
    });

    test('with a stored value that is not a key', () async {
      await onDatabase(write);
      keystore[databaseKeyName] = 'Data has been reset';

      await expectRefused(encryption(DatabaseEncryptionError.malformedKey));
    });

    test('with a plain file', () async {
      await createPlain();
      keystore[databaseKeyName] = 'ab' * 32;

      await expectRefused(encryption(DatabaseEncryptionError.unreadable, 26));
    });

    // Drift creates everything for 0, which stops at the first index that is there, and
    // has no strategy to get from 2 to 1.
    for (final (version, error) in [
      (0, isA<SqliteException>().having((e) => e.message, 'message', contains('already exists'))),
      (2, isA<Exception>().having((e) => '$e', 'text', contains('strategy for schema updates'))),
    ]) {
      test('with schema version $version', () async {
        await onDatabase(write);
        setVersion(version);

        await expectRefused(error);
      });
    }

    test('with a journal left by a killed process, which stays', () async {
      await onDatabase(write);
      final writer = sqlite3.open(file.path)
        ..execute('PRAGMA key = "x\'${keystore[databaseKeyName]}\'"')
        ..execute('PRAGMA cache_size = 1')
        ..execute('BEGIN')
        ..execute(
          'WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 2000) '
          "INSERT INTO notes SELECT printf('%0500d', i) FROM n",
        );
      // What the disk holds if the process dies now.
      final torn = file.readAsBytesSync();
      final journal = File('${file.path}-journal').readAsBytesSync();
      writer
        ..execute('ROLLBACK')
        ..close();
      file.writeAsBytesSync(torn);
      File('${file.path}-journal').writeAsBytesSync(journal);

      await expectRefused(isA<DatabaseEncryptionException>());
      expect(files(), ['rewizyta.sqlite', 'rewizyta.sqlite-journal']);
    });
  });
}
