import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../core/database/inventory_database.dart';
import '../inventory/application/inventory_service.dart';
import '../inventory/domain/inventory_error.dart';
import '../inventory/domain/stock_movement.dart';
import '../products/application/product_service.dart';
import '../products/domain/product_error.dart';

final class InvalidBackup implements Exception {
  const InvalidBackup();
  String get message => 'Yedek geçersiz, bozuk veya bu sürümle uyumlu değil.';
}

final class VerifiedBackup {
  VerifiedBackup._(this.createdAt, this._products, this._movements);
  final DateTime createdAt;
  final List<Map<String, Object?>> _products;
  final List<Map<String, Object?>> _movements;
  int get productCount => _products.length;
  int get movementCount => _movements.length;
}

final class BackupService {
  const BackupService(
    this._storage, {
    DatabaseFactory? validationFactory,
    String? privateDirectory,
  }) : _validationFactory = validationFactory,
       _privateDirectory = privateDirectory;

  static const maxBytes = 16 * 1024 * 1024;
  static const _maxProducts = 1000;
  static const _maxMovements = 50000;
  static const _format = 'depo-takip-backup';
  static const _version = 1;
  static const _productColumns = {
    'id',
    'name',
    'unit',
    'quantity_scale',
    'min_stock',
    'is_active',
    'created_at',
    'updated_at',
  };
  static const _movementColumns = {
    'id',
    'product_id',
    'operation_id',
    'type',
    'quantity',
    'person',
    'note',
    'created_at',
    'reversal_of',
  };

  final InventoryDatabase _storage;
  final DatabaseFactory? _validationFactory;
  final String? _privateDirectory;

  Future<Uint8List> capture() async {
    final database = await _storage.open();
    return database.transaction(_capture, exclusive: true);
  }

  Future<Uint8List> _capture(Transaction transaction) async {
    final products = await transaction.query(
      'products',
      orderBy: 'id',
      limit: _maxProducts + 1,
    );
    final movements = await transaction.query(
      'stock_movements',
      orderBy: 'id',
      limit: _maxMovements + 1,
    );
    if (products.length > _maxProducts || movements.length > _maxMovements)
      throw const InvalidBackup();
    final payload = jsonEncode({
      'schema': InventoryDatabase.schemaVersion,
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'products': products,
      'movements': movements,
    });
    final bytes = utf8.encode(
      jsonEncode({
        'format': _format,
        'version': _version,
        'sha256': sha256.convert(utf8.encode(payload)).toString(),
        'payload': payload,
      }),
    );
    if (bytes.length > maxBytes) throw const InvalidBackup();
    return Uint8List.fromList(bytes);
  }

  Future<VerifiedBackup> verify(Uint8List bytes) async {
    if (bytes.isEmpty || bytes.length > maxBytes) throw const InvalidBackup();
    try {
      final envelope = _map(jsonDecode(utf8.decode(bytes)), {
        'format',
        'version',
        'sha256',
        'payload',
      });
      final payload = envelope['payload'];
      if (envelope['format'] != _format ||
          envelope['version'] is! int ||
          envelope['version'] != _version ||
          payload is! String ||
          envelope['sha256'] !=
              sha256.convert(utf8.encode(payload)).toString()) {
        throw const InvalidBackup();
      }
      final bag = _map(jsonDecode(payload), {
        'schema',
        'created_at',
        'products',
        'movements',
      });
      final timestamp = bag['created_at'];
      if (bag['schema'] is! int ||
          bag['schema'] != InventoryDatabase.schemaVersion ||
          timestamp is! String ||
          !timestamp.endsWith('Z'))
        throw const InvalidBackup();
      final date = DateTime.parse(timestamp);
      if (date.toIso8601String() != timestamp) throw const InvalidBackup();
      final products = _rows(bag['products'], _productColumns, _maxProducts);
      final movements = _rows(
        bag['movements'],
        _movementColumns,
        _maxMovements,
      );
      _checkLedger(products, movements);

      final isolated = InventoryDatabase(
        factory: _validationFactory,
        path: inMemoryDatabasePath,
      );
      try {
        final db = await isolated.open();
        await db.transaction(
          (tx) => _insertRows(tx, products, movements),
          exclusive: true,
        );
        if ((await db.rawQuery('PRAGMA foreign_key_check')).isNotEmpty)
          throw const InvalidBackup();
      } finally {
        await isolated.close();
      }
      return VerifiedBackup._(date, products, movements);
    } on FormatException {
      throw const InvalidBackup();
    } on DatabaseException {
      throw const InvalidBackup();
    } on InventoryError {
      throw const InvalidBackup();
    } on ProductError {
      throw const InvalidBackup();
    }
  }

  Future<void> restore(VerifiedBackup backup) async {
    final database = await _storage.open();
    final directory = await _directory(database);
    await database.transaction((tx) async {
      final previous = await _capture(tx);
      final safety = File(p.join(directory.path, 'before_restore.depotakip'));
      final temporary = File('${safety.path}.part');
      await temporary.writeAsBytes(previous, flush: true);
      if (sha256.convert(await temporary.readAsBytes()) !=
          sha256.convert(previous)) {
        throw const FileSystemException('Safety backup verification failed.');
      }
      await temporary.rename(safety.path);

      // SQLite DDL is transactional. These changes are invisible outside this
      // exclusive restore, and both triggers are restored before commit.
      final triggers = await tx.rawQuery(
        'SELECT name, sql FROM sqlite_master WHERE type = ? AND name IN (?, ?)',
        [
          'trigger',
          'stock_movements_prevent_update',
          'stock_movements_prevent_delete',
        ],
      );
      if (triggers.length != 2) throw const InvalidBackup();
      await tx.execute('DROP TRIGGER stock_movements_prevent_update');
      await tx.execute('DROP TRIGGER stock_movements_prevent_delete');
      await tx.delete('stock_movements', where: 'reversal_of IS NOT NULL');
      await tx.delete('stock_movements');
      await tx.delete('products');
      await _insertRows(tx, backup._products, backup._movements);
      for (final trigger in triggers) {
        await tx.execute(trigger['sql'] as String);
      }
      if ((await tx.rawQuery('PRAGMA foreign_key_check')).isNotEmpty)
        throw const InvalidBackup();
    }, exclusive: true);
  }

