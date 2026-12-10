import 'dart:convert';
import 'dart:typed_data';

import '../inventory/domain/history_entry.dart';
import '../inventory/domain/quantity.dart';
import '../inventory/domain/stock_level.dart';

abstract final class CsvExport {
  static Uint8List stock(List<StockLevel> levels) => _encode([
    ['Ürün', 'Miktar', 'Birim'],
    for (final level in levels)
      [
        level.product.name,
        Quantity.format(
          level.quantity,
          unit: level.product.unit,
          scale: level.product.quantityScale,
        ),
        level.product.unit.label,
      ],
  ]);

  static Uint8List history(List<HistoryEntry> entries) => _encode([
    [
      'Kimlik',
      'Tarih (UTC)',
      'Ürün',
      'Hareket',
      'Miktar',
      'Birim',
      'Kişi',
      'Açıklama',
      'Özgün hareket',
    ],
    for (final entry in entries)
      [
        entry.movement.id.toString(),
        entry.movement.createdAt.toIso8601String(),
        entry.productName,
        entry.direction,
        Quantity.format(
          entry.movement.quantity,
          unit: entry.unit,
          scale: entry.scale,
        ),
        entry.unit.label,
        entry.movement.person ?? '',
        entry.movement.note ?? '',
        entry.movement.reversalOf?.toString() ?? '',
      ],
  ]);

  static Uint8List _encode(List<List<String>> rows) => Uint8List.fromList(
    utf8.encode(
      '\uFEFF${rows.map((row) => row.map(_cell).join(';')).join('\r\n')}\r\n',
    ),
  );

  static String _cell(String value) {
    final left = value.trimLeft();
    final risky =
        left.isNotEmpty && '=+-@＝＋－＠'.contains(left[0]) ||
        value.startsWith('\t') ||
        value.startsWith('\r') ||
        value.startsWith('\n');
    final safe = risky ? "'$value" : value;
    return '"${safe.replaceAll('"', '""')}"';
  }
}
