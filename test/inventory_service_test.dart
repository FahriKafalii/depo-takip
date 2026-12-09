import 'dart:io';

import 'package:depo_takip/core/database/inventory_database.dart';
import 'package:depo_takip/features/inventory/application/inventory_service.dart';
import 'package:depo_takip/features/inventory/domain/inventory_error.dart';
import 'package:depo_takip/features/inventory/domain/quantity.dart';
import 'package:depo_takip/features/inventory/domain/stock_movement.dart';
import 'package:depo_takip/features/products/domain/measurement_unit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _litre = MeasurementUnit.litre;
const _scale = 1000;
const _timestamp = 1704067200000;

Future<int> _seedProduct(
  Database database, {
  String name = 'Sentetik ürün',
  bool active = true,
  int minimum = 1000,
  MeasurementUnit unit = _litre,
  int scale = _scale,
}) => database.insert('products', {
  'name': name,
  'unit': unit.storageValue,
  'quantity_scale': scale,
  'min_stock': minimum,
  'is_active': active ? 1 : 0,
  'created_at': _timestamp,
  'updated_at': _timestamp,
});

void main() {
  setUpAll(sqfliteFfiInit);

  group('Atomik stok motoru', () {
    late Database database;
    late InventoryService service;
    late int product;

    setUp(() async {
      final storage = InventoryDatabase(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      addTearDown(storage.close);
      database = await storage.open();
      service = InventoryService(storage);
      product = await _seedProduct(database);
    });

    Future<StockMovement> receive(String id, int quantity) => service.receive(
      productId: product,
      operationId: id,
      quantity: quantity,
      unit: _litre,
      quantityScale: _scale,
    );

    Future<StockMovement> issue(String id, int quantity) => service.issue(
      productId: product,
      operationId: id,
      quantity: quantity,
      unit: _litre,
      quantityScale: _scale,
    );

    Future<int> stock() async => (await service.stockFor(product)).quantity;

    test('ilk stok sıfırdır ve aktif özette görünür', () async {
      expect(await stock(), 0);
      final overview = (await service.activeStock()).single;
      expect(overview.product.id, product);
      expect(overview.quantity, 0);
    });

    test('100 litre giriş ve 40 litre çıkış sonrası 60 litre kalır', () async {
      final incoming = await receive('incoming-100', 100000);
      expect(incoming.type, StockMovementType.incoming);
      expect(incoming.createdAt.isUtc, isTrue);
      expect(await stock(), 100000);

      final outgoing = await issue('outgoing-40', 40000);
      expect(outgoing.type, StockMovementType.outgoing);
      expect(await stock(), 60000);
      expect((await service.movementById(outgoing.id))?.id, outgoing.id);
      expect(
        (await service.movementByOperationId('outgoing-40'))?.id,
        outgoing.id,
      );
      expect(await service.movementByOperationId('unknown'), isNull);
    });

    test('çoklu hareketler ve ondalık miktarlar tam hesaplanır', () async {
      int quantity(String input) =>
          Quantity.parse(input, unit: _litre, scale: _scale);

      await receive('incoming-01', quantity('0,1'));
      await receive('incoming-02', quantity('0,2'));
      await issue('outgoing-001', quantity('0,01'));
      await issue('outgoing-002', quantity('0,02'));

      expect(await stock(), quantity('0,27'));
    });

    test('mevcut stok miktarının tamamı çıkılabilir', () async {
      await receive('initial', 1000);
      await issue('exact-depletion', 1000);
      expect(await stock(), 0);
    });

    test('yetersiz stokta hareket ve bakiye değişmez', () async {
      final incoming = await receive('initial', 1000);

      await expectLater(
        issue('insufficient', 1001),
        throwsA(isA<InsufficientStock>()),
      );

      expect(await stock(), 1000);
      expect(await service.movementByOperationId('insufficient'), isNull);
      expect(
        (await database.query('stock_movements')).single['id'],
        incoming.id,
      );
    });

    test('sıfır ve negatif giriş ile çıkış reddedilir', () async {
      for (final invalidQuantity in [0, -1]) {
        await expectLater(
          receive('invalid-incoming', invalidQuantity),
          throwsA(isA<InvalidQuantity>()),
        );
        await expectLater(
          issue('invalid-outgoing', invalidQuantity),
          throwsA(isA<InvalidQuantity>()),
        );
      }

      expect(await database.query('stock_movements'), isEmpty);
    });

    test('ürünün birimi ve miktar ölçeği doğrulanır', () async {
      for (final mismatch in [
        (MeasurementUnit.kilogram, _scale),
        (_litre, 100),
        (MeasurementUnit.piece, _scale),
      ]) {
        await expectLater(
          service.receive(
            productId: product,
            operationId: 'mismatch',
            quantity: 1000,
            unit: mismatch.$1,
            quantityScale: mismatch.$2,
          ),
          throwsA(isA<InvalidQuantity>()),
        );
      }
      expect(await database.query('stock_movements'), isEmpty);
    });

    test('olmayan ürün için okuma ve hareket reddedilir', () async {
      const unknown = 9999;
      await expectLater(
        service.stockFor(unknown),
        throwsA(isA<ProductNotFound>()),
      );
      await expectLater(
        service.receive(
          productId: unknown,
          operationId: 'unknown-product',
          quantity: 1000,
          unit: _litre,
          quantityScale: _scale,
        ),
        throwsA(isA<ProductNotFound>()),
      );
      expect(await database.query('stock_movements'), isEmpty);
    });

    test(
      'arşivli ürün için yeni hareket yazılmaz, ters kayıt mümkündür',
      () async {
        final original = await receive('initial', 1000);
        await database.update(
          'products',
          {'is_active': 0},
          where: 'id = ?',
          whereArgs: [product],
        );

        await expectLater(
          receive('archived-in', 1000),
          throwsA(isA<ProductArchived>()),
        );
        await expectLater(
          issue('archived-out', 1000),
          throwsA(isA<ProductArchived>()),
        );
        expect(await service.activeStock(), isEmpty);

        final reversal = await service.reverse(
          movementId: original.id,
          operationId: 'archived-reversal',
        );
        expect(reversal.reversalOf, original.id);
        expect(await stock(), 0);
      },
    );

    test(
      'aynı anlamdaki tekrar stok tükenmiş ve ürün arşivlenmişken de döner',
      () async {
        await receive('initial', 1000);
        final outgoing = await service.issue(
          productId: product,
          operationId: ' retry ',
          quantity: 1000,
          unit: _litre,
          quantityScale: _scale,
          person: ' Sentetik alıcı ',
          note: ' ',
        );
        await database.update(
          'products',
          {'is_active': 0},
          where: 'id = ?',
          whereArgs: [product],
        );

        final retry = await service.issue(
          productId: product,
          operationId: 'retry',
          quantity: 1000,
          unit: _litre,
          quantityScale: _scale,
          person: 'Sentetik alıcı',
        );

        expect(retry.id, outgoing.id);
        expect(retry.createdAt, outgoing.createdAt);
        expect(await stock(), 0);
        expect(await database.query('stock_movements'), hasLength(2));
      },
    );

    test('aynı kimlikle farklı miktar, yön veya açıklama çatışır', () async {
      await receive('same-operation', 1000);

      await expectLater(
        receive('same-operation', 1001),
        throwsA(isA<DuplicateOperationConflict>()),
      );
      await expectLater(
        issue('same-operation', 1000),
        throwsA(isA<DuplicateOperationConflict>()),
      );
      await expectLater(
        service.receive(
          productId: product,
          operationId: 'same-operation',
          quantity: 1000,
          unit: _litre,
          quantityScale: _scale,
          note: 'Sentetik açıklama',
        ),
        throwsA(isA<DuplicateOperationConflict>()),
      );
      expect(await database.query('stock_movements'), hasLength(1));
    });

    test('çıkış ters kaydı stoğu geri yükler ve özgün kaydı korur', () async {
      await receive('initial', 1000);
      final outgoing = await issue('outgoing', 375);

      final reversal = await service.reverse(
        movementId: outgoing.id,
        operationId: 'reverse-outgoing',
      );
      expect(await stock(), 1000);
      expect(reversal.productId, product);
      expect(reversal.type, StockMovementType.incoming);
      expect(reversal.quantity, outgoing.quantity);
      expect(reversal.reversalOf, outgoing.id);
      expect(
        (await service.movementById(outgoing.id))?.type,
        StockMovementType.outgoing,
      );
    });

    test(
      'giriş ters kaydı stoğu düşürür ve aynı kimlikle yinelenebilir',
      () async {
        final incoming = await receive('incoming', 1000);

        final reversal = await service.reverse(
          movementId: incoming.id,
          operationId: 'reverse-incoming',
        );
        final retry = await service.reverse(
          movementId: incoming.id,
          operationId: 'reverse-incoming',
        );

        expect(retry.id, reversal.id);
        expect(reversal.type, StockMovementType.outgoing);
        expect(reversal.quantity, incoming.quantity);
        expect(await stock(), 0);
        expect(await database.query('stock_movements'), hasLength(2));
      },
    );

    test('aynı hareket ikinci kimlikle terslenemez', () async {
      final original = await receive('original', 1000);
      await service.reverse(movementId: original.id, operationId: 'first');

      await expectLater(
        service.reverse(movementId: original.id, operationId: 'second'),
        throwsA(isA<AlreadyReversed>()),
      );
      expect(await database.query('stock_movements'), hasLength(2));
    });

    test('ters stok negatife düşecekse ters kayıt reddedilir', () async {
      final original = await receive('original', 1000);
      await issue('consumed', 1);

      await expectLater(
        service.reverse(movementId: original.id, operationId: 'too-much'),
        throwsA(isA<InsufficientStock>()),
      );
      expect(await stock(), 999);
      expect(await service.movementByOperationId('too-much'), isNull);
    });

    test('olmayan hareket ve mevcut ters kayıt terslenemez', () async {
      final original = await receive('original', 1000);
      final reversal = await service.reverse(
        movementId: original.id,
        operationId: 'reversal',
      );

      for (final movementId in [9999, reversal.id]) {
        await expectLater(
          service.reverse(
            movementId: movementId,
            operationId: 'invalid-reversal',
          ),
          throwsA(isA<InvalidReversal>()),
        );
      }
      expect(await database.query('stock_movements'), hasLength(2));
    });

    test('eşzamanlı çıkışlarda yalnızca biri geçer', () async {
      await receive('initial', 1000);

      Future<bool> tryIssue(String id) async {
        try {
          await issue(id, 600);
          return true;
        } on InsufficientStock {
          return false;
        }
      }

      final successes = await Future.wait([tryIssue('one'), tryIssue('two')]);
      expect(successes, unorderedEquals([true, false]));
      expect(await stock(), 400);
      expect(await database.query('stock_movements'), hasLength(2));
    });

    test('eşzamanlı aynı kimlik tek kayıt üretir', () async {
      final results = await Future.wait([
        receive('parallel-retry', 1000),
        receive('parallel-retry', 1000),
      ]);
      expect(results[0].id, results[1].id);
      expect(await stock(), 1000);
      expect(await database.query('stock_movements'), hasLength(1));
    });

    test('düşük stok eşiği dahil, eşik üstü ise hariçtir', () async {
      expect((await service.stockFor(product)).isLow, isTrue);
      await receive('at-minimum', 1000);
      expect((await service.stockFor(product)).isLow, isTrue);
      await receive('above-minimum', 1);
      expect((await service.stockFor(product)).isLow, isFalse);
    });

    test('aktif ürünler bağımsız bakiyelerle gösterilir', () async {
      final piece = await _seedProduct(
        database,
        minimum: 0,
        unit: MeasurementUnit.piece,
        scale: 1,
      );
      await _seedProduct(database, active: false);
      await receive('litres', 1000);
      await service.receive(
        productId: piece,
        operationId: 'pieces',
        quantity: 3,
        unit: MeasurementUnit.piece,
        quantityScale: 1,
      );
      await issue('use-litres', 200);

      final overview = {
        for (final item in await service.activeStock())
          item.product.id: item.quantity,
      };
      expect(overview, {product: 800, piece: 3});
    });

    test(
      'hareket ve toplam bakiye sınırını aşan miktarlar reddedilir',
      () async {
        const maximum = InventoryService.maxQuantity;
        await expectLater(
          receive('oversized', maximum + 1),
          throwsA(isA<QuantityOverflow>()),
        );
        await receive('maximum', maximum);
        await expectLater(
          receive('overflow', 1),
          throwsA(isA<QuantityOverflow>()),
        );
        expect(await stock(), maximum);
        expect(await database.query('stock_movements'), hasLength(1));
      },
    );

    test(
      'geçmiş toplamları SQLite tamsayı sınırını aşsa da stok tam hesaplanır',
      () async {
        const maximumSqlInteger = 9223372036854775807;
        for (final (id, type, quantity) in [
          ('legacy-in-one', 'incoming', maximumSqlInteger),
          ('legacy-in-two', 'incoming', maximumSqlInteger),
          ('legacy-out-one', 'outgoing', maximumSqlInteger),
          ('legacy-out-two', 'outgoing', maximumSqlInteger - 125),
        ]) {
          await database.insert('stock_movements', {
            'product_id': product,
            'operation_id': id,
            'type': type,
            'quantity': quantity,
            'created_at': _timestamp,
          });
        }
        expect(await stock(), 125);
        await issue('legacy-small-exit', 25);
        expect(await stock(), 100);
      },
    );

    test(
      'yazma hatasında işlem geri alınır ve aynı kimlikle yeniden denenebilir',
      () async {
        await receive('initial', 1000);
        await database.execute(
          'CREATE TABLE synthetic_write_markers (operation_id TEXT NOT NULL)',
        );
        await database.execute('''
        CREATE TRIGGER simulate_storage_failure
        AFTER INSERT ON stock_movements
        WHEN NEW.operation_id = 'retry-persistence'
        BEGIN
          INSERT INTO synthetic_write_markers VALUES (NEW.operation_id);
          SELECT RAISE(FAIL, 'synthetic failure');
        END
      ''');

        await expectLater(
          issue('retry-persistence', 500),
          throwsA(isA<PersistenceFailure>()),
        );
        expect(await stock(), 1000);
        expect(
          await service.movementByOperationId('retry-persistence'),
          isNull,
        );
        expect(await database.query('stock_movements'), hasLength(1));
        expect(await database.query('synthetic_write_markers'), isEmpty);

        await database.execute('DROP TRIGGER simulate_storage_failure');
        await issue('retry-persistence', 500);
        expect(await stock(), 500);
      },
    );
  });

  test(
    'stok ve yeniden gönderim bilgisi veritabanı yeniden açılınca korunur',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'depo-engine-test-',
      );
      final path = p.join(directory.path, 'inventory.sqlite');
      final storage = InventoryDatabase(
        factory: databaseFactoryFfi,
        path: path,
      );
      addTearDown(() async {
        await storage.close();
        await databaseFactoryFfi.deleteDatabase(path);
        await directory.delete();
      });
      final service = InventoryService(storage);
      final product = await _seedProduct(await storage.open());

      Future<StockMovement> submit(InventoryService engine) => engine.receive(
        productId: product,
        operationId: 'persisted-incoming',
        quantity: 1250,
        unit: _litre,
        quantityScale: _scale,
      );

      final movement = await submit(service);
      await storage.close();

      final reopened = InventoryService(storage);
      expect((await reopened.stockFor(product)).quantity, 1250);
      expect((await submit(reopened)).id, movement.id);
      expect(
        await (await storage.open()).query('stock_movements'),
        hasLength(1),
      );
    },
  );
}
