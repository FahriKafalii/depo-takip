import 'measurement_unit.dart';

final class Product {
  Product({
    required this.id,
    required String name,
    required this.unit,
    required this.quantityScale,
    required this.minStock,
    required this.isActive,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) : name = name.trim(),
       createdAt = createdAt.toUtc(),
       updatedAt = updatedAt.toUtc() {
    if (this.name.isEmpty) {
      throw ArgumentError('Ürün adı boş olamaz.');
    }
    if (!unit.allowsScale(quantityScale)) {
      throw ArgumentError('Ölçek, ürünün ölçü birimiyle uyumlu değil.');
    }
    if (minStock < 0) {
      throw ArgumentError('Asgari stok negatif olamaz.');
    }
  }

  final int id;
  final String name;
  final MeasurementUnit unit;
  final int quantityScale;
  final int minStock;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;
}
