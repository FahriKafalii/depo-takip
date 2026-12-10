import 'package:depo_takip/core/database/inventory_database.dart';
import 'package:depo_takip/features/inventory/application/inventory_service.dart';
import 'package:depo_takip/features/inventory/domain/stock_movement.dart';
import 'package:depo_takip/features/products/application/product_service.dart';
import 'package:depo_takip/features/products/domain/measurement_unit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test(
    'Geçmiş yeni kayıtları önce gösterir ve özgün/ters hareketi ayırır',
    () async {
      final db = InventoryDatabase(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      addTearDown(db.close);
      final product = await ProductService(db).create(
        name: 'ISLAK Ürün',
        unit: MeasurementUnit.litre,
        minimumStock: '0',
      );
      final service = InventoryService(db);
      final original = await service.receive(
        productId: product.id,
        operationId: 'synthetic-in',
        quantity: 1250,
        unit: product.unit,
        quantityScale: product.quantityScale,
        person: 'Deneme Tedarikçisi',
        note: 'Sentetik not',
      );
      final reversal = await service.reverse(
        movementId: original.id,
        operationId: 'synthetic-reverse',
      );
      final entries = await service.history();
      expect(entries.map((entry) => entry.movement.id), [
        reversal.id,
        original.id,
      ]);
      expect(entries.first.isCorrection, isTrue);
      expect(entries.last.reversed, isTrue);
      expect(entries.last.movement.note, 'Sentetik not');
      expect(entries.last.matches(search: 'ıslak'), isTrue);
      expect(entries.last.matches(search: 'tedarikçisi'), isTrue);
      expect(entries.last.matches(search: 'sentetik'), isTrue);
      expect(entries.last.matches(type: StockMovementType.outgoing), isFalse);
      expect(entries.last.matches(productId: product.id + 1), isFalse);
      expect(entries.last.matches(from: original.createdAt), isTrue);
      expect(entries.last.matches(before: original.createdAt), isFalse);
      expect((await service.stockFor(product.id)).quantity, 0);
    },
  );
}
