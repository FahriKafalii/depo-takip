import 'dart:io';

import 'package:depo_takip/core/database/inventory_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _timestamp = 1704067200000;

Map<String, Object?> _product() => {
  'name': 'Sentetik ürün',
  'unit': 'litre',
  'quantity_scale': 1000,
  'min_stock': 250,
  'is_active': 1,
  'created_at': _timestamp,
  'updated_at': _timestamp,
};

Map<String, Object?> _movement(int productId, String operationId) => {
  'product_id': productId,
  'operation_id': operationId,
  'type': 'incoming',
  'quantity': 1250,
  'created_at': _timestamp,
};

void main() {
  setUpAll(sqfliteFfiInit);

  group('Stok veritabanı şeması', () {
    late Database database;

    setUp(() async {
      final inventory = InventoryDatabase(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      addTearDown(inventory.close);
      database = await inventory.open();
    });

    test('veritabanı sürüm 1 ve beklenen sütunlarla açılır', () async {
      expect(await database.getVersion(), 1);

      final tables = await database.rawQuery(
        'SELECT name FROM sqlite_master WHERE type = ? AND name IN (?, ?)',
        ['table', 'products', 'stock_movements'],
      );
      expect(
        tables.map((row) => row['name']),
        unorderedEquals(['products', 'stock_movements']),
      );

      final products = await database.rawQuery('PRAGMA table_info(products)');
      expect(
        products.map((row) => row['name']),
        unorderedEquals([
          'id',
          'name',
          'unit',
          'quantity_scale',
          'min_stock',
          'is_active',
          'created_at',
          'updated_at',
        ]),
      );

      final movements = await database.rawQuery(
        'PRAGMA table_info(stock_movements)',
      );
      expect(
        movements.map((row) => row['name']),
        unorderedEquals([
          'id',
          'product_id',
          'operation_id',
          'type',
          'quantity',
          'person',
          'note',
          'created_at',
          'reversal_of',
        ]),
      );
    });

    test('yabancı anahtar denetimi bağlantıda etkinleşir', () async {
      final result = await database.rawQuery('PRAGMA foreign_keys');
      expect(result.single.values.single, 1);
    });

    test('geçerli ürün eklenir', () async {
      final product = _product();
      final id = await database.insert('products', product);
      expect(await database.query('products'), [
        {'id': id, ...product},
      ]);
    });

    test('eksik, boş ve yalnızca boşluk içeren adlar reddedilir', () async {
      for (final name in [null, '', '   ', '\t\n']) {
        await expectLater(
          database.insert('products', {..._product(), 'name': name}),
          throwsA(isA<DatabaseException>()),
        );
      }
      expect(await database.query('products'), isEmpty);
    });

    test('negatif ve kesirli minimum stok reddedilir', () async {
      for (final minimum in [-1, 0.25]) {
        await expectLater(
          database.insert('products', {..._product(), 'min_stock': minimum}),
          throwsA(isA<DatabaseException>()),
        );
      }
    });

    test('geçersiz birim ve miktar ölçekleri reddedilir', () async {
      for (final values in <Map<String, Object?>>[
        {'unit': 'invalid'},
        {'quantity_scale': 0},
        {'quantity_scale': 10000},
        {'unit': 'piece', 'quantity_scale': 10},
      ]) {
        await expectLater(
          database.insert('products', {..._product(), ...values}),
          throwsA(isA<DatabaseException>()),
        );
      }
      final id = await database.insert('products', {
        ..._product(),
        'unit': 'piece',
        'quantity_scale': 1,
      });
      expect(id, greaterThan(0));
    });

    test('geçerli hareket ve isteğe bağlı alanlar saklanır', () async {
      final productId = await database.insert('products', _product());
      final movement = {
        ..._movement(productId, 'operation-1'),
        'person': 'Sentetik alıcı',
        'note': 'Sentetik açıklama',
      };
      final id = await database.insert('stock_movements', movement);
      expect(await database.query('stock_movements'), [
        {'id': id, ...movement, 'reversal_of': null},
      ]);
    });

    test('sıfır, negatif ve kesirli hareket miktarı reddedilir', () async {
      final productId = await database.insert('products', _product());
      for (final quantity in [0, -1, 1.5]) {
        await expectLater(
          database.insert('stock_movements', {
            ..._movement(productId, 'operation-1'),
            'quantity': quantity,
          }),
          throwsA(isA<DatabaseException>()),
        );
      }
    });

    test('tanımsız hareket türü reddedilir', () async {
      final productId = await database.insert('products', _product());
      await expectLater(
        database.insert('stock_movements', {
          ..._movement(productId, 'operation-1'),
          'type': 'invalid',
        }),
        throwsA(isA<DatabaseException>()),
      );
    });

    test('olmayan ürüne ve harekete başvuru reddedilir', () async {
      await expectLater(
        database.insert('stock_movements', _movement(99, 'operation-1')),
        throwsA(isA<DatabaseException>()),
      );

      final productId = await database.insert('products', _product());
      await expectLater(
        database.insert('stock_movements', {
          ..._movement(productId, 'operation-1'),
          'reversal_of': 99,
        }),
        throwsA(isA<DatabaseException>()),
      );
    });

    test('aynı işlem kimliği ikinci kez kullanılamaz', () async {
      final productId = await database.insert('products', _product());
      final movement = _movement(productId, 'operation-1');
      await database.insert('stock_movements', movement);
      await expectLater(
        database.insert('stock_movements', movement),
        throwsA(isA<DatabaseException>()),
      );
      expect(await database.query('stock_movements'), hasLength(1));
    });

    test('aynı özgün hareket ikinci kez terslenemez', () async {
      final productId = await database.insert('products', _product());
      final originalId = await database.insert(
        'stock_movements',
        _movement(productId, 'operation-original'),
      );
      final reversal = {
        ..._movement(productId, 'operation-reversal'),
        'reversal_of': originalId,
        'type': 'outgoing',
      };
      await database.insert('stock_movements', reversal);
      await expectLater(
        database.insert('stock_movements', {
          ...reversal,
          'operation_id': 'operation-duplicate-reversal',
        }),
        throwsA(isA<DatabaseException>()),
      );
      expect(await database.query('stock_movements'), hasLength(2));
    });

    test('hareket kendi kimliğini ters kayıt olarak kullanamaz', () async {
      final productId = await database.insert('products', _product());
      await expectLater(
        database.insert('stock_movements', {
          ..._movement(productId, 'operation-1'),
          'id': 42,
          'reversal_of': 42,
        }),
        throwsA(isA<DatabaseException>()),
      );
    });

    test('geçmişi olan ürün silinemez', () async {
      final productId = await database.insert('products', _product());
      await database.insert('stock_movements', _movement(productId, 'op-1'));
      await expectLater(
        database.delete('products', where: 'id = ?', whereArgs: [productId]),
        throwsA(isA<DatabaseException>()),
      );
      expect(await database.query('products'), hasLength(1));
    });

    test('ilk hareketten sonra ürünün birimi ve ölçeği korunur', () async {
      final productId = await database.insert('products', _product());
      final changed = await database.update(
        'products',
        {'unit': 'kilogram'},
        where: 'id = ?',
        whereArgs: [productId],
      );
      expect(changed, 1);

      await database.insert('stock_movements', _movement(productId, 'op-1'));
      for (final values in [
        {'unit': 'litre'},
        {'quantity_scale': 100},
      ]) {
        await expectLater(
          database.update(
            'products',
            values,
            where: 'id = ?',
            whereArgs: [productId],
          ),
          throwsA(isA<DatabaseException>()),
        );
      }

      final archived = await database.update(
        'products',
        {'is_active': 0},
        where: 'id = ?',
        whereArgs: [productId],
      );
      expect(archived, 1);
    });

    test(
      'geçmiş hareket güncellenemez, silinemez veya değiştirilemez',
      () async {
        final productId = await database.insert('products', _product());
        final id = await database.insert(
          'stock_movements',
          _movement(productId, 'operation-1'),
        );
        await expectLater(
          database.update(
            'stock_movements',
            {'quantity': 2},
            where: 'id = ?',
            whereArgs: [id],
          ),
          throwsA(isA<DatabaseException>()),
        );
        await expectLater(
          database.delete('stock_movements', where: 'id = ?', whereArgs: [id]),
          throwsA(isA<DatabaseException>()),
        );
        await expectLater(
          database.insert('stock_movements', {
            ..._movement(productId, 'operation-1'),
            'quantity': 2,
          }, conflictAlgorithm: ConflictAlgorithm.replace),
          throwsA(isA<DatabaseException>()),
        );
        expect(
          (await database.query('stock_movements')).single['quantity'],
          1250,
        );
      },
    );
  });

  test('kapatıp açınca kayıtlar ve yabancı anahtar denetimi korunur', () async {
    final directory = await Directory.systemTemp.createTemp('depo-takip-test-');
    final path = p.join(directory.path, 'inventory.sqlite');
    final inventory = InventoryDatabase(
      factory: databaseFactoryFfi,
      path: path,
    );
    addTearDown(() async {
      await inventory.close();
      await databaseFactoryFfi.deleteDatabase(path);
      await directory.delete();
    });

    final before = await inventory.open();
    final productId = await before.insert('products', _product());
    final movementId = await before.insert(
      'stock_movements',
      _movement(productId, 'operation-persisted'),
    );
    await inventory.close();

    final after = await inventory.open();
    expect(after, isNot(same(before)));
    expect(await after.getVersion(), 1);
    expect(
      (await after.rawQuery('PRAGMA foreign_keys')).single.values.single,
      1,
    );
    expect((await after.query('products')).single['id'], productId);
    expect((await after.query('stock_movements')).single, {
      'id': movementId,
      ..._movement(productId, 'operation-persisted'),
      'person': null,
      'note': null,
      'reversal_of': null,
    });
  });
}
