import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  test('S36 the SQLite that runs on the test host is SQLCipher', () {
    final db = sqlite3.openInMemory();
    addTearDown(db.close);

    expect(db.select('PRAGMA cipher_version'), isNotEmpty);
  });
}
