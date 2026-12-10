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

  testWidgets(
    'Ana ekran gerçek stoku, birimi ve düşük stok durumunu gösterir',
    (tester) async {
      final storage = _testStorage();
      addTearDown(storage.close);
      await tester.runAsync(() async {
        final products = ProductService(storage);
        final active = await products.create(
          name: 'Deneme Sıvısı',
          unit: MeasurementUnit.litre,
          minimumStock: '2,5',
        );
        final archived = await products.create(
          name: 'Arşiv Denemesi',
          unit: MeasurementUnit.piece,
          minimumStock: '0',
        );
        await products.archive(archived.id);
        await InventoryService(storage).receive(
          productId: active.id,
          operationId: 'synthetic-home-entry',
          quantity: 1250,
          unit: active.unit,
          quantityScale: active.quantityScale,
        );
      });

      await tester.pumpWidget(_app(storage));
      await _waitForDatabaseUpdate(tester, find.text('1,25 L'));
      expect(find.text('Güncel stok'), findsOneWidget);
      expect(find.text('Deneme Sıvısı'), findsOneWidget);
      expect(find.text('Arşiv Denemesi'), findsNothing);
      expect(find.text('Düşük stok'), findsOneWidget);

      final navigation = tester.widget<NavigationBar>(
        find.byType(NavigationBar),
      );
      expect(navigation.onDestinationSelected, isNotNull);
      expect(
        navigation.destinations.whereType<NavigationDestination>().map(
          (destination) => destination.label,
        ),
        ['Ana Sayfa', 'Ürünler', 'Geçmiş', 'Ayarlar'],
      );
    },
  );

  testWidgets(
    'Ürün eklenince ana ekran geri dönüşte kendiliğinden güncellenir',
    (tester) async {
      final storage = _testStorage();
      addTearDown(storage.close);
      await tester.runAsync(storage.open);

      await tester.pumpWidget(_app(storage));
      await _waitForDatabaseUpdate(tester, find.text('Aktif ürün yok.'));
      await tester.tap(find.text('Ürünler'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ürün ekle'));
      await tester.pumpAndSettle();
      const productName = 'Ana Ekran Denemesi';
      await tester.enterText(
        find.byKey(const ValueKey('product-name')),
        productName,
      );
      await tester.tap(find.text('Kaydet'));
      await _waitForDatabaseUpdate(
        tester,
        find.widgetWithText(ListTile, productName),
      );

      await tester.tap(find.text('Ana Sayfa'));
      await _waitForDatabaseUpdate(
        tester,
        find.widgetWithText(Card, productName),
      );
      expect(find.text('Güncel stok'), findsOneWidget);
      expect(find.text('0 L'), findsOneWidget);
      expect(find.text('Aktif ürün yok.'), findsNothing);
    },
  );
}

InventoryDatabase _testStorage() => InventoryDatabase(
  factory: databaseFactoryFfiNoIsolate,
  path: inMemoryDatabasePath,
);

Widget _app(InventoryDatabase storage) => ProviderScope(
  overrides: [inventoryDatabaseProvider.overrideWithValue(storage)],
  child: const DepoTakipApp(),
);

Future<void> _waitForDatabaseUpdate(WidgetTester tester, Finder finder) async {
  for (var frame = 0; frame < 150; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isNotEmpty) {
      break;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
  }
  expect(finder, findsOneWidget);
}
