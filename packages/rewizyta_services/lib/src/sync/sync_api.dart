import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';

/// The server's `sync_push` / `sync_pull` RPCs (docs/BACKEND_SCHEMA.md, "The
/// wire contract"). `SupabaseSyncApi` in apps/mobile/lib/app/integrations/
/// calls them; `NoopSyncApi` stands in for a build without a backend. Every
/// call that fails throws [SyncFailedException] and acknowledges nothing.
abstract interface class SyncApi() {
  /// Sends rows by table. A return acknowledges every row sent: applied and
  /// stale ones are done, rejected ones stay pending.
  Future<SyncPushResponse> push(SyncChanges changes);

  /// Every row changed on the server since [since], or every row when it is
  /// null (a phone's first pull).
  Future<SyncPullResponse> pull(DateTime? since);
}

/// A row the server refused to store; [id] is the row's key.
final class const RejectedRow({
  required final String id,
  required final String code,
  required final String message,
});

final class const SyncPushResponse({
  final SyncChanges stale = const {},
  final Map<String, List<RejectedRow>> rejected = const {},
  final SyncPurged purged = const {},
}) {
  /// A missing key reads as empty and unknown keys are ignored, so a later
  /// server can add some; a malformed shape is a server failure.
  factory fromJson(Object? json) {
    final body = _object(json);
    return SyncPushResponse(
      stale: _changes(body['stale']),
      rejected: {
        for (final MapEntry(key: table, value: rows) in _object(
          body['rejected'] ?? const <String, dynamic>{},
        ).entries)
          table: [
            for (final row in _rows(rows))
              if (row['id'] case final String id)
                RejectedRow(id: id, code: '${row['code']}', message: '${row['message']}')
              else
                throw _malformed,
          ],
      },
      purged: _purged(body['purged']),
    );
  }
}

final class const SyncPullResponse({
  required final DateTime serverNow,
  final SyncChanges changes = const {},
  final SyncPurged purged = const {},
}) {
  /// Unknown keys are ignored; a missing or unreadable `server_now` is a
  /// server failure.
  factory fromJson(Object? json) {
    final body = _object(json);
    final serverNow = switch (body['server_now']) {
      final String text => DateTime.tryParse(text),
      _ => null,
    };
    if (serverNow == null) throw _malformed;
    return SyncPullResponse(
      serverNow: serverNow,
      changes: _changes(body['changes']),
      purged: _purged(body['purged']),
    );
  }
}

const _malformed = SyncFailedException(SyncFailure.server);

Map<String, dynamic> _object(Object? json) =>
    json is Map<String, dynamic> ? json : throw _malformed;

SyncChanges _changes(Object? json) => {
  for (final MapEntry(key: table, value: rows) in _object(
    json ?? const <String, dynamic>{},
  ).entries)
    table: _rows(rows),
};

/// Ids by table; a missing key reads as none.
SyncPurged _purged(Object? json) => {
  for (final MapEntry(key: table, value: ids) in _object(
    json ?? const <String, dynamic>{},
  ).entries)
    table: ids is List<Object?>
        ? [
            for (final id in ids)
              if (id is String) id else throw _malformed,
          ]
        : throw _malformed,
};

List<Map<String, dynamic>> _rows(Object? json) => json is List<Object?>
    ? [
        for (final row in json)
          if (row is Map<String, dynamic>) row else throw _malformed,
      ]
    : throw _malformed;
