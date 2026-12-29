import 'package:equatable/equatable.dart';
import 'package:rewizyta_models/rewizyta_models.dart';

/// A contact that can become a client: it has a name and a valid number.
final class const ContactsImportRowViewModel({
  required final String phone,
  required final String name,
  required final bool isInBook,
}) with Equatable {
  /// One row per number, in Polish order of names, each under the contact it
  /// shows: the import needs the address the row does not. A contact without a
  /// name or a valid number is left out. The book comes in no order, so of two
  /// contacts with one number the first by name wins.
  static Map<PickedContact, ContactsImportRowViewModel> fromDomain(
    List<PickedContact> contacts,
    List<Client> clients,
  ) {
    final inBook = {for (final client in clients) ?normalizePhone(client.phone)};
    final seen = <String>{};
    final rows = <PickedContact, ContactsImportRowViewModel>{};
    for (final contact in [...contacts]..sort((a, b) => comparePolish(a.name, b.name))) {
      final phone = normalizePhone(contact.phone);
      if (contact.name.trim().isEmpty || phone == null || !isE164(phone)) continue;
      if (!seen.add(phone)) continue;
      rows[contact] = ContactsImportRowViewModel(
        phone: phone,
        name: contact.name,
        isInBook: inBook.contains(phone),
      );
    }
    return rows;
  }

  @override
  List<Object?> get props => [phone, name, isInBook];
}
