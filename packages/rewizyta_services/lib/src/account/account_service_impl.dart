import 'dart:typed_data';

import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:rewizyta_services/src/account/account_api.dart';
import 'package:rewizyta_services/src/account/account_service.dart';
import 'package:rewizyta_services/src/sync/sync_service.dart';

final class AccountServiceImpl(
  final AccountApi _api,
  final SyncService _sync,
  final SyncRepository _outbox,
) implements AccountService {
  @override
  Future<Uint8List> fetchExport({String? clientId, bool ignoreUnsent = false}) async {
    await _sync.sync();
    // The outbox itself: SyncStatus.pendingCount follows a stream and can lag.
    final (:count, lastId: _) = await _outbox.watchOutbox().first;
    if (count > 0 && !ignoreUnsent) throw UnsentChangesException(count);
    return await _api.export(clientId: clientId);
  }
}
