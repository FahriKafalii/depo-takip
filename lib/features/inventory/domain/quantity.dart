import '../../products/domain/measurement_unit.dart';

abstract final class Quantity {
  static final _decimalPattern = RegExp(r'^([0-9]+)(?:[,.]([0-9]+))?$');
  static final _trailingZeros = RegExp(r'0+$');

  /// Converts an ungrouped quantity to integer storage units without rounding.
  static int parse(
    String text, {
    required MeasurementUnit unit,
    required int scale,
  }) {
    final decimalPlaces = _decimalPlaces(unit, scale);
    final match = _decimalPattern.firstMatch(text.trim());
    if (match == null) {
      throw const FormatException('Miktar geçerli bir sayı olmalıdır.');
    }

    final fraction = (match[2] ?? '').replaceFirst(_trailingZeros, '');
    if (fraction.length > decimalPlaces) {
      throw const FormatException(
        'Miktar, ürünün izin verdiği hassasiyeti aşıyor.',
      );
    }

    final digits = '${match[1]}${fraction.padRight(decimalPlaces, '0')}';
    final scaled = int.tryParse(digits, radix: 10);
    if (scaled == null) {
      throw const FormatException('Miktar tam sayı depolama sınırını aşıyor.');
    }
    return scaled;
  }

  /// Formats scaled integer storage units using the Turkish decimal separator.
  static String format(
    int value, {
    required MeasurementUnit unit,
    required int scale,
  }) {
    final decimalPlaces = _decimalPlaces(unit, scale);
    if (value < 0) {
      throw ArgumentError('Miktar negatif olamaz.');
    }

    final whole = value ~/ scale;
    final remainder = value % scale;
    if (remainder == 0) return whole.toString();

    final fraction = remainder
        .toString()
        .padLeft(decimalPlaces, '0')
        .replaceFirst(_trailingZeros, '');
    return '$whole,$fraction';
  }

  static int _decimalPlaces(MeasurementUnit unit, int scale) {
    if (!unit.allowsScale(scale)) {
      throw ArgumentError('Ölçek, ürünün ölçü birimiyle uyumlu değil.');
    }
    return scale.toString().length - 1;
  }
}
