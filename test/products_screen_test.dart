import 'package:depo_takip/core/database/database_provider.dart';
import 'package:depo_takip/core/database/inventory_database.dart';
import 'package:depo_takip/features/products/presentation/products_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  testWidgets('Ürün ekleme, düzenleme ve arşivleme arayüzden kalıcıdır', (
    tester,
  ) async {
    final storage = InventoryDatabase(
      factory: databaseFactoryFfiNoIsolate,
      path: inMemoryDatabasePath,
    );
    addTearDown(storage.close);
    final database = await tester.runAsync(storage.open);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [inventoryDatabaseProvider.overrideWithValue(storage)],
        child: const MaterialApp(home: ProductsScreen()),
      ),
    );
    await _waitForDatabaseUpdate(tester, find.text('Aktif ürün yok.'));

    await tester.tap(find.text('Ürün ekle'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('product-name')),
      'Deneme Sıvısı',
    );
    await tester.enterText(
      find.byKey(const ValueKey('product-minimum-stock')),
      '1,25',
    );
    await tester.tap(find.text('Kaydet'));
    await _waitForDatabaseUpdate(
      tester,
      find.widgetWithText(ListTile, 'Deneme Sıvısı'),
    );
    expect(find.text('Asgari stok: 1,25 L'), findsOneWidget);
    await _waitForDatabaseUpdate(tester, find.text('Mevcut stok: 0 L'));

    await tester.tap(find.byTooltip('Ürün işlemleri'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Düzenle'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('product-name')),
      'Deneme Sıvısı 2',
    );
    await tester.tap(find.text('Kaydet'));
    await _waitForDatabaseUpdate(
      tester,
      find.widgetWithText(ListTile, 'Deneme Sıvısı 2'),
    );

    await tester.tap(find.byTooltip('Ürün işlemleri'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Arşivle'));
    await tester.pumpAndSettle();
    expect(find.text('Ürünü arşivle'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Arşivle'));
    await _waitForDatabaseUpdate(tester, find.text('Aktif ürün yok.'));
    await tester.tap(find.text('Arşiv'));
    await tester.pumpAndSettle();
    expect(find.text('Deneme Sıvısı 2'), findsOneWidget);

    final rows = await tester.runAsync(() => database!.query('products'));
    expect(rows!.single, containsPair('min_stock', 1250));
    expect(rows.single, containsPair('is_active', 0));
  });
}

Future<void> _waitForDatabaseUpdate(WidgetTester tester, Finder finder) async {
  // SQLite can complete on the real event loop while widget time is simulated.
  for (var frame = 0; frame < 150; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isNotEmpty) {
      await tester.pumpAndSettle();
      break;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
  }
  expect(finder, findsOneWidget);
}