  Future<DateTime?> lastExport() async {
    final directory = await _directory(await _storage.open());
    final file = File(p.join(directory.path, 'last_export.txt'));
    return await file.exists()
        ? DateTime.tryParse(await file.readAsString())
        : null;
  }

  Future<void> markExported() async {
    final directory = await _directory(await _storage.open());
    await File(p.join(directory.path, 'last_export.txt'))
        .writeAsString(DateTime.now().toUtc().toIso8601String(), flush: true);
  }

  Future<Uint8List?> safetyCopy() async {
    final directory = await _directory(await _storage.open());
    final file = File(p.join(directory.path, 'before_restore.depotakip'));
    return await file.exists() ? file.readAsBytes() : null;
  }

  Future<Directory> _directory(Database database) => Directory(
    _privateDirectory ?? p.join(p.dirname(database.path), 'local_backups'),
  ).create(recursive: true);

  static Future<void> _insertRows(
    Transaction tx,
    List<Map<String, Object?>> products,
    List<Map<String, Object?>> movements,
  ) async {
    final batch = tx.batch();
    for (final row in products) {
      batch.insert('products', row);
    }
    for (final row in movements) {
      batch.insert('stock_movements', row);
    }
    await batch.commit(noResult: true);
  }

  static Map<String, Object?> _map(Object? value, Set<String> fields) {
    if (value is! Map<String, Object?> ||
        value.length != fields.length ||
        !fields.every(value.containsKey))
      throw const InvalidBackup();
    return value;
  }

  static List<Map<String, Object?>> _rows(
    Object? value,
    Set<String> fields,
    int limit,
  ) {
    if (value is! List || value.length > limit) throw const InvalidBackup();
    final rows = [for (final row in value) _map(row, fields)];
    for (final row in rows) {
      _integer(row['id'], 1);
    }
    rows.sort((a, b) => (a['id'] as int).compareTo(b['id'] as int));
    return rows;
  }

  static int _integer(
    Object? value,
    int minimum, [
    int maximum = 9223372036854775807,
  ]) {
    if (value is! int || value < minimum || value > maximum)
      throw const InvalidBackup();
    return value;
  }

  static String _string(Object? value, {bool nonempty = false}) {
    if (value is! String ||
        value.length > 16384 ||
        value.contains('\u0000') ||
        (nonempty && value.trim().isEmpty))
      throw const InvalidBackup();
    return value;
  }

  static void _checkLedger(
    List<Map<String, Object?>> products,
    List<Map<String, Object?>> movements,
  ) {
    final balances = <int, int>{};
    final names = <String>{};
    for (final row in products) {
      final id = row['id'] as int;
      if (balances.containsKey(id)) throw const InvalidBackup();
      balances[id] = 0;
      if (!names.add(
        ProductService.normalizedNameKey(_string(row['name'], nonempty: true)),
      )) {
        throw const InvalidBackup();
      }
      final unit = row['unit'];
      final scale = _integer(row['quantity_scale'], 1);
      if (!['piece', 'litre', 'kilogram'].contains(unit) ||
          ![1, 10, 100, 1000].contains(scale) ||
          (unit == 'piece' && scale != 1)) {
        throw const InvalidBackup();
      }
      _integer(row['min_stock'], 0, InventoryService.maxQuantity);
      _integer(row['is_active'], 0, 1);
      final created = _integer(row['created_at'], 0, 8640000000000000);
      _integer(row['updated_at'], created, 8640000000000000);
    }
    final byId = <int, Map<String, Object?>>{};
    final operations = <String>{};
    final reversed = <int>{};
    for (final row in movements) {
      final id = row['id'] as int;
      final product = _integer(row['product_id'], 1);
      final operation = _string(row['operation_id'], nonempty: true);
      if (byId.containsKey(id) ||
          !operations.add(operation) ||
          operation.trim() != operation ||
          !balances.containsKey(product))
        throw const InvalidBackup();
      final direction = switch (row['type']) {
        'incoming' => StockMovementType.incoming,
        'outgoing' => StockMovementType.outgoing,
        _ => throw const InvalidBackup(),
      };
      final quantity = _integer(
        row['quantity'],
        1,
        InventoryService.maxQuantity,
      );
      _integer(row['created_at'], 0, 8640000000000000);
      if (row['person'] != null) _string(row['person']);
      if (row['note'] != null) _string(row['note']);
      if (row['reversal_of'] != null) {
        final originalId = _integer(row['reversal_of'], 1);
        final original = byId[originalId];
        if (original == null ||
            original['reversal_of'] != null ||
            !reversed.add(originalId) ||
            original['product_id'] != product ||
            original['quantity'] != quantity ||
            original['type'] == row['type'])
          throw const InvalidBackup();
      }
      try {
        balances[product] = InventoryService.projectedStock(
          balances[product]!,
          direction,
          quantity,
        );
      } on InventoryError {
        throw const InvalidBackup();
      }
      byId[id] = row;
    }
  }
}
