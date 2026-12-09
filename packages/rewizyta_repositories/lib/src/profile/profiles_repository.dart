import 'package:rewizyta_models/rewizyta_models.dart';

/// The account's settings as the last pull or the settings editor left them.
abstract interface class ProfilesRepository() {
  /// The profile, or null before the first pull brings it.
  Stream<Profile?> watch();

  /// Writes the profile and queues it for the push in one transaction. The
  /// server takes only the columns the settings editor owns; the rest of the
  /// row goes along but is ignored there.
  Future<void> upsert(Profile profile);
}
