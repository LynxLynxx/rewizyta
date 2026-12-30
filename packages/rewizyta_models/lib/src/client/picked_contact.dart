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
