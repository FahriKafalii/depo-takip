import '../../products/domain/measurement_unit.dart';
import 'stock_movement.dart';

final class HistoryEntry {
  const HistoryEntry(
    this.movement,
    this.productName,
    this.unit,
    this.scale,
    this.reversed,
  );

  final StockMovement movement;
  final String productName;
  final MeasurementUnit unit;
  final int scale;
  final bool reversed;

  bool get isCorrection => movement.reversalOf != null;
  bool get incoming => movement.type == StockMovementType.incoming;
  String get direction => incoming ? 'Mal girişi' : 'Mal çıkışı';

  bool matches({
    String search = '',
    int? productId,
    StockMovementType? type,
    DateTime? from,
    DateTime? before,
  }) {
    if (productId != null && movement.productId != productId) return false;
    if (type != null && movement.type != type) return false;
    if (from != null && movement.createdAt.isBefore(from)) return false;
    if (before != null && !movement.createdAt.isBefore(before)) return false;
    final query = _key(search.trim());
    return query.isEmpty ||
        [
          productName,
          movement.person,
          movement.note,
        ].any((value) => value != null && _key(value).contains(query));
  }

  static String _key(String value) => value
      .replaceAll('I\u0307', 'i')
      .replaceAll('İ', 'i')
      .replaceAll('I', 'ı')
      .toLowerCase();
}
