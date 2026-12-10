import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database_provider.dart';
import '../inventory/application/inventory_service.dart';
import '../inventory/domain/stock_level.dart';
import '../products/application/product_providers.dart';

final activeStockProvider = FutureProvider<List<StockLevel>>((ref) async {
  final database = ref.watch(inventoryDatabaseProvider);
  // Product changes invalidate the list and refresh this stock snapshot.
  await ref.watch(productsProvider.future);
  return InventoryService(database).activeStock();
});
