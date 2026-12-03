import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:rewizyta_services/src/sync/sync_api.dart';

/// A build without a backend: nothing to send to, nothing to pull. Never
/// called in practice, because such a build has no session.
final class const NoopSyncApi() implements SyncApi {
  @override
  Future<SyncPushResponse> push(SyncChanges changes) async => const SyncPushResponse();

  @override
  Future<SyncPullResponse> pull(DateTime? since) async =>
      SyncPullResponse(serverNow: DateTime.timestamp());
}
