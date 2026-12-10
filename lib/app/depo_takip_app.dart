import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'appearance.dart';
import 'design.dart';
import 'navigation_shell.dart';

class DepoTakipApp extends ConsumerWidget {
  const DepoTakipApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: 'Depo Takip',
      debugShowCheckedModeBanner: false,
      theme: Design.theme(Brightness.light),
      darkTheme: Design.theme(Brightness.dark),
      themeMode: ref.watch(appearanceProvider),
      locale: const Locale('tr'),
      supportedLocales: const [Locale('tr')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: const NavigationShell(),
    );
  }
}
