import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../app/status_colors.dart';
import '../home/home_stock_provider.dart';
import '../inventory/application/inventory_service.dart';
import '../inventory/application/movement_submission.dart';
import '../inventory/domain/history_entry.dart';
import '../inventory/domain/inventory_error.dart';
import '../inventory/domain/quantity.dart';
import '../inventory/domain/stock_movement.dart';
import '../products/application/product_providers.dart';

final historyProvider = FutureProvider<List<HistoryEntry>>((ref) async {
  final service = ref.watch(inventoryServiceProvider);
  await ref.watch(productsProvider.future);
  return service.history();
});

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  final _search = TextEditingController();
  int? _product;
  StockMovementType? _type;
  DateTimeRange? _range;
  bool _showFilters = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _pickDates() async {
    final today = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1970),
      lastDate: DateTime(today.year + 1),
      initialDateRange: _range,
    );
    if (mounted && range != null) setState(() => _range = range);
  }

  @override
  Widget build(BuildContext context) {
    final records = ref.watch(historyProvider);
    final products = ref.watch(productsProvider).value ?? [];
    final locale = MaterialLocalizations.of(context);
    final end = _range?.end;
    return Scaffold(
      appBar: AppBar(title: const Text('İşlem Geçmişi')),
      body: SafeArea(
        bottom: false,
        child: records.when(
          loading: () => const Center(
            child: CircularProgressIndicator(
              semanticsLabel: 'Geçmiş yükleniyor',
            ),
          ),
          error: (error, _) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('İşlem geçmişi yüklenemedi.'),
                TextButton(
                  onPressed: () {
                    ref.invalidate(productsProvider);
                    ref.invalidate(historyProvider);
                  },
                  child: const Text('Tekrar dene'),
                ),
              ],
            ),
          ),
          data: (items) {
            final filtered = items
                .where(
                  (entry) => entry.matches(
                    search: _search.text,
                    productId: _product,
                    type: _type,
                    from: _range?.start,
                    before: end == null
                        ? null
                        : DateTime(end.year, end.month, end.day + 1),
                  ),
                )
                .toList(growable: false);
            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: Design.pagePadding,
                    child: Column(
                      children: [
                        TextField(
                          controller: _search,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Ürün, kişi veya açıklama ara',
                            prefixIcon: Icon(Icons.search),
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () =>
                                setState(() => _showFilters = !_showFilters),
                            icon: const Icon(Icons.tune),
                            label: Text(
                              _showFilters ? 'Filtreleri gizle' : 'Filtreler',
                            ),
                          ),
                        ),
                        if (_showFilters) ...[
                          DropdownButtonFormField<int>(
                            key: ValueKey(('product', _product)),
                            initialValue:
                                products.any(
                                  (product) => product.id == _product,
                                )
                                ? _product
                                : null,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Ürün',
                            ),
                            items: [
                              const DropdownMenuItem<int>(
                                value: null,
                                child: Text('Tüm ürünler'),
                              ),
                              for (final product in products)
                                DropdownMenuItem(
                                  value: product.id,
                                  child: Text(product.name),
                                ),
                            ],
                            onChanged: (value) =>
                                setState(() => _product = value),
                          ),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<StockMovementType>(
                            key: ValueKey(('type', _type)),
                            initialValue: _type,
                            decoration: const InputDecoration(
                              labelText: 'Hareket yönü',
                            ),
                            items: const [
                              DropdownMenuItem<StockMovementType>(
                                value: null,
                                child: Text('Tüm hareketler'),
                              ),
                              DropdownMenuItem(
                                value: StockMovementType.incoming,
                                child: Text('Mal girişi'),
                              ),
                              DropdownMenuItem(
                                value: StockMovementType.outgoing,
                                child: Text('Mal çıkışı'),
                              ),
                            ],
                            onChanged: (value) => setState(() => _type = value),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: _pickDates,
                                icon: const Icon(Icons.date_range),
                                label: Text(
                                  _range == null
                                      ? 'Tarih aralığı'
                                      : '${locale.formatCompactDate(_range!.start)} – ${locale.formatCompactDate(_range!.end)}',
                                ),
                              ),
                              TextButton(
                                onPressed: () => setState(() {
                                  _search.clear();
                                  _product = null;
                                  _type = null;
                                  _range = null;
                                }),
                                child: const Text('Filtreleri temizle'),
                              ),
                            ],
                          ),
                        ] else if (_range != null ||
                            _product != null ||
                            _type != null)
                          const Align(
                            alignment: Alignment.centerLeft,
                            child: Text('Filtreler uygulanıyor'),
                          ),
                      ],
                    ),
                  ),
                ),
                if (filtered.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: FeedbackPanel(
                        icon: Icons.history,
                        title: items.isEmpty
                            ? 'Henüz stok hareketi yok.'
                            : 'Filtrelere uyan hareket yok.',
                      ),
                    ),
                  ),
                SliverList.builder(
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final entry = filtered[index];
                    return _HistoryTile(entry: entry);
                  },
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

String _amount(HistoryEntry entry, int value) =>
    '${Quantity.format(value, unit: entry.unit, scale: entry.scale)} ${entry.unit.symbol}';

