import 'package:sqflite/sqflite.dart';

import '../domain/measurement_unit.dart';
import '../domain/product.dart';

final class ProductRepository {
  const ProductRepository(this._executor);

  final DatabaseExecutor _executor;

  Future<List<Product>> all({bool activeOnly = false}) async {
    final rows = await _executor.query(
      'products',
      where: activeOnly ? 'is_active = ?' : null,
      whereArgs: activeOnly ? [1] : null,
      orderBy: 'name COLLATE NOCASE, id',
    );
    return rows.map(_product).toList(growable: false);
  }

  Future<Product?> find(int id) async {
    final rows = await _executor.query(
      'products',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : _product(rows.single);
  }

  Future<int> insert({
    required String name,
    required MeasurementUnit unit,
    required int quantityScale,
    required int minStock,
  }) {
    final now = DateTime.now().millisecondsSinceEpoch;
    return _executor.insert('products', {
      'name': name,
      'unit': unit.storageValue,
      'quantity_scale': quantityScale,
      'min_stock': minStock,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<void> updateDetails(
    Product product, {
    required String name,
    required int minStock,
  }) => _update(product, {'name': name, 'min_stock': minStock});

  Future<void> setActive(Product product, bool isActive) =>
      _update(product, {'is_active': isActive ? 1 : 0});

  Future<void> _update(Product product, Map<String, Object?> values) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final lastUpdated = product.updatedAt.millisecondsSinceEpoch;
    await _executor.update(
      'products',
      {...values, 'updated_at': now < lastUpdated ? lastUpdated : now},
      where: 'id = ?',
      whereArgs: [product.id],
    );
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

  static DateTime _utc(int milliseconds) {
    if (milliseconds < 0 || milliseconds > 8640000000000000) {
      throw StateError('Stored timestamp is out of range.');
    }
    return DateTime.fromMillisecondsSinceEpoch(milliseconds, isUtc: true);
  }
}
