import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';

/// The sync's failure is state, shown next to a retry (the restore screen),
/// not a one-off error: the enum lives in the domain, the wording here.
extension SyncFailureX on SyncFailure {
  String localizedMessage(AppLocalizations l10n) => switch (this) {
    SyncFailure.offline => l10n.syncFailureOffline,
    SyncFailure.unauthorized => l10n.syncFailureUnauthorized,
    SyncFailure.server => l10n.syncFailureServer,
    SyncFailure.local => l10n.syncFailureLocal,
    // The restore screen asks its own question; this is its title.
    SyncFailure.otherAccount => l10n.restoreOtherAccountTitle,
  };
}
