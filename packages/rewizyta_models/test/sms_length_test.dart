import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:test/test.dart';

void main() {
  test('an empty text is no SMS', () {
    expect(SmsLength.of(''), const SmsLength(characters: 0, segments: 0));
  });

  test('plain ASCII goes 160 to an SMS, 153 once it needs parts', () {
    expect(SmsLength.of('a' * 160), const SmsLength(characters: 160, segments: 1));
    expect(SmsLength.of('a' * 161), const SmsLength(characters: 161, segments: 2));
    expect(SmsLength.of('a' * 306), const SmsLength(characters: 306, segments: 2));
    expect(SmsLength.of('a' * 307), const SmsLength(characters: 307, segments: 3));
  });

  test('one Polish letter makes it UCS-2: 70 to an SMS, 67 per part', () {
    expect(SmsLength.of('${'a' * 69}ż'), const SmsLength(characters: 70, segments: 1));
    expect(SmsLength.of('${'a' * 70}ż'), const SmsLength(characters: 71, segments: 2));
    expect(SmsLength.of('${'a' * 133}ż'), const SmsLength(characters: 134, segments: 2));
    expect(SmsLength.of('${'a' * 134}ż'), const SmsLength(characters: 135, segments: 3));
  });

  test('S231: too long past three SMS, from 460 plain or 202 Polish characters', () {
    expect(SmsLength.of('a' * 459).segments, 3);
    expect(SmsLength.of('a' * 459).isTooLong, isFalse);
    expect(SmsLength.of('a' * 460).isTooLong, isTrue);
    expect(SmsLength.of('${'a' * 200}ż').isTooLong, isFalse);
    expect(SmsLength.of('${'a' * 201}ż').isTooLong, isTrue);
  });

  test(r'S418: ^ { } [ ] \ ~ | take two characters each in a plain text', () {
    for (final char in r'^{}[]\~|'.split('')) {
      expect(SmsLength.of(char), const SmsLength(characters: 2, segments: 1), reason: char);
    }
    expect(SmsLength.of('${'a' * 158}['), const SmsLength(characters: 160, segments: 1));
    expect(SmsLength.of('${'a' * 159}['), const SmsLength(characters: 161, segments: 2));
    expect(SmsLength.of('${'a' * 457}['), const SmsLength(characters: 459, segments: 3));
    expect(SmsLength.of('${'a' * 458}[').isTooLong, isTrue);
  });

  test('S418: with a Polish letter in the text they take one', () {
    expect(SmsLength.of('${'[' * 200}ż'), const SmsLength(characters: 201, segments: 3));
    expect(SmsLength.of('${'[' * 201}ż').isTooLong, isTrue);
  });
}
