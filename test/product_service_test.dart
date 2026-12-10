import 'dart:io';

import 'package:depo_takip/core/database/inventory_database.dart';
import 'package:depo_takip/features/inventory/application/inventory_service.dart';
import 'package:depo_takip/features/inventory/domain/inventory_error.dart';
import 'package:depo_takip/features/products/application/product_service.dart';
import 'package:depo_takip/features/products/data/product_repository.dart';
import 'package:depo_takip/features/products/domain/measurement_unit.dart';
import 'package:depo_takip/features/products/domain/product.dart';
import 'package:depo_takip/features/products/domain/product_error.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  group('SQLite ürün yönetimi', () {
    late Database database;
    late ProductService products;
    late InventoryService inventory;

    setUp(() async {
      final storage = InventoryDatabase(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      addTearDown(storage.close);
      database = await storage.open();
      products = ProductService(storage);
      inventory = InventoryService(storage);
    });

    Future<Product> create(
      String name, {
      MeasurementUnit unit = MeasurementUnit.litre,
      String minimum = '0',
    }) => products.create(name: name, unit: unit, minimumStock: minimum);

    test('ürün birimi ve kesin asgari miktarla sıfır stokta açılır', () async {
      final litre = await create('Sentetik A', minimum: '1,005');
      final kilogram = await create(
        'Sentetik B',
        unit: MeasurementUnit.kilogram,
        minimum: '2.025',
      );
      final piece = await create(
        'Sentetik C',
        unit: MeasurementUnit.piece,
        minimum: '3',
      );

      expect(litre.quantityScale, 1000);
      expect(litre.minStock, 1005);
      expect(kilogram.quantityScale, 1000);
      expect(kilogram.minStock, 2025);
      expect(piece.quantityScale, 1);
      expect(piece.minStock, 3);
      expect(litre.createdAt.isUtc, isTrue);
      expect(litre.isActive, isTrue);
      expect((await inventory.stockFor(litre.id)).quantity, 0);
      expect(await database.query('stock_movements'), isEmpty);

      final repository = ProductRepository(database);
      expect((await repository.find(litre.id))?.unit, MeasurementUnit.litre);
      expect(await repository.find(-1), isNull);
      expect(await repository.all(activeOnly: true), hasLength(3));
    });

    test('boş ad, kesirli adet ve geçersiz asgari stok reddedilir', () async {
      await expectLater(create('  \t '), throwsA(isA<InvalidProductName>()));
      await expectLater(
        create('Sentetik A', unit: MeasurementUnit.piece, minimum: '1,5'),
        throwsA(isA<InvalidMinimumStock>()),
      );
      for (final minimum in ['-1', '0,0001', '99999999999999999999999']) {
        await expectLater(
          create('Sentetik A', minimum: minimum),
          throwsA(isA<InvalidMinimumStock>()),
        );
      }
      expect(await products.list(), isEmpty);
    });

    test('Türkçe ad eşleşmesi arşivli ürünleri de kapsar', () async {
      final created = await create('  DENEME    IŞIK İNCE  ');
      await products.archive(created.id);

      await expectLater(
        create('deneme ışık ince'),
        throwsA(isA<DuplicateProductName>()),
      );
      final alternative = await create('Deneme Alternatif');
      await expectLater(
        products.update(
          id: alternative.id,
          name: 'deneme ışık ince',
          minimumStock: '0',
        ),
        throwsA(isA<DuplicateProductName>()),
      );

      final repository = ProductRepository(database);
      expect(await repository.all(), hasLength(2));
      expect(
        (await repository.all(activeOnly: true)).map((product) => product.id),
        [alternative.id],
      );
    });

    test(
      'düzenleme ürün birimini, ölçeği ve hareket geçmişini korur',
      () async {
        final original = await create(
          'Sentetik A',
          unit: MeasurementUnit.kilogram,
        );
        final movement = await inventory.receive(
          productId: original.id,
          operationId: 'synthetic-edit-entry',
          quantity: 1240,
          unit: original.unit,
          quantityScale: original.quantityScale,
        );

        final updated = await products.update(
          id: original.id,
          name: 'Sentetik B',
          minimumStock: '0,075',
        );
        expect(updated.name, 'Sentetik B');
        expect(updated.minStock, 75);
        expect(updated.unit, original.unit);
        expect(updated.quantityScale, original.quantityScale);
        expect(updated.createdAt, original.createdAt);
        expect((await inventory.stockFor(original.id)).quantity, 1240);
        expect((await inventory.movementById(movement.id))?.quantity, 1240);
      },
    );

    test(
      'stok sıfıra inince arşivlenir ve geçmişle yeniden etkinleşir',
      () async {
        final product = await create('Sentetik A');
        await inventory.receive(
          productId: product.id,
          operationId: 'synthetic-archive-entry',
          quantity: 1,
          unit: product.unit,
          quantityScale: product.quantityScale,
        );
        await expectLater(
          products.archive(product.id),
          throwsA(
            isA<ProductHasStock>().having(
              (error) => error.message,
              'message',
              'Mevcut stok: 0,001 L. Ürün arşivlenemedi.',
            ),
          ),
        );
        expect((await products.list()).single.isActive, isTrue);

        await inventory.issue(
          productId: product.id,
          operationId: 'synthetic-archive-exit',
          quantity: 1,
          unit: product.unit,
          quantityScale: product.quantityScale,
        );
        expect((await products.archive(product.id)).isActive, isFalse);
        expect(await inventory.activeStock(), isEmpty);
        expect((await products.reactivate(product.id)).isActive, isTrue);
        expect((await inventory.activeStock()).single.quantity, 0);
        expect(await database.query('stock_movements'), hasLength(2));
      },
    );

    test('yok olan ürüne değişiklik ve durum işlemi uygulanamaz', () async {
      await expectLater(
        products.update(id: -1, name: 'Sentetik A', minimumStock: '0'),
        throwsA(isA<ProductNotFound>()),
      );
      await expectLater(products.archive(-1), throwsA(isA<ProductNotFound>()));
      await expectLater(
        products.reactivate(-1),
        throwsA(isA<ProductNotFound>()),
      );
    });

    test('eşzamanlı eşdeğer eklemelerde yalnız bir ürün kaydedilir', () async {
      Future<bool> tryCreate(String name) async {
        try {
          await create(name);
          return true;
        } on DuplicateProductName {
          return false;
        }
      }

      final results = await Future.wait([
        tryCreate('Sentetik İNCE'),
        tryCreate('sentetik ince'),
      ]);
      expect(results.where((created) => created), hasLength(1));
      expect(await products.list(), hasLength(1));
    });

    test('eşzamanlı giriş ve arşivleme tutarsız durum oluşturmaz', () async {
      final product = await create('Sentetik A');

      Future<bool> tryArchive() async {
        try {
          await products.archive(product.id);
          return true;
        } on ProductHasStock {
          return false;
        }
      }

      Future<bool> tryReceive() async {
        try {
          await inventory.receive(
            productId: product.id,
            operationId: 'synthetic-archive-race',
            quantity: 1000,
            unit: product.unit,
            quantityScale: product.quantityScale,
          );
          return true;
        } on ProductArchived {
          return false;
        }
      }

      final results = await Future.wait([tryArchive(), tryReceive()]);
      expect(results.where((succeeded) => succeeded), hasLength(1));
      final current = await inventory.stockFor(product.id);
      expect(current.product.isActive, results[1]);
      expect(current.quantity, results[1] ? 1000 : 0);
    });
  });

  test('ürün düzenlemesi ve arşiv durumu yeniden açılışta korunur', () async {
    final directory = await Directory.systemTemp.createTemp('depo-products-');
    final path = p.join(directory.path, 'inventory.sqlite');
    final original = InventoryDatabase(factory: databaseFactoryFfi, path: path);
    final reopened = InventoryDatabase(factory: databaseFactoryFfi, path: path);
    addTearDown(() async {
      await original.close();
      await reopened.close();
      await databaseFactoryFfi.deleteDatabase(path);
      await directory.delete();
    });

    final products = ProductService(original);
    final created = await products.create(
      name: 'Sentetik A',
      unit: MeasurementUnit.litre,
      minimumStock: '0',
    );
    await products.update(
      id: created.id,
      name: 'Sentetik B',
      minimumStock: '1,5',
    );
    await products.archive(created.id);
    await original.close();

    final service = ProductService(reopened);
    final archived = (await service.list()).single;
    expect(archived.id, created.id);
    expect(archived.name, 'Sentetik B');
    expect(archived.minStock, 1500);
    expect(archived.isActive, isFalse);
    expect((await service.reactivate(created.id)).isActive, isTrue);
  });
}
