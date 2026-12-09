import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'inventory_database.dart';

final inventoryDatabaseProvider = Provider<InventoryDatabase>((ref) {
  final database = InventoryDatabase();
  ref.onDispose(() => unawaited(database.close()));
  return database;
});
