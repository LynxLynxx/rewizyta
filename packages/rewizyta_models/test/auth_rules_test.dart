import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:test/test.dart';

void main() {
  test('isEmailAddress takes x@y.z, trimmed, and nothing short of it', () {
    expect(isEmailAddress('jan@example.com'), isTrue);
    expect(isEmailAddress('  jan@example.com '), isTrue);
    expect(isEmailAddress('jan@example'), isFalse);
    expect(isEmailAddress('jan example.com'), isFalse);
    expect(isEmailAddress('jan @example.com'), isFalse);
    expect(isEmailAddress(''), isFalse);
  });

  test('codeDigits keeps the digits of a pasted code', () {
    expect(codeDigits(' 123 456 '), '123456');
    expect(codeDigits('123-456'), '123456');
    expect(codeDigits('abc'), '');
  });
}
