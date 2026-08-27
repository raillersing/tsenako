import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/app_strings.dart';
import '../features/alerts/presentation/alerts_screen.dart';
import '../features/catalog/presentation/categories_list_screen.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/more/presentation/more_screen.dart';
import '../features/sales/presentation/sales_screen.dart';

/// Shell racine de l'application avec navigation basse à 5 destinations.
class AppShell extends StatefulWidget {
  const AppShell({super.key, this.navigationShell});

  final StatefulNavigationShell? navigationShell;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int index = 0;
  static final _pages = <Widget>[
    const HomeScreen(),
    const SalesScreen(),
    const CategoriesListScreen(),
    const AlertsScreen(),
    const MoreScreen(),
  ];

  static const _destinations = [
    NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: AppStrings.homeLabel),
    NavigationDestination(icon: Icon(Icons.point_of_sale_outlined), selectedIcon: Icon(Icons.point_of_sale), label: AppStrings.sellLabel),
    NavigationDestination(icon: Icon(Icons.inventory_2_outlined), selectedIcon: Icon(Icons.inventory_2), label: AppStrings.stockLabel),
    NavigationDestination(icon: Icon(Icons.notifications_none), selectedIcon: Icon(Icons.notifications), label: AppStrings.alertsLabel),
    NavigationDestination(icon: Icon(Icons.more_horiz), selectedIcon: Icon(Icons.more_horiz), label: AppStrings.moreLabel),
  ];

  @override
  Widget build(BuildContext context) {
    final shell = widget.navigationShell;
    if (shell != null) {
      return Scaffold(
        appBar: AppBar(title: const Text(AppStrings.appName)),
        body: shell,
        bottomNavigationBar: NavigationBar(
          selectedIndex: shell.currentIndex,
          onDestinationSelected: shell.goBranch,
          destinations: _destinations,
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.appName)),
      body: IndexedStack(index: index, children: _pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (value) => setState(() => index = value),
        destinations: _destinations,
      ),
    );
  }
}
