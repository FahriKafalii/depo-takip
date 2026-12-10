import 'package:material_ui/material_ui.dart';

import '../features/backup/backup_screen.dart';
import '../features/history/history_screen.dart';
import '../features/home/home_screen.dart';
import '../features/products/presentation/products_screen.dart';
import 'design.dart';

class NavigationShell extends StatefulWidget {
  const NavigationShell({super.key});

  @override
  State<NavigationShell> createState() => _NavigationShellState();
}

class _NavigationShellState extends State<NavigationShell> {
  int _destination = 0;
  final _opened = {0};
  bool _fileOperation = false;

  void _select(int index) {
    if (_fileOperation) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _destination = index;
      _opened.add(index);
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _destination == 0,
    onPopInvokedWithResult: (popped, _) {
      if (!popped && _destination != 0) _select(0);
    },
    child: Scaffold(
      body: IndexedStack(
        index: _destination,
        children: [
          for (final (index, page) in [
            HomeScreen(onProducts: () => _select(1)),
            if (_opened.contains(1))
              const ProductsScreen()
            else
              const SizedBox(),
            if (_opened.contains(2))
              const HistoryScreen()
            else
              const SizedBox(),
            if (_opened.contains(3))
              BackupScreen(
                onBusyChanged: (busy) => setState(() => _fileOperation = busy),
              )
            else
              const SizedBox(),
          ].indexed)
            TickerMode(enabled: index == _destination, child: page),
        ],
      ),
      bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                border: Border(
                  top: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
              ),
              child: SafeArea(
                top: false,
                child: NavigationBar(
                  selectedIndex: _destination,
                  onDestinationSelected: _fileOperation ? null : _select,
                  height: 68,
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  indicatorShape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(Design.gap),
                  ),
                  indicatorColor: Theme.of(context)
                      .colorScheme
                      .primaryContainer,
                  destinations: const [
                    NavigationDestination(
                      icon: Icon(Icons.space_dashboard_outlined),
                      selectedIcon: Icon(Icons.space_dashboard),
                      label: 'Ana Sayfa',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.inventory_2_outlined),
                      selectedIcon: Icon(Icons.inventory_2),
                      label: 'Ürünler',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.history),
                      label: 'Geçmiş',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.settings_outlined),
                      selectedIcon: Icon(Icons.settings),
                      label: 'Ayarlar',
                    ),
                  ],
                ),
              ),
            ),
    ),
  );
}
