import 'dart:io';

import 'package:sqflite/sqflite.dart';

import '../../../core/database/inventory_database.dart';
import '../../inventory/application/inventory_service.dart';
import '../../inventory/data/inventory_repository.dart';
import '../../inventory/domain/inventory_error.dart';
import '../../inventory/domain/quantity.dart';
import '../data/product_repository.dart';
import '../domain/measurement_unit.dart';
import '../domain/product.dart';
import '../domain/product_error.dart';

final class ProductService {
  const ProductService(this._database);

  final InventoryDatabase _database;
  static final _whitespace = RegExp(r'[\s\u0085]+', unicode: true);

  Future<List<Product>> list() =>
      _withDatabase((database) => ProductRepository(database).all());

  Future<Product> create({
    required String name,
    required MeasurementUnit unit,
    required String minimumStock,
  }) => _write((transaction) async {
    final repository = ProductRepository(transaction);
    final displayName = _displayName(name);
    final scale = unit == MeasurementUnit.piece ? 1 : 1000;
    final minimum = _minimum(minimumStock, unit, scale);
    await _requireUniqueName(repository, displayName);
    final id = await repository.insert(
      name: displayName,
      unit: unit,
      quantityScale: scale,
      minStock: minimum,
    );
    return _require(repository, id);
  });

  Future<Product> update({
    required int id,
    required String name,
    required String minimumStock,
  }) => _write((transaction) async {
    final repository = ProductRepository(transaction);
    final product = await _require(repository, id);
    final displayName = _displayName(name);
    final minimum = _minimum(minimumStock, product.unit, product.quantityScale);
    await _requireUniqueName(repository, displayName, exceptId: id);
    await repository.updateDetails(
      product,
      name: displayName,
      minStock: minimum,
    );
    return _require(repository, id);
  });

  Future<Product> archive(int id) => _setActive(id, false);

  Future<Product> reactivate(int id) => _setActive(id, true);

  Future<Product> _setActive(int id, bool active) =>
      _write((transaction) async {
        final repository = ProductRepository(transaction);
        final product = await _require(repository, id);
        if (product.isActive == active) return product;

        if (!active) {
          final stock = await InventoryRepository(transaction).netStock(id);
          if (stock != BigInt.zero) {
            if (stock.isNegative ||
                stock > BigInt.from(InventoryService.maxQuantity)) {
              throw const ProductHasStock();
            }
            final amount = Quantity.format(
              stock.toInt(),
              unit: product.unit,
              scale: product.quantityScale,
            );
            throw ProductHasStock('$amount ${product.unit.symbol}');
          }
        }
        await repository.setActive(product, active);
        return _require(repository, id);
      });

  Future<T> _write<T>(Future<T> Function(Transaction) operation) =>
      _withDatabase(
        (database) => database.transaction(operation, exclusive: true),
      );

  Future<T> _withDatabase<T>(Future<T> Function(Database) operation) async {
    try {
      return await operation(await _database.open());
    } on DatabaseException catch (error, stack) {
      throw PersistenceFailure(error, stack);
    } on IOException catch (error, stack) {
      throw PersistenceFailure(error, stack);
    } on StateError catch (error, stack) {
      throw PersistenceFailure(error, stack);
    }
  }

  static Future<Product> _require(ProductRepository repository, int id) async {
    final product = await repository.find(id);
    if (product == null) throw const ProductNotFound();
    return product;
  }

  static String _displayName(String value) {
    final name = value.replaceAll(_whitespace, ' ').trim();
    if (name.isEmpty) throw const InvalidProductName();
    return name;
  }

  static String normalizedNameKey(String value) =>
      _displayName(value)
          .replaceAll('I\u0307', 'i')
          .replaceAll('İ', 'i')
          .replaceAll('I', 'ı')
          .toLowerCase();

  static Future<void> _requireUniqueName(
    ProductRepository repository,
    String name, {
    int? exceptId,
  }) async {
    final key = normalizedNameKey(name);
    final products = await repository.all();
    if (products.any(
      (product) =>
          product.id != exceptId && normalizedNameKey(product.name) == key,
    )) {
      throw const DuplicateProductName();
    }
  }

  static int _minimum(String text, MeasurementUnit unit, int scale) {
    final int value;
    try {
      value = Quantity.parse(text, unit: unit, scale: scale);
    } on FormatException {
      throw const InvalidMinimumStock();
    }
    if (value > InventoryService.maxQuantity) throw const InvalidMinimumStock();
    return value;
  }
}
