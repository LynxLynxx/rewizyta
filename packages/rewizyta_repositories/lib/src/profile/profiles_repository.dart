import 'package:rewizyta_models/rewizyta_models.dart';

/// The account's settings as the last pull left them. Read-only on the phone
/// until the settings editor (M7).
abstract interface class ProfilesRepository() {
  /// The profile, or null before the first pull brings it.
  Stream<Profile?> watch();
}
