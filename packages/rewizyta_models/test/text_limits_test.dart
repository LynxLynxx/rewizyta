import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:test/test.dart';

void main() {
  test('S450: the limits of notes, addresses and names', () {
    expect(
      [TextLimits.note, TextLimits.address, TextLimits.name, TextLimits.smsTemplate],
      [2000, 300, 200, Profile.maxTemplateLength],
    );
  });

  test('cutToLength counts code points and splits none', () {
    expect(cutToLength('abc', 3), 'abc');
    expect(cutToLength('abcd', 3), 'abc');
    expect(cutToLength('😀😀😀', 2), '😀😀');
  });

  test('S452: a contact is cut to the limits, its phone left whole', () {
    final cut = PickedContact(
      name: ' ${'n' * 201}',
      phone: '1' * 40,
      addressLine: 'a' * 301,
      postalCode: 'p' * 17,
      town: 't' * 201,
    ).withinLimits();

    expect(
      cut,
      PickedContact(
        name: 'n' * 200,
        phone: '1' * 40,
        addressLine: 'a' * 300,
        postalCode: 'p' * 16,
        town: 't' * 200,
      ),
    );
    expect(const PickedContact(name: 'Jan').withinLimits(), const PickedContact(name: 'Jan'));
  });
}
