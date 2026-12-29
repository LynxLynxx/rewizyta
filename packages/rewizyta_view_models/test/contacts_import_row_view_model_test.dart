import 'package:flutter_test/flutter_test.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

void main() {
  // Made-up numbers that are no Polish mobile, besides the fixture.
  const jan = PickedContact(name: 'Jan Kowalski', phone: '601 234 567', town: 'Nysa');
  const lukasz = PickedContact(name: 'Łukasz', phone: '100 000 001');
  const zofia = PickedContact(name: 'Zofia', phone: '0048 100 000 002');

  const janRow = ContactsImportRowViewModel(
    phone: '+48601234567',
    name: 'Jan Kowalski',
    isInBook: false,
  );

  test('lists contacts in Polish order under their rows, marking those in the book', () {
    final rows = ContactsImportRowViewModel.fromDomain(
      [zofia, lukasz, jan],
      [
        Client(
          id: 'c1',
          name: 'Zofia Testowa',
          phone: '100 000 002',
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        ),
      ],
    );

    expect(rows.keys, [jan, lukasz, zofia]);
    expect(rows.values, const [
      janRow,
      ContactsImportRowViewModel(phone: '+48100000001', name: 'Łukasz', isInBook: false),
      ContactsImportRowViewModel(phone: '+48100000002', name: 'Zofia', isInBook: true),
    ]);
  });

  test('drops a contact without a name or a valid number, and repeats of a number', () {
    final rows = ContactsImportRowViewModel.fromDomain(const [
      PickedContact(name: 'Zenon', phone: '+48 601-234-567'),
      jan,
      PickedContact(name: ' ', phone: '100 000 003'),
      PickedContact(name: 'Bez numeru'),
      PickedContact(name: 'Zły numer', phone: '123'),
    ], const []);

    expect(rows, {jan: janRow});
  });
}
