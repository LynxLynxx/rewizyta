import 'package:drift/drift.dart';
import 'package:rewizyta_repositories/src/database/app_database.dart';

/// [keys] in runs of 500, one `IN (…)` lookup each, well under SQLite's
/// variable limit.
Iterable<List<String>> chunked(List<String> keys) sync* {
  for (var start = 0; start < keys.length; start += 500) {
    yield keys.sublist(start, (start + 500).clamp(0, keys.length));
  }
}

/// The `e` column of [query] `IN` [keys], a chunk at a time.
Future<Set<String>> selectIn(AppDatabase db, String query, List<String> keys) async {
  final result = <String>{};
  for (final chunk in chunked(keys)) {
    final rows = await db
        .customSelect(
          '$query IN (${List.filled(chunk.length, '?').join(', ')})',
          variables: [for (final key in chunk) Variable(key)],
        )
        .get();
    result.addAll(rows.map((row) => row.read<String>('e')));
  }
  return result;
}
