// ignore_for_file: type=lint
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../features/alerts/presentation/alerts_screen.dart';
import '../features/catalog/presentation/categories_list_screen.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/more/presentation/more_screen.dart';
import '../features/sales/presentation/sales_screen.dart';
import 'prototype_widgets.dart';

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

  @override
  Widget build(BuildContext context) {
    final shell = widget.navigationShell;
    final idx = shell?.currentIndex ?? index;
    void onTap(int i) {
      if (shell != null) shell.goBranch(i);
      else setState(() => index = i);
    }
    final body = shell ?? IndexedStack(index: index, children: _pages);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -0.8),
            radius: 1.2,
            colors: isLight
                ? const [Color(0xFFEAF7EF), Color(0xFFFCFCF9)]
                : [scheme.primary.withValues(alpha: 0.08), scheme.surface],
            stops: const [0.0, 0.6],
          ),
        ),
        child: SafeArea(
          child: Column(children: [
            Expanded(child: body),
            ProtoBottomNav(currentIndex: idx, onTap: onTap),
          ]),
        ),
      ),
    );
  }
}
