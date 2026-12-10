import 'dart:io';

import 'package:sqflite/sqflite.dart';

import '../../../core/database/inventory_database.dart';
import '../../products/domain/measurement_unit.dart';
import '../../products/domain/product.dart';
import '../data/inventory_repository.dart';
import '../domain/history_entry.dart';
import '../domain/inventory_error.dart';
import '../domain/stock_level.dart';
import '../domain/stock_movement.dart';

final class InventoryService {
  const InventoryService(this._database);

  /// Maximum quantity of a single movement and maximum stock of one product,
  /// expressed in its scaled storage units.
  static const maxQuantity = 1000000000000;

  final InventoryDatabase _database;

  Future<StockMovement> receive({
    required int productId,
    required String operationId,
    required int quantity,
    required MeasurementUnit unit,
    required int quantityScale,
    String? person,
    String? note,
  }) => _record(
    productId: productId,
    operationId: operationId,
    type: StockMovementType.incoming,
    quantity: quantity,
    unit: unit,
    quantityScale: quantityScale,
    person: person,
    note: note,
  );

  Future<StockMovement> issue({
    required int productId,
    required String operationId,
    required int quantity,
    required MeasurementUnit unit,
    required int quantityScale,
    String? person,
    String? note,
  }) => _record(
    productId: productId,
    operationId: operationId,
    type: StockMovementType.outgoing,
    quantity: quantity,
    unit: unit,
    quantityScale: quantityScale,
    person: person,
    note: note,
  );

  Future<StockMovement> _record({
    required int productId,
    required String operationId,
    required StockMovementType type,
    required int quantity,
    required MeasurementUnit unit,
    required int quantityScale,
    required String? person,
    required String? note,
  }) => _write((repository) async {
    final id = _operationId(operationId);
    final normalizedPerson = _optionalText(person);
    final normalizedNote = _optionalText(note);
    final existing = await repository.movementByOperationId(id);
    if (existing != null &&
        (existing.reversalOf != null ||
            existing.productId != productId ||
            existing.type != type ||
            existing.quantity != quantity ||
            !_sameDetails(existing, normalizedPerson, normalizedNote))) {
      throw const DuplicateOperationConflict();
    }

    final product = await _requireProduct(repository, productId);
    final matchesMeasurement =
        product.unit == unit && product.quantityScale == quantityScale;
    if (existing != null) {
      // Once a movement exists, SQLite prevents changes to its measurement.
      if (!matchesMeasurement) throw const DuplicateOperationConflict();
      return existing;
    }
    if (!product.isActive) throw const ProductArchived();
    if (!matchesMeasurement) throw const InvalidQuantity();

    await _validateChange(repository, productId, type, quantity);
    return repository.insertMovement(
      productId: productId,
      operationId: id,
      type: type,
      quantity: quantity,
      person: normalizedPerson,
      note: normalizedNote,
    );
  });

  Future<StockMovement> reverse({
    required int movementId,
    required String operationId,
    String? person,
    String? note,
  }) => _write((repository) async {
    final id = _operationId(operationId);
    final normalizedPerson = _optionalText(person);
    final normalizedNote = _optionalText(note);
    final existing = await repository.movementByOperationId(id);
    if (existing != null) {
      if (existing.reversalOf != movementId ||
          !_sameDetails(existing, normalizedPerson, normalizedNote)) {
        throw const DuplicateOperationConflict();
      }
      return existing;
    }

    final original = await repository.movementById(movementId);
    if (original == null || original.reversalOf != null) {
      throw const InvalidReversal();
    }
    if (await repository.hasReversal(movementId)) {
      throw const AlreadyReversed();
    }

    final type = switch (original.type) {
      StockMovementType.incoming => StockMovementType.outgoing,
      StockMovementType.outgoing => StockMovementType.incoming,
    };
    // Archived products cannot accept new movements, but their history can
    // still be corrected subject to the same stock and quantity constraints.
    await _validateChange(
      repository,
      original.productId,
      type,
      original.quantity,
      isReversal: true,
    );
    return repository.insertMovement(
      productId: original.productId,
      operationId: id,
      type: type,
      quantity: original.quantity,
      person: normalizedPerson,
      note: normalizedNote,
      reversalOf: original.id,
    );
  });

  Future<StockLevel> stockFor(int productId) => _withDatabase(
    (database) => database.transaction((transaction) async {
      final repository = InventoryRepository(transaction);
      final product = await _requireProduct(repository, productId);
      return StockLevel(
        product: product,
        quantity: await _stock(repository, productId),
      );
    }),
  );

  Future<List<StockLevel>> activeStock() => _withDatabase(
    (database) => database.transaction((transaction) async {
      final repository = InventoryRepository(transaction);
      final products = await repository.activeProducts();
      final levels = <StockLevel>[];
      for (final product in products) {
        levels.add(
          StockLevel(
            product: product,
            quantity: await _stock(repository, product.id),
          ),
        );
      }
      return levels;
    }),
  );

  Future<StockMovement?> movementById(int id) => _withDatabase(
    (database) => InventoryRepository(database).movementById(id),
  );

  Future<List<HistoryEntry>> history() =>
      _withDatabase((database) => InventoryRepository(database).history());

  Future<StockMovement?> movementByOperationId(String operationId) =>
      _withDatabase(
        (database) =>
            InventoryRepository(database)
                .movementByOperationId(_operationId(operationId)),
      );

  Future<T> _write<T>(Future<T> Function(InventoryRepository) operation) =>
      _withDatabase(
        (database) => database.transaction(
          (transaction) => operation(InventoryRepository(transaction)),
          exclusive: true,
        ),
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

  static Future<Product> _requireProduct(
    InventoryRepository repository,
    int productId,
  ) async {
    final product = await repository.product(productId);
    if (product == null) throw const ProductNotFound();
    return product;
  }

  static Future<int> _stock(
    InventoryRepository repository,
    int productId,
  ) async {
    final balance = await repository.netStock(productId);
    if (balance.isNegative) {
      throw StateError('Stored movement history has a negative balance.');
    }
    if (balance > BigInt.from(maxQuantity)) throw const QuantityOverflow();
    return balance.toInt();
  }

  static Future<void> _validateChange(
    InventoryRepository repository,
    int productId,
    StockMovementType type,
    int quantity, {
    bool isReversal = false,
  }) async {
    projectedStock(
      await _stock(repository, productId),
      type,
      quantity,
      isReversal: isReversal,
    );
  }

  /// Applies the same limits to a UI preview and an authoritative write.
  static int projectedStock(
    int available,
    StockMovementType type,
    int quantity, {
    bool isReversal = false,
  }) {
    if (quantity <= 0) throw const InvalidQuantity();
    if (quantity > maxQuantity) throw const QuantityOverflow();
    if (type == StockMovementType.outgoing && quantity > available) {
      throw InsufficientStock(available: available, isReversal: isReversal);
    }
    if (type == StockMovementType.incoming &&
        quantity > maxQuantity - available) {
      throw const QuantityOverflow();
    }
    return type == StockMovementType.incoming
        ? available + quantity
        : available - quantity;
  }

  static String _operationId(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) throw const InvalidOperationId();
    return trimmed;
  }

  static String? _optionalText(String? value) {
    final trimmed = value?.trim();
    return trimmed == '' ? null : trimmed;
  }

  static bool _sameDetails(
    StockMovement movement,
    String? normalizedPerson,
    String? normalizedNote,
  ) =>
      _optionalText(movement.person) == normalizedPerson &&
      _optionalText(movement.note) == normalizedNote;
}
