import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/appearance.dart';
import '../../app/design.dart';
import '../../app/status_colors.dart';
import '../../core/database/database_provider.dart';
import '../history/history_screen.dart';
import '../home/home_stock_provider.dart';
import '../inventory/application/movement_submission.dart';
import '../products/application/product_providers.dart';
import 'backup_service.dart';
import 'csv_export.dart';

final backupServiceProvider = Provider<BackupService>(
  (ref) => BackupService(ref.watch(inventoryDatabaseProvider)),
);

final lastBackupProvider = FutureProvider<DateTime?>(
  (ref) => ref.watch(backupServiceProvider).lastExport(),
);

class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key, this.onBusyChanged});
  final ValueChanged<bool>? onBusyChanged;
  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  static const _files = MethodChannel('com.depotakip.app/documents');
  bool _busy = false;
  String? _status;

  Future<void> _run(Future<void> Function() task) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _status = null;
    });
    widget.onBusyChanged?.call(true);
    try {
      await task();
    } on InvalidBackup catch (error) {
      if (mounted) setState(() => _status = error.message);
    } on Exception {
      if (mounted)
        setState(
          () => _status = 'İşlem tamamlanamadı. Dosyayı ve kullanılabilir depolama alanını kontrol edin.',
        );
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        widget.onBusyChanged?.call(false);
      }
    }
  }

  Future<bool> _export(Uint8List bytes, String name, String mime) async {
    return await _files.invokeMethod<bool>('save', {
          'bytes': bytes,
          'name': name,
          'mime': mime,
        }) ??
        false;
  }

  Future<void> _backup() => _run(() async {
    final service = ref.read(backupServiceProvider);
    final bytes = await service.capture();
    await service.verify(bytes);
    if (!await _export(
      bytes,
      'depo-takip-yedek.depotakip',
      'application/octet-stream',
    ))
      return;
    await service.markExported();
    if (!mounted) return;
    ref.invalidate(lastBackupProvider);
    setState(() => _status = 'Yedek kaydedildi.');
  });

  Future<void> _restore() => _run(() async {
    if (ref.read(movementAttemptsProvider).hasPending) {
      setState(
        () => _status = 'Önce sonucu belirsiz stok işlemini tamamlayın.',
      );
      return;
    }
    final service = ref.read(backupServiceProvider);
    final bytes = await _files.invokeMethod<Uint8List>('open');
    if (bytes == null) return;
    final backup = await service.verify(bytes);
    if (!mounted) return;
    final date = MaterialLocalizations.of(context)
        .formatCompactDate(backup.createdAt.toLocal());
    final accepted = await confirmAction(
      context,
      title: 'Geri yüklemeyi onayla',
      message:
          '$date tarihli yedek ${backup.productCount} ürün ve ${backup.movementCount} hareket içeriyor. Mevcut veriler bu yedekle değiştirilecek. Önce cihazda bir güvenlik kopyası alınacak.',
      action: 'Geri yükle',
      destructive: true,
    );
    if (!accepted) return;
    await service.restore(backup);
    if (!mounted) return;
    ref.invalidate(productsProvider);
    ref.invalidate(activeStockProvider);
    ref.invalidate(historyProvider);
    setState(() => _status = 'Yedek geri yüklendi.');
  });

  Future<void> _csv(bool history) => _run(() async {
    final service = ref.read(inventoryServiceProvider);
    final bytes = history
        ? CsvExport.history(await service.history())
        : CsvExport.stock(await service.activeStock());
    if (await _export(
          bytes,
          history ? 'depo-takip-gecmis.csv' : 'depo-takip-stok.csv',
          'text/csv',
        ) &&
        mounted) {
      setState(() => _status = 'CSV kaydedildi.');
    }
  });

  Future<void> _safety() => _run(() async {
    final service = ref.read(backupServiceProvider);
    final bytes = await service.safetyCopy();
    if (bytes == null) {
      if (mounted)
        setState(
          () => _status = 'Önceki bir geri yükleme güvenlik kopyası yok.',
        );
      return;
    }
    await service.verify(bytes);
    if (await _export(
          bytes,
          'depo-takip-guvenlik.depotakip',
          'application/octet-stream',
        ) &&
        mounted) {
      setState(() => _status = 'Güvenlik kopyası kaydedildi.');
    }
  });

  @override
  Widget build(BuildContext context) {
    final last = ref.watch(lastBackupProvider);
    final lastDate = last.value;
    final needsRenewal =
        !last.hasError &&
        lastDate != null &&
        DateTime.now().difference(lastDate) >= const Duration(days: 7);
    final locale = MaterialLocalizations.of(context);
    final light = ref.watch(appearanceProvider) == ThemeMode.light;
    final theme = Theme.of(context);
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Ayarlar')),
        body: SafeArea(
          bottom: false,
          child: ListView(
            key: const PageStorageKey('settings'),
            padding: Design.pagePadding,
            children: [
              if (_busy)
                const LinearProgressIndicator(
                  semanticsLabel: 'Dosya işlemi sürüyor',
                ),
              if (_status case final status?)
                Padding(
                  padding: const EdgeInsets.only(bottom: Design.inset),
                  child: Semantics(liveRegion: true, child: Text(status)),
                ),
              _SettingsGroup(
                title: 'Veri Yönetimi',
                children: [
                  _SettingTile(
                    icon: Icons.restore,
                    color: theme.colorScheme.error,
                    title: 'Yedekten geri yükle',
                    description:
                        'Doğrulanmış dosyayla mevcut veriyi değiştirir.',
                    onTap: _busy ? null : _restore,
                  ),
                  _SettingTile(
                    icon: Icons.health_and_safety_outlined,
                    title: 'Güvenlik kopyasını dışa aktar',
                    description: 'Son geri yüklemeden önce alınan kopya.',
                    onTap: _busy ? null : _safety,
                  ),
                ],
              ),
              _SettingsGroup(
                title: 'Yedekleme',
                children: [
                  _SettingTile(
                    icon: needsRenewal
                        ? Icons.sd_storage_outlined
                        : Icons.save_alt,
                    color: needsRenewal ? warningAccent(context) : null,
                    title: needsRenewal
                        ? 'Yedeğinizi yenileyin'
                        : 'Yedek kaydet',
                    description: last.when(
                      data: (date) => date == null
                          ? 'Henüz dışarı yedek alınmadı.'
                          : 'Son yedek · ${locale.formatCompactDate(date.toLocal())} ${locale.formatTimeOfDay(TimeOfDay.fromDateTime(date.toLocal()), alwaysUse24HourFormat: true)}',
                      loading: () => 'Yedek bilgisi yükleniyor…',
                      error: (_, _) => 'Son yedek bilgisi okunamadı.',
                    ),
                    onTap: _busy ? null : _backup,
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      Design.inset,
                      0,
                      Design.inset,
                      Design.inset,
                    ),
                    child: Text(
                      'Yedek ve CSV dosyaları şifrelenmez. Cihaz kaybına karşı yedeği telefon dışında güvenli bir konuma kaydedin.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: warningAccent(context),
                      ),
                    ),
                  ),
                ],
              ),
              _SettingsGroup(
                title: 'Dışa Aktarma',
                children: [
                  _SettingTile(
                    icon: Icons.table_chart_outlined,
                    title: 'Güncel stok CSV',
                    description: 'Aktif ürünler ve stokları.',
                    onTap: _busy ? null : () => _csv(false),
                  ),
                  _SettingTile(
                    icon: Icons.receipt_long_outlined,
                    title: 'Hareket geçmişi CSV',
                    description: 'Giriş, çıkış ve düzeltme kayıtları.',
                    onTap: _busy ? null : () => _csv(true),
                  ),
                ],
              ),
              _SettingsGroup(
                title: 'Görünüm',
                children: [
                  SwitchListTile(
                    secondary: const ItemIcon(Icons.light_mode_outlined),
                    title: const Text('Açık tema'),
                    value: light,
                    onChanged: _busy
                        ? null
                        : (selected) async {
                            try {
                              await ref
                                  .read(appearanceProvider.notifier)
                                  .setLight(selected);
                            } on PlatformException {
                              if (mounted)
                                setState(
                                  () => _status =
                                      'Görünüm tercihi kaydedilemedi.',
                                );
                            }
                          },
                  ),
                ],
              ),
              _SettingsGroup(
                title: 'Uygulama Hakkında',
                children: [
                  const _SettingTile(
                    icon: Icons.info_outline,
                    title: 'Depo Takip',
                    description: 'Sürüm 1.0.1 · Çevrimdışı stok yönetimi',
                  ),
                  _SettingTile(
                    icon: Icons.description_outlined,
                    title: 'Açık kaynak lisansları',
                    description: 'Uygulama ve yazı tipi lisansları.',
                    onTap: () => showLicensePage(
                      context: context,
                      applicationName: 'Depo Takip',
                      applicationVersion: '1.0.1',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Design.section),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeading(title),
        const SizedBox(height: Design.gap),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i != 0) const Divider(),
                children[i],
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

class _SettingTile extends StatelessWidget {
  const _SettingTile({
    required this.icon,
    required this.title,
    required this.description,
    this.color,
    this.onTap,
  });
  final IconData icon;
  final String title;
  final String description;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    minTileHeight: Design.touch,
    leading: ItemIcon(icon, color: color),
    title: Text(
      title,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(color: color),
    ),
    subtitle: Text(description, style: Theme.of(context).textTheme.bodySmall),
    trailing: onTap == null ? null : const Icon(Icons.chevron_right),
    onTap: onTap,
  );
}
