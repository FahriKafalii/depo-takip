import 'package:depo_takip/app/depo_takip_app.dart';
import 'package:depo_takip/core/database/inventory_database.dart';
import 'package:depo_takip/features/home/home_stock_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test(
    'Bağlantı eşzamanlı açılışta paylaşılır ve kapanırken yeniden açılabilir',
    () async {
      final storage = InventoryDatabase(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      addTearDown(storage.close);
      final firstOpen = storage.open();
      expect(storage.open(), same(firstOpen));
      final first = await firstOpen;
      final closing = storage.close();
      expect(storage.close(), same(closing));
      final reopened = await storage.open();
      await closing;
      expect(reopened, isNot(same(first)));
      expect(await reopened.getVersion(), InventoryDatabase.schemaVersion);
      expect(
        (await reopened.rawQuery('PRAGMA foreign_keys')).single.values.single,
        1,
      );
    },
  );

  testWidgets('Küçük ekranda büyük metin ve koyu temada ana ekran okunabilir', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 600);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [activeStockProvider.overrideWith((ref) => const [])],
        child: const DepoTakipApp(),
      ),
    );
    await tester.pumpAndSettle();
    final title = find.text('Depo Takip');
    expect(Theme.of(tester.element(title)).brightness, Brightness.dark);
    expect(title, findsOneWidget);
    await tester.scrollUntilVisible(find.text('Aktif ürün yok.'), 180);
    expect(find.text('Aktif ürün yok.'), findsOneWidget);
    try {
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    } finally {
      semantics.dispose();
    }
    expect(tester.takeException(), isNull);
  });
}
