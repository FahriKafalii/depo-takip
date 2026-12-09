import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart' as sqlite;

import 'inventory_schema.dart';

/// Owns a local SQLite connection and opens it on first use.
class InventoryDatabase {
  InventoryDatabase({sqlite.DatabaseFactory? factory, String? path})
    : _factory = factory ?? sqlite.databaseFactory,
      _path = path;

  static const schemaVersion = 1;

  final sqlite.DatabaseFactory _factory;
  final String? _path;

  Future<sqlite.Database>? _connection;
  Future<void>? _closing;

  /// Returns the shared connection. Release it through [close].
  Future<sqlite.Database> open() {
    final closing = _closing;
    if (closing != null) {
      return closing.then((_) => open());
    }

    return _connection ??= _openDatabase().onError((
      Object error,
      StackTrace stackTrace,
    ) {
      _connection = null;
      Error.throwWithStackTrace(error, stackTrace);
    });
  }

  Future<void> close() {
    final closing = _closing;
    if (closing != null) {
      return closing;
    }

    final connection = _connection;
    if (connection == null) {
      return Future<void>.value();
    }

    return _closing = connection
        .then((database) async {
          await database.close();
          _connection = null;
        })
        .whenComplete(() => _closing = null);
  }

  Future<sqlite.Database> _openDatabase() async {
    final path =
        _path ?? p.join(await _factory.getDatabasesPath(), 'depo_takip.db');
    return _factory.openDatabase(
      path,
      options: sqlite.OpenDatabaseOptions(
        version: schemaVersion,
        singleInstance: false,
        onConfigure: (database) async {
          await database.execute('PRAGMA foreign_keys = ON');
          // SQLite runs the DELETE trigger for REPLACE only in this mode.
          await database.execute('PRAGMA recursive_triggers = ON');
        },
        onCreate: (database, version) => _applyMigrations(database, 0, version),
        onUpgrade: _applyMigrations,
        onDowngrade: (database, oldVersion, newVersion) async {
          throw StateError(
            'Database schema $oldVersion is newer than supported schema '
            '$newVersion.',
          );
        },
      ),
    );
  }

  // sqflite runs schema callbacks inside its version-change transaction.
  Future<void> _applyMigrations(
    sqlite.Database database,
    int fromVersion,
    int toVersion,
  ) async {
    if (fromVersion < 0 ||
        fromVersion >= toVersion ||
        toVersion > inventorySchemaMigrations.length) {
      throw StateError(
        'Unsupported migration from $fromVersion to $toVersion.',
      );
    }

    for (var version = fromVersion; version < toVersion; version++) {
      for (final statement in inventorySchemaMigrations[version]) {
        await database.execute(statement);
      }
    }
  }
}
