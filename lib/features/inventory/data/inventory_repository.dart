import 'package:sqflite/sqflite.dart';

import '../../products/domain/measurement_unit.dart';
import '../../products/data/product_repository.dart';
import '../../products/domain/product.dart';
import '../domain/history_entry.dart';
import '../domain/stock_movement.dart';

/// Persists inventory records using the connection or transaction supplied by
/// the service. Validation and transaction boundaries live in the service.
final class InventoryRepository {
  const InventoryRepository(this._executor);

  final DatabaseExecutor _executor;

  Future<Product?> product(int id) => ProductRepository(_executor).find(id);

  Future<List<Product>> activeProducts() =>
      ProductRepository(_executor).all(activeOnly: true);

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

  Future<List<HistoryEntry>> history() async {
    final rows = await _executor.rawQuery('''
      SELECT movement.*, product.name AS product_name, product.unit,
        product.quantity_scale, reversal.id AS compensating_id
      FROM stock_movements AS movement
      JOIN products AS product ON product.id = movement.product_id
      LEFT JOIN stock_movements AS reversal ON reversal.reversal_of = movement.id
      ORDER BY movement.created_at DESC, movement.id DESC
      ''');
    return [
      for (final row in rows)
        HistoryEntry(
          _movement(row),
          row['product_name'] as String,
          MeasurementUnit.values.firstWhere(
            (unit) => unit.storageValue == row['unit'],
          ),
          row['quantity_scale'] as int,
          row['compensating_id'] != null,
        ),
    ];
  }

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
