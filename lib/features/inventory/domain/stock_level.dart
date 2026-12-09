import '../../products/domain/product.dart';

final class StockLevel {
  const StockLevel({required this.product, required this.quantity});

  final Product product;
  final int quantity;

  bool get isLow => quantity <= product.minStock;
}
