import 'package:flutter_test/flutter_test.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

void main() {
  test('formats km with one decimal and a comma', () {
    expect(formatKm(18.46), '18,5');
    expect(formatKm(3), '3,0');
    expect(formatKm(0.04), '0,0');
    expect(formatKm(123.44), '123,4');
  });
}
