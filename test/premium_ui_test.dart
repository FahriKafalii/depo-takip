import 'package:depo_takip/app/depo_takip_app.dart';
import 'package:depo_takip/app/design.dart';
import 'package:depo_takip/features/backup/backup_screen.dart';
import 'package:depo_takip/features/history/history_screen.dart';
import 'package:depo_takip/features/home/home_stock_provider.dart';
import 'package:depo_takip/features/inventory/domain/stock_level.dart';
import 'package:depo_takip/features/inventory/domain/stock_movement.dart';
import 'package:depo_takip/features/inventory/presentation/movement_screen.dart';
import 'package:depo_takip/features/products/application/product_providers.dart';
import 'package:depo_takip/features/products/domain/measurement_unit.dart';
import 'package:depo_takip/features/products/domain/product.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Yedek yenileme yalnızca Ayarlar ekranında görünür', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        levels: [_level(1, 'Sentetik depo ürünü', 1250)],
        lastBackup: DateTime.now().subtract(const Duration(days: 8)),
      ),
    );
    await tester.pumpAndSettle();
    final reminder = find.text('Yedeğinizi yenileyin');
    expect(reminder, findsNothing);
    await _select(tester, 'Ürünler');
    expect(reminder, findsNothing);
    await _select(tester, 'Ayarlar');
    expect(reminder, findsOneWidget);
    expect(
      find.widgetWithText(ListTile, 'Yedeğinizi yenileyin'),
      findsOneWidget,
    );
  });

  testWidgets(
    'Alt gezinme sekme durumunu korur ve görünüm koyudan açığa geçer',
    (tester) async {
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      final nav = find.byType(NavigationBar);
      expect(tester.widget<NavigationBar>(nav).selectedIndex, 0);
      expect(
        Theme.of(tester.element(nav)).colorScheme.surface,
        const Color(0xFF09090B),
      );
      expect(
        Theme.of(tester.element(nav)).textTheme.titleLarge!.fontFamily,
        'Inter',
      );

      await _select(tester, 'Geçmiş');
      expect(tester.widget<NavigationBar>(nav).selectedIndex, 2);
      await tester.enterText(find.byType(TextField), 'Sentetik arama');
      await _select(tester, 'Ürünler');
      expect(find.text('Aktif ürün yok.'), findsOneWidget);
      await _select(tester, 'Geçmiş');
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Sentetik arama',
      );

      await _select(tester, 'Ayarlar');
      final appearance = find.widgetWithText(SwitchListTile, 'Açık tema');
      await tester.scrollUntilVisible(appearance, 260);
      await tester.tap(appearance);
      await tester.pumpAndSettle();
      expect(Theme.of(tester.element(nav)).brightness, Brightness.light);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.widget<NavigationBar>(nav).selectedIndex, 0);
      expect(Theme.of(tester.element(nav)).brightness, Brightness.light);
    },
  );

  testWidgets('Dar ekranda büyük metin ve gerçek özet sayılarına ayrılan yer', (
    tester,
  ) async {
    _smallScreen(tester, width: 320, height: 660);
    tester.platformDispatcher.textScaleFactorTestValue = 1.7;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      _app(
        levels: [
          _level(1, 'Uzun isimli sentetik depo ürünü', 1250),
          _level(2, 'Sentetik ürün ikincisi', 8500),
          _level(3, 'Sentetik sıvı ürün üçüncüsü', 2500),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.widgetWithText(Card, 'Aktif Ürünler'), findsOneWidget);
    expect(
      find.descendant(
        of: find.widgetWithText(Card, 'Aktif Ürünler'),
        matching: find.text('3'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.widgetWithText(Card, 'Düşük Stok'),
        matching: find.text('1'),
      ),
      findsOneWidget,
    );
    final last = find.text('Sentetik sıvı ürün üçüncüsü');
    await tester.scrollUntilVisible(last, 210);
    expect(last, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Mal çıkışı kaydetme alanı klavye üstünde ve erişilebilir kalır',
    (tester) async {
      _smallScreen(tester, width: 320, height: 600);
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      addTearDown(tester.view.resetViewInsets);
      final storageData = [_level(1, 'Sentetik litre', 3000)];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [activeStockProvider.overrideWith((ref) => storageData)],
          child: MaterialApp(
            theme: Design.theme(Brightness.dark),
            home: const MovementScreen(
              type: StockMovementType.outgoing,
              initialProductId: 1,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final quantity = find.byKey(const ValueKey('movement-quantity'));
      await tester.scrollUntilVisible(
        quantity,
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(quantity, '1,25');
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(quantity).keyboardType.decimal, isTrue);
      final save = find.byKey(const ValueKey('movement-save'));
      expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
      final rect = tester.getRect(save);
      expect(rect.height, greaterThanOrEqualTo(48));
      expect(rect.bottom, lessThanOrEqualTo(340));
      expect(tester.takeException(), isNull);
    },
  );
}

Widget _app({List<StockLevel> levels = const [], DateTime? lastBackup}) =>
    ProviderScope(
      overrides: [
        activeStockProvider.overrideWith((ref) => levels),
        productsProvider.overrideWith((ref) => const []),
        historyProvider.overrideWith((ref) => const []),
        lastBackupProvider.overrideWith((ref) => lastBackup),
      ],
      child: const DepoTakipApp(),
    );

Future<void> _select(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label)),
  );
  await tester.pumpAndSettle();
}

void _smallScreen(
  WidgetTester tester, {
  required double width,
  required double height,
}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, height);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

StockLevel _level(int id, String name, int quantity) => StockLevel(
  product: Product(
    id: id,
    name: name,
    unit: MeasurementUnit.litre,
    quantityScale: 1000,
    minStock: 1500,
    isActive: true,
    createdAt: DateTime.utc(2026, 1, 1),
    updatedAt: DateTime.utc(2026, 1, 1),
  ),
  quantity: quantity,
);
