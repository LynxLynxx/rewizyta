import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:test/test.dart';

void main() {
  final failsAsServer = throwsA(
    isA<SyncFailedException>().having((e) => e.failure, 'failure', SyncFailure.server),
  );

  group('SyncPushResponse.fromJson', () {
    test('reads stale rows and rejected rows by table', () {
      final response = SyncPushResponse.fromJson({
        'stale': {
          'clients': [
            {'id': 'c1', 'name': 'Jan'},
          ],
        },
        'rejected': {
          'trades': [
            {'id': 't1', 'code': '23505', 'message': 'duplicate key'},
          ],
        },
        'purged': {
          'clients': ['c2'],
          'equipment': <Object?>[],
        },
      });

      expect(response.stale['clients']?.single['name'], 'Jan');
      expect(response.purged, {
        'clients': ['c2'],
        'equipment': <String>[],
      });
      final rejected = response.rejected['trades']!.single;
      expect((rejected.id, rejected.code, rejected.message), ('t1', '23505', 'duplicate key'));
    });

    test('missing keys and empty objects read as nothing', () {
      final response = SyncPushResponse.fromJson(<String, dynamic>{'stale': <String, dynamic>{}});

      expect(response.stale, isEmpty);
      expect(response.rejected, isEmpty);
      expect(response.purged, isEmpty);
    });

    test('a malformed body is a server failure', () {
      expect(() => SyncPushResponse.fromJson('ok'), failsAsServer);
      expect(() => SyncPushResponse.fromJson({'stale': <Object?>[]}), failsAsServer);
      expect(
        () => SyncPushResponse.fromJson({
          'stale': {
            'clients': ['c1'],
          },
        }),
        failsAsServer,
      );
      expect(
        () => SyncPushResponse.fromJson({
          'rejected': {
            'clients': [
              {'code': '23514'},
            ],
          },
        }),
        failsAsServer,
      );
      expect(() => SyncPushResponse.fromJson({'purged': <Object?>[]}), failsAsServer);
      expect(
        () => SyncPushResponse.fromJson({
          'purged': {'clients': 'c1'},
        }),
        failsAsServer,
      );
      expect(
        () => SyncPushResponse.fromJson({
          'purged': {
            'clients': [1],
          },
        }),
        failsAsServer,
      );
    });
  });

  group('SyncPullResponse.fromJson', () {
    test('reads server_now as an instant and the changes by table', () {
      final response = SyncPullResponse.fromJson({
        'server_now': '2026-12-03T10:00:00.123456+00:00',
        'changes': {
          'profiles': [
            {'user_id': 'u1'},
          ],
        },
      });

      expect(response.serverNow, DateTime.utc(2026, 12, 3, 10, 0, 0, 123, 456));
      expect(response.changes['profiles']?.single['user_id'], 'u1');
    });

    test('reads the purged ids by table', () {
      final response = SyncPullResponse.fromJson({
        'server_now': '2026-12-03T10:00:00Z',
        'purged': {
          'service_types': ['s1', 's2'],
        },
      });

      expect(response.purged, {
        'service_types': ['s1', 's2'],
      });
    });

    test('no changes and no purged key are empty maps', () {
      final response = SyncPullResponse.fromJson({'server_now': '2026-12-03T10:00:00Z'});

      expect(response.changes, isEmpty);
      expect(response.purged, isEmpty);
    });

    test('a missing or unreadable server_now is a server failure', () {
      expect(() => SyncPullResponse.fromJson({'changes': <String, dynamic>{}}), failsAsServer);
      expect(() => SyncPullResponse.fromJson({'server_now': 'wczoraj'}), failsAsServer);
    });
  });

  test('NoopSyncApi answers with nothing', () async {
    const api = NoopSyncApi();

    expect((await api.push({})).stale, isEmpty);
    expect((await api.pull(null)).changes, isEmpty);
  });
}
