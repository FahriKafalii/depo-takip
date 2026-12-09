import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../inventory/domain/inventory_error.dart';
import '../../inventory/domain/quantity.dart';
import '../application/product_providers.dart';
import '../domain/measurement_unit.dart';
import '../domain/product.dart';
import '../domain/product_error.dart';

class ProductsScreen extends ConsumerStatefulWidget {
  const ProductsScreen({super.key});

  @override
  ConsumerState<ProductsScreen> createState() => _ProductsScreenState();
}

enum _ProductAction { edit, changeStatus }

class _ProductsScreenState extends ConsumerState<ProductsScreen> {
  bool _changingStatus = false;

  Future<void> _showEditor([Product? product]) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _ProductEditor(product: product),
    );
    if (saved != true) return;

    if (!container.disposed) container.invalidate(productsProvider);
    if (mounted) {
      _showMessage(product == null ? 'Ürün eklendi.' : 'Ürün güncellendi.');
    }
  }

  Future<void> _changeStatus(Product product) async {
    if (_changingStatus) return;
    setState(() => _changingStatus = true);
    final container = ProviderScope.containerOf(context, listen: false);
    final service = ref.read(productServiceProvider);

    try {
      if (product.isActive) {
        await service.archive(product.id);
      } else {
        await service.reactivate(product.id);
      }
      if (!container.disposed) container.invalidate(productsProvider);
      if (!mounted) return;
      _showMessage(
        product.isActive ? 'Ürün arşivlendi.' : 'Ürün etkinleştirildi.',
      );
    } on ProductError catch (error) {
      if (mounted) _showMessage(error.message);
    } on InventoryError catch (error) {
      if (mounted) _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _changingStatus = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(productsProvider);

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Ürünler'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Aktif'),
              Tab(text: 'Arşiv'),
            ],
          ),
        ),
        body: SafeArea(
          child: products.when(
            loading: () => const Center(
              child: CircularProgressIndicator(
                semanticsLabel: 'Ürünler yükleniyor',
              ),
            ),
            error: (error, _) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _errorMessage(error, 'Ürünler yüklenemedi.'),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => ref.invalidate(productsProvider),
                      child: const Text('Tekrar dene'),
                    ),
                  ],
                ),
              ),
            ),
            data: (items) => TabBarView(
              children: [
                _productList(
                  items.where((product) => product.isActive).toList(),
                  'Aktif ürün yok.',
                ),
                _productList(
                  items.where((product) => !product.isActive).toList(),
                  'Arşivlenmiş ürün yok.',
                ),
              ],
            ),
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _changingStatus ? null : _showEditor,
          icon: const Icon(Icons.add),
          label: const Text('Ürün ekle'),
        ),
      ),
    );
  }

  Widget _productList(List<Product> products, String emptyMessage) {
    if (products.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(emptyMessage, textAlign: TextAlign.center),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      itemCount: products.length,
      separatorBuilder: (_, _) => const Divider(),
      itemBuilder: (context, index) {
        final product = products[index];
        final threshold = Quantity.format(
          product.minStock,
          unit: product.unit,
          scale: product.quantityScale,
        );
        return ListTile(
          title: Text(product.name),
          subtitle: Text(
            '${product.unit.label} · Asgari stok $threshold ${product.unit.symbol}',
          ),
          trailing: PopupMenuButton<_ProductAction>(
            tooltip: 'Ürün işlemleri',
            enabled: !_changingStatus,
            onSelected: (action) {
              switch (action) {
                case _ProductAction.edit:
                  _showEditor(product);
                case _ProductAction.changeStatus:
                  _changeStatus(product);
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: _ProductAction.edit,
                child: Text('Düzenle'),
              ),
              PopupMenuItem(
                value: _ProductAction.changeStatus,
                child: Text(product.isActive ? 'Arşivle' : 'Etkinleştir'),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ProductEditor extends ConsumerStatefulWidget {
  const _ProductEditor({required this.product});

  final Product? product;

  @override
  ConsumerState<_ProductEditor> createState() => _ProductEditorState();
}

class _ProductEditorState extends ConsumerState<_ProductEditor> {
  late final TextEditingController _name;
  late final TextEditingController _minimumStock;
  late MeasurementUnit _unit;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final product = widget.product;
    _unit = product?.unit ?? MeasurementUnit.litre;
    _name = TextEditingController(text: product?.name);
    _minimumStock = TextEditingController(
      text: product == null
          ? '0'
          : Quantity.format(
              product.minStock,
              unit: product.unit,
              scale: product.quantityScale,
            ),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _minimumStock.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    final service = ref.read(productServiceProvider);
    final product = widget.product;
    try {
      if (product == null) {
        await service.create(
          name: _name.text,
          unit: _unit,
          minimumStock: _minimumStock.text,
        );
      } else {
        await service.update(
          id: product.id,
          name: _name.text,
          minimumStock: _minimumStock.text,
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } on ProductError catch (error) {
      _showError(error.message);
    } on InventoryError catch (error) {
      _showError(error.message);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        scrollable: true,
        title: Text(product == null ? 'Ürün ekle' : 'Ürünü düzenle'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const ValueKey('product-name'),
              controller: _name,
              enabled: !_saving,
              decoration: const InputDecoration(labelText: 'Ürün adı'),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),
            if (product == null)
              DropdownButtonFormField<MeasurementUnit>(
                initialValue: _unit,
                decoration: const InputDecoration(labelText: 'Ölçü birimi'),
                onChanged: _saving
                    ? null
                    : (unit) {
                        if (unit != null) setState(() => _unit = unit);
                      },
                items: [
                  for (final unit in MeasurementUnit.values)
                    DropdownMenuItem(value: unit, child: Text(unit.label)),
                ],
              )
            else
              Text('Ölçü birimi: ${_unit.label}'),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('product-minimum-stock'),
              controller: _minimumStock,
              enabled: !_saving,
              decoration: InputDecoration(
                labelText: 'Asgari stok',
                suffixText: _unit.symbol,
              ),
              keyboardType: TextInputType.numberWithOptions(
                decimal:
                    (product?.quantityScale ??
                        (_unit == MeasurementUnit.piece ? 1 : 1000)) >
                    1,
              ),
              onSubmitted: (_) => _save(),
            ),
            if (_error case final error?) ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: const Text('İptal'),
          ),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Kaydediliyor…' : 'Kaydet'),
          ),
        ],
      ),
    );
  }
}

String _errorMessage(Object error, String fallback) => switch (error) {
  ProductError(:final message) => message,
  InventoryError(:final message) => message,
  _ => fallback,
};
