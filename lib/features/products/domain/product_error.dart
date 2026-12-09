sealed class ProductError implements Exception {
  const ProductError(this.message);

  final String message;

  @override
  String toString() => message;
}

final class InvalidProductName extends ProductError {
  const InvalidProductName() : super('Ürün adı boş olamaz.');
}

final class DuplicateProductName extends ProductError {
  const DuplicateProductName()
    : super('Bu adla bir ürün var. Arşivdeki ürünleri de kontrol edin.');
}

final class InvalidMinimumStock extends ProductError {
  const InvalidMinimumStock()
    : super(
        'Asgari stoku ölçü birimine uygun, geçerli bir miktar olarak girin.',
      );
}

final class ProductHasStock extends ProductError {
  const ProductHasStock() : super('Stoku sıfır olmayan ürün arşivlenemez.');
}
