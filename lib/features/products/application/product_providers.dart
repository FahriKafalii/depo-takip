import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/database_provider.dart';
import '../domain/product.dart';
import 'product_service.dart';

final productServiceProvider = Provider<ProductService>(
  (ref) => ProductService(ref.watch(inventoryDatabaseProvider)),
);

final productsProvider = FutureProvider<List<Product>>(
  (ref) => ref.watch(productServiceProvider).list(),
);
