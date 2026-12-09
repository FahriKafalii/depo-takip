import 'package:sqflite/sqflite.dart';

import '../../products/domain/measurement_unit.dart';
import '../../products/domain/product.dart';
import '../domain/stock_movement.dart';

/// Persists inventory records using the connection or transaction supplied by
/// the service. Validation and transaction boundaries live in the service.
final class InventoryRepository {
  const InventoryRepository(this._executor);

  final DatabaseExecutor _executor;

  Future<Product?> product(int id) async {
    final rows = await _executor.query(
      'products',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : _product(rows.single);
  }

  Future<List<Product>> activeProducts() async {
    final rows = await _executor.query(
      'products',
      where: 'is_active = ?',
      whereArgs: [1],
      orderBy: 'name COLLATE NOCASE, id',
    );
    return rows.map(_product).toList(growable: false);
  }

  Future<BigInt> netStock(int productId) async {
    // Each delta fits SQLite INTEGER. Adding deltas with BigInt also handles a
    // ledger whose cumulative turnover exceeds the SQLite INTEGER range.
    final rows = await _executor.rawQuery(
      '''
      SELECT CASE type WHEN 'incoming' THEN quantity ELSE -quantity END AS delta
      FROM stock_movements
      WHERE product_id = ?
      ''',
      [productId],
    );
    return rows.fold<BigInt>(
      BigInt.zero,
      (total, row) => total + BigInt.from(row['delta'] as int),
    );
  }

  Future<StockMovement?> movementById(int id) => _movementWhere('id = ?', id);

  Future<StockMovement?> movementByOperationId(String id) =>
      _movementWhere('operation_id = ?', id);

  Future<bool> hasReversal(int id) async {
    final rows = await _executor.query(
      'stock_movements',
      columns: ['id'],
      where: 'reversal_of = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<StockMovement> insertMovement({
    required int productId,
    required String operationId,
    required StockMovementType type,
    required int quantity,
    required String? person,
    required String? note,
    int? reversalOf,
  }) async {
    final createdAt = DateTime.now().toUtc().millisecondsSinceEpoch;
    final id = await _executor.insert('stock_movements', {
      'product_id': productId,
      'operation_id': operationId,
      'type': type.storageValue,
      'quantity': quantity,
      'person': person,
      'note': note,
      'created_at': createdAt,
      'reversal_of': reversalOf,
    });
    return StockMovement(
      id: id,
      productId: productId,
      operationId: operationId,
      type: type,
      quantity: quantity,
      person: person,
      note: note,
      createdAt: _utc(createdAt),
      reversalOf: reversalOf,
    );
  }

  Future<StockMovement?> _movementWhere(String where, Object argument) async {
    final rows = await _executor.query(
      'stock_movements',
      where: where,
      whereArgs: [argument],
      limit: 1,
    );
    return rows.isEmpty ? null : _movement(rows.single);
  }

  static Product _product(Map<String, Object?> row) => Product(
    id: row['id'] as int,
    name: row['name'] as String,
    unit: MeasurementUnit.values.firstWhere(
      (unit) => unit.storageValue == row['unit'],
    ),
    quantityScale: row['quantity_scale'] as int,
    minStock: row['min_stock'] as int,
    isActive: row['is_active'] == 1,
    createdAt: _utc(row['created_at'] as int),
    updatedAt: _utc(row['updated_at'] as int),
  );

  static StockMovement _movement(Map<String, Object?> row) => StockMovement(
    id: row['id'] as int,
    productId: row['product_id'] as int,
    operationId: row['operation_id'] as String,
    type: StockMovementType.values.firstWhere(
      (type) => type.storageValue == row['type'],
    ),
    quantity: row['quantity'] as int,
    person: row['person'] as String?,
    note: row['note'] as String?,
    createdAt: _utc(row['created_at'] as int),
    reversalOf: row['reversal_of'] as int?,
  );

  static DateTime _utc(int milliseconds) {
    if (milliseconds < 0 || milliseconds > 8640000000000000) {
      throw StateError('Stored timestamp is out of range.');
    }
    return DateTime.fromMillisecondsSinceEpoch(milliseconds, isUtc: true);
  }
}
