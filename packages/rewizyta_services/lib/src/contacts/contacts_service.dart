import 'package:equatable/equatable.dart';

/// A contact of the phone, as the client form and the import need it; what it
/// lacks is null.
final class const PickedContact({
  required final String name,
  final String? phone,
  final String? addressLine,
  final String? postalCode,
  final String? town,
}) with Equatable {
  @override
  List<Object?> get props => [name, phone, addressLine, postalCode, town];
}

/// The phone's contact book behind a vendor-agnostic interface.
abstract interface class ContactsService() {
  /// Whether [pickContact] may read the picked contact's phone and address.
  /// Android asks for READ_CONTACTS the first time; false once refused.
  Future<bool> requestPermission();

  /// Opens the system contact picker. Null when the user backs out.
  Future<PickedContact?> pickContact();

  /// Every contact of the phone, as [pickContact] would return it, in no
  /// particular order. Asks for the contacts permission first, on iOS too.
  /// Null when it is refused. Read on the phone only; nothing is stored
  /// until the user picks.
  Future<List<PickedContact>?> listContacts();
}
