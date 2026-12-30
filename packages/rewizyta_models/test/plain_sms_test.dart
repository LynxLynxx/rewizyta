import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:test/test.dart';

void main() {
  test('S78: every row of the plain-letters table', () {
    expect(plainSms('ąćęłńóśźż ĄĆĘŁŃÓŚŹŻ'), 'acelnoszz ACELNOSZZ');
    expect(plainSms('– —'), '- -');
    expect(plainSms('„ ” “'), '" " "');
    expect(plainSms('’ ‘'), "' '");
    expect(plainSms('a…'), 'a...');
    expect(plainSms('a\u00a0b'), 'a b');
    expect(plainSms('é ü 🔥\n'), 'é ü 🔥\n');
  });
}
