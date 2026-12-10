import 'dart:async';

import 'package:depo_takip/app/depo_takip_app.dart';
import 'package:depo_takip/core/database/database_provider.dart';
import 'package:depo_takip/core/database/inventory_database.dart';
import 'package:depo_takip/features/inventory/application/inventory_service.dart';
import 'package:depo_takip/features/inventory/application/movement_submission.dart';
import 'package:depo_takip/features/inventory/domain/inventory_error.dart';
import 'package:depo_takip/features/inventory/domain/stock_movement.dart';
import 'package:depo_takip/features/products/application/product_service.dart';
import 'package:depo_takip/features/products/domain/measurement_unit.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  testWidgets(
    'Mal giriş ve çıkışı panoya döner, stoğu yeniler ve açıklamaları saklar',
    (tester) async {
      final storage = _storage();
      addTearDown(storage.close);
      final product = await tester.runAsync(
        () => ProductService(storage).create(
          name: 'Deneme Sıvısı',
          unit: MeasurementUnit.litre,
          minimumStock: '0',
        ),
      );
      await tester.pumpWidget(_app(storage));
      await _wait(tester, find.text('0 L'));
      await _openFromStock(tester, 'Deneme Sıvısı', 'Mal Girişi');
      await _wait(tester, find.text('Girişi Kaydet'));
      await tester.pumpAndSettle();
      expect(find.text('Deneme Sıvısı'), findsOneWidget);

      await tester.enterText(_quantity, '1,25');
      await tester.enterText(_person, 'Deneme Tedarikçisi');
      await tester.enterText(_note, 'Sentetik giriş');
      await tester.pump();
      expect(find.text('1,25 L'), findsOneWidget);
      await tester.ensureVisible(_save);
      await tester.pump();
      await tester.tap(_save);
      await _wait(tester, find.text('Mal girişi kaydedildi.'));
      await _wait(
        tester,
        find.descendant(of: _dashboard, matching: find.text('1,25 L')),
      );
      await tester.pumpAndSettle();
      expect(_save, findsNothing);

      await _openFromStock(tester, 'Deneme Sıvısı', 'Mal Çıkışı');
      await _wait(tester, find.text('Çıkışı Kaydet'));
      await tester.enterText(_quantity, '2');
      await tester.pump();
      expect(find.text('Çıkış için yeterli stok yok.'), findsOneWidget);
      expect(tester.widget<FilledButton>(_save).onPressed, isNull);
      await tester.enterText(_quantity, '0,25');
      await tester.enterText(_person, 'Deneme Alıcısı');
      await tester.enterText(_note, 'Sentetik çıkış');
      await tester.ensureVisible(_save);
      await tester.pump();
      await tester.tap(_save);
      await _wait(tester, find.text('Mal çıkışı kaydedildi.'));
      await _wait(
        tester,
        find.descendant(of: _dashboard, matching: find.text('1 L')),
      );
      await tester.pumpAndSettle();
      expect(_save, findsNothing);
      final rows = await tester.runAsync(() async {
        final db = await storage.open();
        return db.query('stock_movements', orderBy: 'id');
      });
      expect(rows, hasLength(2));
      expect(rows!.first, containsPair('person', 'Deneme Tedarikçisi'));
      expect(rows.first, containsPair('note', 'Sentetik giriş'));
      expect(rows.last, containsPair('person', 'Deneme Alıcısı'));
      expect(rows.last, containsPair('note', 'Sentetik çıkış'));
      final stock = await tester.runAsync(
        () => InventoryService(storage).stockFor(product!.id),
      );
      expect(stock!.quantity, 1000);
    },
  );

  testWidgets(
    'Adet kesri reddedilir ve belirsiz kayıt aynı istekle yinelenir',
    (tester) async {
      final storage = _storage();
      addTearDown(storage.close);
      await tester.runAsync(
        () => ProductService(storage).create(
          name: 'Deneme Parçası',
          unit: MeasurementUnit.piece,
          minimumStock: '0',
        ),
      );
      final attempts = <MovementSubmission>[];
      final release = Completer<void>();
      await tester.pumpWidget(
        _app(
          storage,
          writer: (request) async {
            attempts.add(request);
            if (attempts.length == 1) await release.future;
            await request.write(InventoryService(storage));
            if (attempts.length == 1) {
              throw PersistenceFailure(
                StateError('sentetik onay kaybı'),
                StackTrace.current,
              );
            }
          },
        ),
      );
      await _wait(tester, find.text('0 adet'));
      await _openFromStock(tester, 'Deneme Parçası', 'Mal Girişi');
      await _wait(tester, find.text('Girişi Kaydet'));
      await tester.enterText(_quantity, '0,5');
      await tester.pump();
      expect(
        find.text('Miktar, ürünün izin verdiği hassasiyeti aşıyor.'),
        findsOneWidget,
      );
      await tester.enterText(_quantity, '2');
      await tester.enterText(_note, 'Sentetik tekrar');
      await tester.ensureVisible(_save);
      await tester.pump();
      await tester.tap(_save);
      await _wait(tester, find.text('Kaydediliyor…'));
      expect(tester.widget<FilledButton>(_save).onPressed, isNull);
      expect(attempts, hasLength(1));
      release.complete();
      await _wait(tester, find.textContaining('Kaydın sonucu doğrulanamadı'));
      expect(tester.widget<TextField>(_quantity).enabled, isFalse);
      expect(
        tester.widget<TextField>(_note).controller!.text,
        'Sentetik tekrar',
      );
      await tester.ensureVisible(_save);
      await tester.pump();
      await tester.tap(_save);
      await _wait(tester, find.text('Mal girişi kaydedildi.'));
      await _wait(
        tester,
        find.descendant(of: _dashboard, matching: find.text('2 adet')),
      );
      await tester.pumpAndSettle();
      expect(_save, findsNothing);
      expect(attempts, hasLength(2));
      expect(attempts.last, same(attempts.first));
      final rows = await tester.runAsync(
        () async => (await storage.open()).query('stock_movements'),
      );
      expect(rows, hasLength(1));
      expect(
        rows!.single,
        containsPair('type', StockMovementType.incoming.storageValue),
      );
    },
  );
}

final _dashboard = find.byKey(const PageStorageKey('dashboard'));
final _quantity = find.byKey(const ValueKey('movement-quantity'));
final _person = find.byKey(const ValueKey('movement-person'));
final _note = find.byKey(const ValueKey('movement-note'));
final _save = find.byKey(const ValueKey('movement-save'));

InventoryDatabase _storage() => InventoryDatabase(
  factory: databaseFactoryFfiNoIsolate,
  path: inMemoryDatabasePath,
);

Widget _app(
  InventoryDatabase storage, {
  Future<void> Function(MovementSubmission)? writer,
}) => ProviderScope(
  overrides: [
    inventoryDatabaseProvider.overrideWithValue(storage),
    if (writer != null) movementWriterProvider.overrideWithValue(writer),
  ],
  child: const DepoTakipApp(),
);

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

Future<void> _openFromStock(
  WidgetTester tester,
  String product,
  String action,
) async {
  final row = find.text(product);
  await tester.ensureVisible(row);
  await tester.pump();
  await tester.tap(row);
  await tester.pumpAndSettle();
  await tester.tap(
    find.descendant(of: find.byType(BottomSheet), matching: find.text(action)),
  );
}
