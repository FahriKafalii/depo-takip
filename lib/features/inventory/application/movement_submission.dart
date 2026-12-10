import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/database_provider.dart';
import '../../products/domain/product.dart';
import '../domain/inventory_error.dart';
import '../domain/stock_movement.dart';
import 'inventory_service.dart';

final inventoryServiceProvider = Provider<InventoryService>(
  (ref) => InventoryService(ref.watch(inventoryDatabaseProvider)),
);

final movementWriterProvider =
    Provider<Future<void> Function(MovementSubmission)>((ref) {
      final service = ref.watch(inventoryServiceProvider);
      return (request) => request.write(service);
    });

final movementAttemptsProvider = Provider<MovementAttempts>(
  (ref) => MovementAttempts(),
);

final class MovementSubmission {
  MovementSubmission({
    required this.type,
    required this.product,
    required this.quantity,
    required this.person,
    required this.note,
  }) : operationId = newMovementOperationId();

  static final _random = Random.secure();

  static String newMovementOperationId() => List.generate(
    16,
    (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
  final String operationId;
  final StockMovementType type;
  final Product product;
  final int quantity;
  final String person;
  final String note;

  Future<void> write(InventoryService service) async {
    final method = type == StockMovementType.incoming
        ? service.receive
        : service.issue;
    await method(
      productId: product.id,
      operationId: operationId,
      quantity: quantity,
      unit: product.unit,
      quantityScale: product.quantityScale,
      person: person,
      note: note,
    );
  }
}

/// Keeps unconfirmed requests for the lifetime of the app's provider scope.
final class MovementAttempts {
  final _pending = <StockMovementType, MovementSubmission>{};
  final _busy = <StockMovementType>{};

  bool get hasPending => _pending.isNotEmpty;

  MovementSubmission? pending(StockMovementType type) => _pending[type];

  Future<bool> submit(
    MovementSubmission request,
    Future<void> Function(MovementSubmission) write,
  ) async {
    if (!_busy.add(request.type)) return false;
    final pending = _pending.putIfAbsent(request.type, () => request);
    try {
      await write(pending);
      _pending.remove(request.type);
      return true;
    } on PersistenceFailure {
      rethrow;
    } on InventoryError {
      _pending.remove(request.type);
      rethrow;
    } finally {
      _busy.remove(request.type);
    }
  }
}
