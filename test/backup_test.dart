import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:depo_takip/core/database/inventory_database.dart';
import 'package:depo_takip/features/backup/backup_service.dart';
import 'package:depo_takip/features/backup/csv_export.dart';
import 'package:depo_takip/features/inventory/application/inventory_service.dart';
import 'package:depo_takip/features/inventory/domain/inventory_error.dart';
import 'package:depo_takip/features/products/application/product_service.dart';
import 'package:depo_takip/features/products/domain/measurement_unit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);
  late InventoryDatabase source;
  late InventoryDatabase target;
  late BackupService from;
  late BackupService to;

  setUp(() async {
    final directory = await Directory.systemTemp.createTemp(
      'depo-backup-test-',
    );
    source = InventoryDatabase(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    target = InventoryDatabase(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    from = BackupService(
      source,
      validationFactory: databaseFactoryFfi,
      privateDirectory: directory.path,
    );
    to = BackupService(
      target,
      validationFactory: databaseFactoryFfi,
      privateDirectory: directory.path,
    );
    addTearDown(() async {
      await source.close();
      await target.close();
      await directory.delete(recursive: true);
    });
  });

  Future<int> scenario() async {
    final p = await ProductService(source).create(
      name: 'Deneme sıvısı',
      unit: MeasurementUnit.litre,
      minimumStock: '0',
    );
    final engine = InventoryService(source);
    await engine.receive(
      productId: p.id,
      operationId: 'synthetic-100',
      quantity: 100000,
      unit: p.unit,
      quantityScale: p.quantityScale,
    );
    final issued = await engine.issue(
      productId: p.id,
      operationId: 'synthetic-40',
      quantity: 40000,
      unit: p.unit,
      quantityScale: p.quantityScale,
    );
    expect((await engine.stockFor(p.id)).quantity, 60000);
    await expectLater(
      engine.issue(
        productId: p.id,
        operationId: 'synthetic-70',
        quantity: 70000,
        unit: p.unit,
        quantityScale: p.quantityScale,
      ),
      throwsA(isA<InsufficientStock>()),
    );
    expect((await engine.stockFor(p.id)).quantity, 60000);
    await engine.reverse(
      movementId: issued.id,
      operationId: 'synthetic-reverse-40',
    );
    expect((await engine.stockFor(p.id)).quantity, 100000);
    return p.id;
  }

  test(
    '100–40 litre akışı, ters kayıt ve yedekten geri yükleme korunur',
    () async {
      final id = await scenario();
      final backup = await to.verify(await from.capture());
      expect(backup.productCount, 1);
      expect(backup.movementCount, 3);
      await ProductService(target).create(
        name: 'Önceki ürün',
        unit: MeasurementUnit.piece,
        minimumStock: '0',
      );
      await to.restore(backup);
      final restored = InventoryService(target);
      expect((await restored.stockFor(id)).quantity, 100000);
      expect(
        (await restored.history()).map((entry) => entry.movement.operationId),
        ['synthetic-reverse-40', 'synthetic-40', 'synthetic-100'],
      );
      final safety = await to.verify((await to.safetyCopy())!);
      expect(safety.productCount, 1);
      expect(safety.movementCount, 0);
      await expectLater(
        (await target.open()).delete('stock_movements'),
        throwsA(isA<DatabaseException>()),
      );
    },
  );

  test('Bozuk özet ve uyumsuz biçim veya şema reddedilir', () async {
    await scenario();
    final bytes = await from.capture();
    final envelope = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    envelope['sha256'] = 'bad';
    await expectLater(
      to.verify(_bytes(envelope)),
      throwsA(isA<InvalidBackup>()),
    );
    envelope['version'] = 2;
    await expectLater(
      to.verify(_bytes(envelope)),
      throwsA(isA<InvalidBackup>()),
    );
    final higherSchema = _alter(bytes, (payload) => payload['schema'] = 2);
    await expectLater(to.verify(higherSchema), throwsA(isA<InvalidBackup>()));
  });

  test('Özeti geçerli olsa da hatalı FK, yinelenen kimlik, kesir ve ters kayıt reddedilir', () async {
    await scenario();
    final bytes = await from.capture();
    for (final (index, column, value) in [
      (0, 'product_id', 999),
      (1, 'operation_id', 'synthetic-100'),
      (0, 'quantity', 0.5),
      (2, 'quantity', 2),
      (0, 'type', 'outgoing'),
    ]) {
      final invalid = _alter(bytes, (payload) {
        final rows = payload['movements'] as List;
        (rows[index] as Map)[column] = value;
      });
      await expectLater(to.verify(invalid), throwsA(isA<InvalidBackup>()));
    }
  });

  test('Canlı geri yükleme başarısızsa eski tablo, geçmiş ve tetikleyiciler geri alınır', () async {
    await scenario();
    final verified = await to.verify(await from.capture());
    final old = await ProductService(target).create(
      name: 'Korunacak ürün',
      unit: MeasurementUnit.piece,
      minimumStock: '0',
    );
    final service = InventoryService(target);
    await service.receive(
      productId: old.id,
      operationId: 'previous-entry',
      quantity: 7,
      unit: old.unit,
      quantityScale: old.quantityScale,
    );
    final db = await target.open();
    await db.execute("""
      CREATE TRIGGER test_reject_restore BEFORE INSERT ON products
      WHEN NEW.name = 'Deneme sıvısı'
      BEGIN SELECT RAISE(ABORT, 'synthetic failure'); END
      """);
    await expectLater(to.restore(verified), throwsA(isA<DatabaseException>()));
    expect((await service.stockFor(old.id)).quantity, 7);
    expect(
      (await service.history()).single.movement.operationId,
      'previous-entry',
    );
    expect(await to.safetyCopy(), isNotNull);
    await expectLater(
      db.delete('stock_movements'),
      throwsA(isA<DatabaseException>()),
    );
  });

  test(
    'CSV Türkçe BOM, kesin ondalık, kaçış ve formül koruması içerir',
    () async {
      final p = await ProductService(source).create(
        name: ' =Deneme Ürünü',
        unit: MeasurementUnit.litre,
        minimumStock: '0',
      );
      final engine = InventoryService(source);
      await engine.receive(
        productId: p.id,
        operationId: 'synthetic-csv',
        quantity: 1250,
        unit: p.unit,
        quantityScale: p.quantityScale,
        person: '@sentetik',
        note: 'satır; "bir"\nson',
      );
      final stock = CsvExport.stock(await engine.activeStock());
      expect(stock.take(3), [239, 187, 191]);
      expect(utf8.decode(stock), contains('"\'=Deneme Ürünü";"1,25";"Litre"'));
      final history = utf8.decode(CsvExport.history(await engine.history()));
      expect(history, contains('"\'@sentetik"'));
      expect(history, contains('"satır; ""bir""\nson"'));
    },
  );
}

Uint8List _bytes(Object object) =>
    Uint8List.fromList(utf8.encode(jsonEncode(object)));

Uint8List _alter(Uint8List original, void Function(Map<String, dynamic>) edit) {
  final envelope = jsonDecode(utf8.decode(original)) as Map<String, dynamic>;
  final payload =
      jsonDecode(envelope['payload'] as String) as Map<String, dynamic>;
  edit(payload);
  final updated = jsonEncode(payload);
  envelope['payload'] = updated;
  envelope['sha256'] = sha256.convert(utf8.encode(updated)).toString();
  return _bytes(envelope);
}
