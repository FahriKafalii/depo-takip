import 'package:depo_takip/app/depo_takip_app.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Uygulama Türkçe ana ekranı açar', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: DepoTakipApp()));
    await tester.pumpAndSettle();

    expect(find.text('Depo Takip'), findsOneWidget);
    final subtitle = find.text('Depo ve Stok Yönetimi');
    expect(subtitle, findsOneWidget);
    expect(
      Localizations.localeOf(tester.element(subtitle)),
      const Locale('tr'),
    );
  });
}
