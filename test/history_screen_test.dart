import 'package:depo_takip/app/depo_takip_app.dart';
import 'package:depo_takip/core/database/database_provider.dart';
import 'package:depo_takip/core/database/inventory_database.dart';
import 'package:depo_takip/features/inventory/application/inventory_service.dart';
import 'package:depo_takip/features/products/application/product_service.dart';
import 'package:depo_takip/features/products/domain/measurement_unit.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  testWidgets('Hareket düzeltmesi onay ister ve özgün kaydı korur', (
    tester,
  ) async {
    final storage = InventoryDatabase(
      factory: databaseFactoryFfiNoIsolate,
      path: inMemoryDatabasePath,
    );
    addTearDown(storage.close);
    final service = InventoryService(storage);
    await tester.runAsync(() async {
      final product = await ProductService(storage).create(
        name: 'Sentetik Sıvı',
        unit: MeasurementUnit.litre,
        minimumStock: '0',
      );
      await service.receive(
        productId: product.id,
        operationId: 'synthetic-history-widget',
        quantity: 1250,
        unit: product.unit,
        quantityScale: product.quantityScale,
      );
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [inventoryDatabaseProvider.overrideWithValue(storage)],
        child: const DepoTakipApp(),
      ),
    );
    await _wait(tester, find.text('1,25 L'));
    await tester.ensureVisible(find.text('Geçmiş'));
    await tester.pump();
    await tester.tap(find.text('Geçmiş'));
    final tile = find.widgetWithText(ListTile, 'Sentetik Sıvı');
    await _wait(tester, tile);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await _wait(tester, find.text('Hareketi düzelt'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Hareketi düzelt'));
    await _wait(tester, find.text('Düzeltmeyi onayla'));
    expect(find.textContaining('düzeltme sonrası stok 0 L'), findsOneWidget);
    await tester.tap(find.text('İptal'));
    await tester.pumpAndSettle();
    expect(await tester.runAsync(service.history), hasLength(1));

    await tester.tap(find.text('Hareketi düzelt'));
    await _wait(tester, find.text('Ters kayıt oluştur'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ters kayıt oluştur'));
    await _wait(tester, find.text('Ters kayıt oluşturuldu.'));
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .popUntil((route) => route.isFirst);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Ana Sayfa'));
    await _wait(tester, find.widgetWithText(Card, '0 L'));
    final history = await tester.runAsync(service.history);
    expect(history, hasLength(2));
    expect(history!.first.isCorrection, isTrue);
    expect(history.last.reversed, isTrue);
  });
}

Future<void> _wait(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 150; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    if (finder.evaluate().isNotEmpty) break;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
  }
  expect(finder, findsWidgets);
}
