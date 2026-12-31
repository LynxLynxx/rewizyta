import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:rewizyta_services/src/sync/sync_owner_service.dart';

final class const SyncOwnerServiceImpl(final SyncStateRepository _state)
    implements SyncOwnerService {
  @override
  Future<String?> read() => _state.read(SyncStateKey.userId);
}
