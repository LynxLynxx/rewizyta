import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:test/test.dart';

void main() {
  group('normalizePhone', () {
    test('reads a bare nine-digit number as Polish, spaces and dashes dropped', () {
      expect(normalizePhone('601 234 567'), '+48601234567');
      expect(normalizePhone('601-234-567'), '+48601234567');
      expect(normalizePhone(' (601) 234.567 '), '+48601234567');
    });

    test('keeps an international number and turns 00 into +', () {
      expect(normalizePhone('+49 30 1234567'), '+49301234567');
      expect(normalizePhone('0049301234567'), '+49301234567');
    });

    test('drops the direction marks a copied number carries', () {
      expect(normalizePhone('\u202A+48 601 234 567\u202C'), '+48601234567');
    });

    test('is null for blank text and returns the rest as typed', () {
      expect(normalizePhone(null), isNull);
      expect(normalizePhone('   '), isNull);
      expect(normalizePhone('12'), '12');
    });
  });

  test('isE164 wants a + and 7 to 15 digits without a leading 0', () {
    expect(isE164('+48601234567'), isTrue);
    expect(isE164('601234567'), isFalse);
    expect(isE164('+0601234567'), isFalse);
    expect(isE164('+123456'), isFalse);
    expect(isE164('+1234567890123456'), isFalse);
  });
}
