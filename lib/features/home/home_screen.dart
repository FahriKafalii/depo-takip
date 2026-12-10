import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../app/status_colors.dart';
import '../inventory/domain/inventory_error.dart';
import '../inventory/domain/quantity.dart';
import '../inventory/domain/stock_level.dart';
import '../inventory/domain/stock_movement.dart';
import '../inventory/presentation/movement_screen.dart';
import '../products/application/product_providers.dart';
import 'home_stock_provider.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key, required this.onProducts});

  final VoidCallback onProducts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stock = ref.watch(activeStockProvider);
    final theme = Theme.of(context);
    final levels = stock.value;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          key: const PageStorageKey('dashboard'),
          padding: Design.pagePadding,
          children: [
            Row(
              children: [
                ItemIcon(
                  Icons.warehouse_outlined,
                  color: theme.colorScheme.onPrimaryContainer,
                ),
                const SizedBox(width: Design.gap),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Depo Takip', style: theme.textTheme.headlineMedium),
                      Text(
                        'Çevrimdışı stok yönetimi',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: Design.section),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _SummaryCard(
                    label: 'Aktif Ürünler',
                    count: levels?.length,
                    icon: Icons.inventory_2_outlined,
                  ),
                ),
                const SizedBox(width: Design.gap),
                Expanded(
                  child: _SummaryCard(
                    label: 'Düşük Stok',
                    count: levels?.where((level) => level.isLow).length,
                    icon: Icons.warning_amber_rounded,
                    color: warningAccent(context),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Design.inset),
            Row(
              children: [
                Expanded(
                  child: _MovementAction(
                    incoming: true,
                    onPressed: () =>
                        _openMovement(context, StockMovementType.incoming),
                  ),
                ),
                const SizedBox(width: Design.gap),
                Expanded(
                  child: _MovementAction(
                    incoming: false,
                    onPressed: () =>
                        _openMovement(context, StockMovementType.outgoing),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Design.section),
            const SectionHeading('Güncel stok'),
            const SizedBox(height: Design.gap),
            ...stock.when(
              loading: () => <Widget>[
                const Padding(
                  padding: EdgeInsets.all(Design.section),
                  child: Center(
                    child: CircularProgressIndicator(
                      semanticsLabel: 'Stok bilgisi yükleniyor',
                    ),
                  ),
                ),
              ],
              error: (error, _) => <Widget>[
                FeedbackPanel(
                  icon: Icons.error_outline,
                  title: 'Stok bilgisi yüklenemedi.',
                  description: error is InventoryError ? error.message : null,
                  actionLabel: 'Tekrar dene',
                  onAction: () {
                    ref.invalidate(productsProvider);
                    ref.invalidate(activeStockProvider);
                  },
                ),
              ],
              data: (items) => items.isEmpty
                  ? <Widget>[
                      FeedbackPanel(
                        icon: Icons.inventory_2_outlined,
                        title: 'Aktif ürün yok.',
                        actionLabel: 'Ürün eklemeye git',
                        onAction: onProducts,
                      ),
                    ]
                  : [for (final level in items) _StockRow(level: level)],
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.label,
    required this.count,
    required this.icon,
    this.color,
  });
  final String label;
  final int? count;
  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Design.inset),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: color ?? theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: Design.gap),
                Expanded(child: Text(label, style: theme.textTheme.bodySmall)),
              ],
            ),
            const SizedBox(height: Design.gap),
            Text(
              count?.toString() ?? '—',
              style: Design.quantity(context, color: color),
            ),
          ],
        ),
      ),
    );
  }
}

class _MovementAction extends StatelessWidget {
  const _MovementAction({required this.incoming, required this.onPressed});
  final bool incoming;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => FilledButton(
    style: FilledButton.styleFrom(
      backgroundColor: incoming ? Design.entryFill : Design.exitFill,
      foregroundColor: Colors.white,
      padding: const EdgeInsets.symmetric(
        horizontal: Design.gap,
        vertical: Design.gap,
      ),
    ),
    onPressed: onPressed,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(incoming ? Icons.call_received : Icons.call_made, size: 18),
        const SizedBox(width: Design.gap),
        Flexible(
          child: Text(
            incoming ? 'Mal Girişi' : 'Mal Çıkışı',
            textAlign: TextAlign.center,
          ),
        ),
      ],
    ),
  );
}

class _StockRow extends StatelessWidget {
  const _StockRow({required this.level});
  final StockLevel level;

  @override
  Widget build(BuildContext context) {
    final product = level.product;
    final amount = Quantity.format(
      level.quantity,
      unit: product.unit,
      scale: product.quantityScale,
    );
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Design.gap),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () async {
            final type = await showModalBottomSheet<StockMovementType>(
              context: context,
              useSafeArea: true,
              isScrollControlled: true,
              builder: (sheet) => SafeArea(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(Design.inset),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SectionHeading(product.name),
                      const SizedBox(height: Design.gap),
                      Text('Mevcut stok · $amount ${product.unit.symbol}'),
                      const SizedBox(height: Design.inset),
                      _MovementAction(
                        incoming: true,
                        onPressed: () =>
                            Navigator.pop(sheet, StockMovementType.incoming),
                      ),
                      const SizedBox(height: Design.gap),
                      _MovementAction(
                        incoming: false,
                        onPressed: () =>
                            Navigator.pop(sheet, StockMovementType.outgoing),
                      ),
                    ],
                  ),
                ),
              ),
            );
            if (type != null && context.mounted)
              _openMovement(context, type, product.id);
          },
          child: Padding(
            padding: const EdgeInsets.all(Design.gap),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final digits = Text.rich(
                  TextSpan(
                    text: amount,
                    children: [
                      TextSpan(
                        text: ' ${product.unit.symbol}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                  style: Design.quantity(context),
                  textAlign: TextAlign.end,
                );
                final identity = Row(
                  children: [
                    const ItemIcon(Icons.inventory_2_outlined),
                    const SizedBox(width: Design.gap),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            product.name,
                            style: theme.textTheme.titleMedium,
                          ),
                          if (level.isLow)
                            StatusTag(
                              'Düşük stok',
                              color: warningAccent(context),
                            ),
                        ],
                      ),
                    ),
                  ],
                );
                final largeText =
                    MediaQuery.textScalerOf(context).scale(16) > 22;
                if (constraints.maxWidth < 250 || largeText) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [identity, digits],
                  );
                }
                return Row(
                  children: [
                    Expanded(flex: 6, child: identity),
                    const SizedBox(width: Design.gap),
                    Flexible(flex: 4, child: digits),
                    const Icon(Icons.chevron_right, size: 18),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

void _openMovement(
  BuildContext context,
  StockMovementType type, [
  int? productId,
]) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => MovementScreen(type: type, initialProductId: productId),
    ),
  );
}
