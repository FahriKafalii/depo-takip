import 'package:depo_takip/features/inventory/domain/quantity.dart';
import 'package:depo_takip/features/products/domain/measurement_unit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const litre = MeasurementUnit.litre;
  const piece = MeasurementUnit.piece;

  test('decimal inputs use exact integer arithmetic and format in Turkish', () {
    final first = Quantity.parse('0,1', unit: litre, scale: 1000);
    final second = Quantity.parse('0.2', unit: litre, scale: 1000);

    expect(first + second, 300);
    expect(Quantity.parse('1,025', unit: litre, scale: 1000), 1025);
    expect(Quantity.parse('0.1000', unit: litre, scale: 10), 1);
    expect(Quantity.format(first + second, unit: litre, scale: 1000), '0,3');
    expect(Quantity.format(1025, unit: litre, scale: 1000), '1,025');
  });

  test('piece quantities are whole and use scale one', () {
    expect(Quantity.parse('7', unit: piece, scale: 1), 7);
    expect(Quantity.parse('7,000', unit: piece, scale: 1), 7);
    expect(Quantity.format(7, unit: piece, scale: 1), '7');
    expect(
      () => Quantity.parse('7,1', unit: piece, scale: 1),
      throwsFormatException,
    );
    expect(
      () => Quantity.parse('7', unit: piece, scale: 10),
      throwsArgumentError,
    );
  });

  test('invalid numbers and precision are rejected without rounding', () {
    for (final wrong in ['', '-1', '1.000,5', '1 000', '1e3', '1.0001']) {
      expect(
        () => Quantity.parse(wrong, unit: litre, scale: 1000),
        throwsFormatException,
        reason: wrong,
      );
    }
    expect(
      () => Quantity.parse('1', unit: litre, scale: 10000),
      throwsArgumentError,
    );
  });

  test('signed SQLite integer range is preserved without overflow', () {
    const maximum = 9223372036854775807;
    const maxText = '9223372036854775,807';

    expect(Quantity.parse(maxText, unit: litre, scale: 1000), maximum);
    expect(Quantity.format(maximum, unit: litre, scale: 1000), maxText);
    expect(
      () => Quantity.parse('9223372036854775,808', unit: litre, scale: 1000),
      throwsFormatException,
    );
  });
}
