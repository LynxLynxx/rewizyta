import 'package:equatable/equatable.dart';
import 'package:rewizyta_models/src/common/text_limits.dart';

/// A contact of the phone, as the client form and the import need it; what it
/// lacks is null.
final class const PickedContact({
  required final String name,
  final String? phone,
  final String? addressLine,
  final String? postalCode,
  final String? town,
}) with Equatable {
  /// The texts cut to [TextLimits]. The phone stays whole: a shortened number
  /// is another number, and the check of its shape already bounds it.
  PickedContact withinLimits() {
    final postalCode = this.postalCode;
    final addressLine = this.addressLine;
    final town = this.town;
    return PickedContact(
      name: cutToLength(name.trim(), TextLimits.name),
      phone: phone,
      addressLine: addressLine == null ? null : cutToLength(addressLine, TextLimits.address),
      postalCode: postalCode == null ? null : cutToLength(postalCode, TextLimits.shortValue),
      town: town == null ? null : cutToLength(town, TextLimits.name),
    );
  }

  @override
  List<Object?> get props => [name, phone, addressLine, postalCode, town];
}
