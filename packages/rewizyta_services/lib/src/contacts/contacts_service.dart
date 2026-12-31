import 'package:rewizyta_models/rewizyta_models.dart';

/// What became of [ContactsService.requestPermissionAgain]. [blocked]: refused
/// without a dialog, so only the app's settings can allow it.
enum ContactsPermission() {
  granted,
  refused,
  blocked,
}

/// The phone's contact book behind a vendor-agnostic interface.
abstract interface class ContactsService() {
  /// Whether [pickContact] may read the picked contact's phone and address.
  /// Android asks for READ_CONTACTS the first time; false once refused.
  Future<bool> requestPermission();

  /// Asks for READ_CONTACTS once more, and tells a refusal in a dialog from one
  /// that Android gave by itself.
  Future<ContactsPermission> requestPermissionAgain();

  /// The app's own page in the phone's settings.
  Future<void> openPermissionSettings();

  /// Opens the system contact picker. Null when the user backs out.
  Future<PickedContact?> pickContact();

  /// Every contact of the phone, as [pickContact] would return it, in no
  /// particular order. Asks for the contacts permission first, on iOS too.
  /// Null when it is refused. Read on the phone only; nothing is stored
  /// until the user picks.
  Future<List<PickedContact>?> listContacts();
}