String _date(BuildContext context, DateTime value) {
  final local = value.toLocal();
  final locale = MaterialLocalizations.of(context);
  return '${locale.formatCompactDate(local)} ${locale.formatTimeOfDay(TimeOfDay.fromDateTime(local), alwaysUse24HourFormat: true)}';
}

String _signedAmount(HistoryEntry entry) =>
    '${entry.incoming ? '+' : '−'}${_amount(entry, entry.movement.quantity)}';

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.entry});
  final HistoryEntry entry;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = movementAccent(context, incoming: entry.incoming);
    final quantity = Text(
      _signedAmount(entry),
      style: theme.textTheme.titleMedium?.copyWith(color: accent),
    );
    final inline =
        MediaQuery.sizeOf(context).width >= 350 &&
        MediaQuery.textScalerOf(context).scale(16) < 20;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Design.inset,
        0,
        Design.inset,
        Design.gap,
      ),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: ItemIcon(
            entry.incoming ? Icons.call_received : Icons.call_made,
            color: accent,
          ),
          title: Text(entry.productName, style: theme.textTheme.titleMedium),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!inline) quantity,
              Text(
                _date(context, entry.movement.createdAt),
                style: theme.textTheme.bodySmall,
              ),
              if (entry.movement.person case final person?)
                Text(
                  person,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              if (entry.reversed || entry.isCorrection)
                StatusTag(
                  entry.reversed ? 'Ters kayıt oluşturuldu' : 'Düzeltme kaydı',
                  color: warningAccent(context),
                ),
            ],
          ),
          trailing: inline
              ? ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 136),
                  child: quantity,
                )
              : null,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => _HistoryDetail(original: entry),
            ),
          ),
        ),
      ),
    );
  }
}

class _HistoryDetail extends ConsumerStatefulWidget {
  const _HistoryDetail({required this.original});
  final HistoryEntry original;

  @override
  ConsumerState<_HistoryDetail> createState() => _HistoryDetailState();
}

class _HistoryDetailState extends ConsumerState<_HistoryDetail> {
  bool _busy = false;
  bool _corrected = false;
  String? _operationId;
  String? _error;

  Future<void> _correct(HistoryEntry entry) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final service = ref.read(inventoryServiceProvider);
    final container = ProviderScope.containerOf(context, listen: false);
    try {
      var explanation =
          'Sonucu doğrulanamayan düzeltme aynı kimlikle yeniden denenecek.';
      if (_operationId == null) {
        final current = await service.stockFor(entry.movement.productId);
        final opposite = entry.incoming
            ? StockMovementType.outgoing
            : StockMovementType.incoming;
        final projected = InventoryService.projectedStock(
          current.quantity,
          opposite,
          entry.movement.quantity,
          isReversal: true,
        );
        explanation =
            'Mevcut stok ${_amount(entry, current.quantity)}, düzeltme sonrası stok ${_amount(entry, projected)} olacak. Özgün hareket geçmişte kalacak.';
      }
      if (!mounted) return;
      final confirmed = await confirmAction(
        context,
        title: 'Düzeltmeyi onayla',
        message: explanation,
        action: 'Ters kayıt oluştur',
      );
      if (!confirmed) return;
      await service.reverse(
        movementId: entry.movement.id,
        operationId: _operationId ??=
            MovementSubmission.newMovementOperationId(),
      );
      container.invalidate(activeStockProvider);
      container.invalidate(historyProvider);
      if (mounted) setState(() => _corrected = true);
    } on InventoryError catch (error) {
      if (error is! PersistenceFailure) _operationId = null;
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final entries = ref.watch(historyProvider).value;
    final entry =
        entries
            ?.where((item) => item.movement.id == widget.original.movement.id)
            .firstOrNull ??
        widget.original;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Hareket Ayrıntısı')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                entry.productName,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: Design.inset),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(Design.inset),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.direction,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      Text(
                        _signedAmount(entry),
                        style: Design.quantity(
                          context,
                          color: movementAccent(
                            context,
                            incoming: entry.incoming,
                          ),
                        ),
                      ),
                      const SizedBox(height: Design.gap),
                      Text(_date(context, entry.movement.createdAt)),
                      if (entry.reversed || entry.isCorrection)
                        StatusTag(
                          entry.reversed
                              ? 'Ters kayıt oluşturuldu'
                              : 'Düzeltme kaydı',
                          color: warningAccent(context),
                        ),
                      if (entry.movement.reversalOf case final id?)
                        Text('Özgün hareket: #$id'),
                    ],
                  ),
                ),
              ),
              if (entry.movement.person case final person?) ...[
                const SizedBox(height: Design.inset),
                Text(
                  entry.incoming ? 'Kimden alındı?' : 'Kime verildi?',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                Text(person),
              ],
              if (entry.movement.note case final note?) ...[
                const SizedBox(height: Design.inset),
                Text('Açıklama', style: Theme.of(context).textTheme.titleSmall),
                Text(note),
              ],
              if (_error case final error?)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Semantics(liveRegion: true, child: Text(error)),
                ),
              const SizedBox(height: 16),
              if (_corrected) const Text('Ters kayıt oluşturuldu.'),
              if (!entry.isCorrection && !entry.reversed && !_corrected)
                FilledButton(
                  onPressed: _busy ? null : () => _correct(entry),
                  child: Text(_busy ? 'İşleniyor…' : 'Hareketi düzelt'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
