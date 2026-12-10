import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/design.dart';
import '../../../app/status_colors.dart';
import '../../history/history_screen.dart' show historyProvider;
import '../../home/home_stock_provider.dart';
import '../application/inventory_service.dart';
import '../application/movement_submission.dart';
import '../domain/inventory_error.dart';
import '../domain/quantity.dart';
import '../domain/stock_level.dart';
import '../domain/stock_movement.dart';

class MovementScreen extends ConsumerStatefulWidget {
  const MovementScreen({super.key, required this.type, this.initialProductId});

  final StockMovementType type;
  final int? initialProductId;

  @override
  ConsumerState<MovementScreen> createState() => _MovementScreenState();
}

class _MovementScreenState extends ConsumerState<MovementScreen> {
  final _amount = TextEditingController();
  final _person = TextEditingController();
  final _note = TextEditingController();
  int? _productId;
  MovementSubmission? _last;
  bool _saving = false;
  String? _error;

  bool get _incoming => widget.type == StockMovementType.incoming;

  @override
  void initState() {
    super.initState();
    final pending = ref.read(movementAttemptsProvider).pending(widget.type);
    _productId = pending?.product.id ?? widget.initialProductId;
    if (pending != null) {
      _amount.text = Quantity.format(
        pending.quantity,
        unit: pending.product.unit,
        scale: pending.product.quantityScale,
      );
      _person.text = pending.person;
      _note.text = pending.note;
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _person.dispose();
    _note.dispose();
    super.dispose();
  }

  ({int? quantity, int? result, String? error}) _preview(StockLevel? stock) {
    if (stock == null || _amount.text.trim().isEmpty) {
      return (quantity: null, result: null, error: null);
    }
    final product = stock.product;
    try {
      final quantity = Quantity.parse(
        _amount.text,
        unit: product.unit,
        scale: product.quantityScale,
      );
      final result = InventoryService.projectedStock(
        stock.quantity,
        widget.type,
        quantity,
      );
      return (quantity: quantity, result: result, error: null);
    } on FormatException catch (error) {
      return (quantity: null, result: null, error: error.message);
    } on InventoryError catch (error) {
      return (quantity: null, result: null, error: error.message);
    }
  }

  Future<void> _save(StockLevel? stock, int? quantity) async {
    if (_saving) return;
    final attempts = ref.read(movementAttemptsProvider);
    var request = attempts.pending(widget.type);
    if (request == null) {
      if (stock == null || quantity == null) return;
      final person = _person.text.trim();
      final note = _note.text.trim();
      final current = _last;
      request =
          current != null &&
              current.product.id == stock.product.id &&
              current.quantity == quantity &&
              current.person == person &&
              current.note == note
          ? current
          : MovementSubmission(
              type: widget.type,
              product: stock.product,
              quantity: quantity,
              person: person,
              note: note,
            );
      _last = request;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final container = ProviderScope.containerOf(context, listen: false);
    try {
      final saved = await attempts.submit(
        request,
        ref.read(movementWriterProvider),
      );
      if (!saved) return;
      container.invalidate(activeStockProvider);
      container.invalidate(historyProvider);
      if (!mounted) return;
      FocusScope.of(context).unfocus();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _incoming ? 'Mal girişi kaydedildi.' : 'Mal çıkışı kaydedildi.',
          ),
        ),
      );
      Navigator.of(context).pop();
    } on InventoryError catch (error) {
      if (mounted) setState(() => _error = error.message);
      if (error is! PersistenceFailure)
        container.invalidate(activeStockProvider);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final stock = ref.watch(activeStockProvider);
    final levels = stock.value ?? const <StockLevel>[];
    final pending = ref.read(movementAttemptsProvider).pending(widget.type);
    final selected = levels
        .where((level) => level.product.id == _productId)
        .firstOrNull;
    final product = pending?.product ?? selected?.product;
    final locked = _saving || pending != null;
    final preview = _preview(selected);
    final theme = Theme.of(context);
    String formatted(int value) => product == null
        ? '—'
        : '${Quantity.format(value, unit: product.unit, scale: product.quantityScale)} ${product.unit.symbol}';

    final accent = movementAccent(context, incoming: _incoming);
    final directionIcon = _incoming ? Icons.call_received : Icons.call_made;
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(
          title: Row(
            children: [
              ItemIcon(directionIcon, color: accent),
              const SizedBox(width: Design.gap),
              Flexible(child: Text(_incoming ? 'Mal Girişi' : 'Mal Çıkışı')),
            ],
          ),
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: Design.pagePadding,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  children: [
                    if (stock.isLoading && product == null)
                      const LinearProgressIndicator(
                        semanticsLabel: 'Stok bilgisi yükleniyor',
                      ),
                    if (stock.hasError)
                      FeedbackPanel(
                        icon: Icons.error_outline,
                        title: 'Stok bilgisi yüklenemedi.',
                        actionLabel: 'Tekrar dene',
                        onAction: () => ref.invalidate(activeStockProvider),
                      ),
                    if (levels.isEmpty &&
                        !stock.isLoading &&
                        !stock.hasError &&
                        pending == null)
                      const FeedbackPanel(
                        icon: Icons.inventory_2_outlined,
                        title: 'Aktif ürün yok. Önce ürün ekleyin.',
                      ),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(Design.inset),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            DropdownButtonFormField<int>(
                              key: const ValueKey('movement-product'),
                              initialValue:
                                  selected?.product.id ?? pending?.product.id,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Ürün',
                                prefixIcon: Icon(Icons.inventory_2_outlined),
                              ),
                              items: [
                                for (final level in levels)
                                  DropdownMenuItem(
                                    value: level.product.id,
                                    child: Text(level.product.name),
                                  ),
                                if (pending != null && selected == null)
                                  DropdownMenuItem(
                                    value: pending.product.id,
                                    child: Text(pending.product.name),
                                  ),
                              ],
                              onChanged: locked || levels.isEmpty
                                  ? null
                                  : (id) => setState(() {
                                      _productId = id;
                                      _amount.clear();
                                      _error = null;
                                    }),
                            ),
                            const SizedBox(height: Design.inset),
                            Text(
                              'Mevcut Stok',
                              style: theme.textTheme.bodySmall,
                            ),
                            Text(
                              selected == null
                                  ? '—'
                                  : formatted(selected.quantity),
                              style: Design.quantity(context),
                            ),
                            const SizedBox(height: Design.inset),
                            TextField(
                              key: const ValueKey('movement-quantity'),
                              controller: _amount,
                              enabled: !locked && product != null,
                              keyboardType: TextInputType.numberWithOptions(
                                decimal: (product?.quantityScale ?? 1) > 1,
                              ),
                              style: Design.quantity(context),
                              decoration: InputDecoration(
                                labelText: 'Miktar',
                                suffixText: product?.unit.symbol,
                                errorText: pending == null
                                    ? preview.error
                                    : null,
                              ),
                              onChanged: (_) => setState(() => _error = null),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: Design.inset),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(Design.inset),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'İşlem Sonrası Stok',
                              style: theme.textTheme.bodySmall,
                            ),
                            Text(
                              preview.result == null || pending != null
                                  ? '—'
                                  : formatted(preview.result!),
                              style: Design.quantity(context, color: accent),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: Design.inset),
                    TextField(
                      key: const ValueKey('movement-person'),
                      controller: _person,
                      enabled: !locked,
                      decoration: InputDecoration(
                        labelText: _incoming
                            ? 'Kimden Alındı?'
                            : 'Kime Verildi?',
                        prefixIcon: const Icon(Icons.person_outline),
                      ),
                      textInputAction: TextInputAction.next,
                    ),
                    const SizedBox(height: Design.gap),
                    TextField(
                      key: const ValueKey('movement-note'),
                      controller: _note,
                      enabled: !locked,
                      decoration: const InputDecoration(
                        labelText: 'Açıklama',
                        prefixIcon: Icon(Icons.notes_outlined),
                      ),
                      minLines: 1,
                      maxLines: 3,
                    ),
                    if (pending != null && !_saving)
                      Padding(
                        padding: const EdgeInsets.only(top: Design.gap),
                        child: Text(
                          'Kaydın sonucu doğrulanamadı. Aynı işlemi tekrar deneyebilirsiniz.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: warningAccent(context),
                          ),
                        ),
                      ),
                    if (_error case final message?)
                      Padding(
                        padding: const EdgeInsets.only(top: Design.gap),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            message,
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Design.inset,
                  Design.gap,
                  Design.inset,
                  Design.gap,
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    key: const ValueKey('movement-save'),
                    style: FilledButton.styleFrom(
                      backgroundColor: _incoming
                          ? Design.entryFill
                          : Design.exitFill,
                      foregroundColor: Colors.white,
                    ),
                    onPressed:
                        _saving ||
                            (pending == null &&
                                (preview.quantity == null || stock.isLoading))
                        ? null
                        : () => _save(selected, preview.quantity),
                    icon: Icon(directionIcon),
                    label: Text(
                      _saving
                          ? 'Kaydediliyor…'
                          : _incoming
                          ? 'Girişi Kaydet'
                          : 'Çıkışı Kaydet',
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
