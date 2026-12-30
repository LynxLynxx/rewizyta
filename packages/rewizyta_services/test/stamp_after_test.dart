import 'package:rewizyta_services/src/common/stamp_after.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime.utc(2026, 10, 22, 12);
  const tick = Duration(milliseconds: 1);

  test('is now for a row stamped before it', () {
    expect(stampAfter(now.subtract(const Duration(microseconds: 1)), now), now);
  });

  test('is just past a row stamped at now', () {
    expect(stampAfter(now, now), now.add(tick));
  });

  test('is just past a row stamped after now', () {
    final ahead = now.add(const Duration(hours: 1));

    expect(stampAfter(ahead, now), ahead.add(tick));
  });

  test('stays newer than a row the server moved by a microsecond (S200)', () {
    final ahead = now.add(const Duration(hours: 1));

    expect(stampAfter(ahead, now).isAfter(ahead.add(const Duration(microseconds: 1))), isTrue);
  });
}
