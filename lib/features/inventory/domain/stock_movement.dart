enum StockMovementType {
  incoming('incoming'),
  outgoing('outgoing');

  const StockMovementType(this.storageValue);

  final String storageValue;
}

final class StockMovement {
  StockMovement({
    required this.id,
    required this.productId,
    required String operationId,
    required this.type,
    required this.quantity,
    required DateTime createdAt,
    this.person,
    this.note,
    this.reversalOf,
  }) : operationId = operationId.trim(),
       createdAt = createdAt.toUtc() {
    if (this.operationId.isEmpty) {
      throw ArgumentError('İşlem kimliği boş olamaz.');
    }
    if (quantity <= 0) {
      throw ArgumentError('Hareket miktarı sıfırdan büyük olmalıdır.');
    }
    if (reversalOf == id) {
      throw ArgumentError('Bir stok hareketi kendisini tersine çeviremez.');
    }
  }

  final int id;
  final int productId;
  final String operationId;
  final StockMovementType type;
  final int quantity;
  final DateTime createdAt;
  final String? person;
  final String? note;
  final int? reversalOf;
}
