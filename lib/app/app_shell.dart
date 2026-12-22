import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/alerts/presentation/alerts_screen.dart';
import '../features/catalog/presentation/categories_list_screen.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/more/presentation/more_screen.dart';
import '../features/sales/presentation/sales_screen.dart';
import 'providers.dart';
import 'theme/tokens.dart';

/// Shell racine de l'application avec navigation basse Material 3 (5 onglets).
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, this.navigationShell});

  final StatefulNavigationShell? navigationShell;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  int _index = 0;

  static const _pages = <Widget>[
    HomeScreen(),
    SalesScreen(),
    CategoriesListScreen(),
    AlertsScreen(),
    MoreScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final shell = widget.navigationShell;
    final currentIndex = shell?.currentIndex ?? _index;
    final alertsCount = ref.watch(homeControllerProvider).summary?.activeAlertsCount ?? 0;

    void onTap(int i) {
      if (shell != null) {
        shell.goBranch(i);
      } else {
        setState(() => _index = i);
      }
    }

    final body = shell ?? IndexedStack(index: _index, children: _pages);
    final disableAnim = MediaQuery.maybeOf(context)?.disableAnimations ?? false;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: AnimatedSwitcher(
          duration: Duration(milliseconds: disableAnim ? 0 : 180),
          switchInCurve: Curves.easeOutCubic,
          child: body,
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: currentIndex,
        onDestinationSelected: onTap,
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.home_rounded),
            label: 'Accueil',
          ),
          const NavigationDestination(
            icon: Icon(Icons.point_of_sale_rounded),
            label: 'Vendre',
          ),
          const NavigationDestination(
            icon: Icon(Icons.inventory_2_rounded),
            label: 'Stock',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: alertsCount > 0,
              backgroundColor: TColors.mango,
              textColor: Colors.white,
              label: Text(
                alertsCount > 99 ? '99+' : '$alertsCount',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
              child: const Icon(Icons.notifications_rounded),
            ),
            label: 'Alertes',
          ),
          const NavigationDestination(
            icon: Icon(Icons.grid_view_rounded),
            label: 'Plus',
          ),
        ],
      ),
    );
  }
}
