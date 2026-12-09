sealed class InventoryError implements Exception {
  const InventoryError(this.message);

  final String message;

  @override
  String toString() => message;
}

final class ProductNotFound extends InventoryError {
  const ProductNotFound() : super('Ürün bulunamadı.');
}

final class ProductArchived extends InventoryError {
  const ProductArchived()
    : super('Arşivlenmiş ürün için yeni hareket girilemez.');
}

final class InvalidQuantity extends InventoryError {
  const InvalidQuantity()
    : super('Miktar pozitif olmalı ve ürünün birim ve ölçeğiyle eşleşmelidir.');
}

final class InvalidOperationId extends InventoryError {
  const InvalidOperationId() : super('İşlem kimliği boş olamaz.');
}

final class InsufficientStock extends InventoryError {
  const InsufficientStock({required this.available, bool isReversal = false})
    : super(
        isReversal
            ? 'Stok yetersiz olduğu için hareket tersine çevrilemedi.'
            : 'Çıkış için yeterli stok yok.',
      );

  final int available;
}

final class DuplicateOperationConflict extends InventoryError {
  const DuplicateOperationConflict()
    : super('Bu işlem kimliği farklı bir hareket için kullanılmış.');
}

final class InvalidReversal extends InventoryError {
  const InvalidReversal()
    : super('Yalnızca mevcut bir özgün hareket tersine çevrilebilir.');
}

final class AlreadyReversed extends InventoryError {
  const AlreadyReversed() : super('Bu hareket daha önce tersine çevrilmiş.');
}

final class QuantityOverflow extends InventoryError {
  const QuantityOverflow()
    : super('Miktar veya stok desteklenen sınırı aşıyor.');
}

final class PersistenceFailure extends InventoryError {
  const PersistenceFailure(this.cause, this.stackTrace)
    : super('Stok verisine erişilemedi. İşlemi tekrar deneyin.');

  /// Diagnostic information for internal use. The user-facing message is safe.
  final Object cause;
  final StackTrace stackTrace;
}
