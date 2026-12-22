import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../features/alerts/presentation/alerts_screen.dart';
import '../features/backup/presentation/backup_screen.dart';
import '../features/accounting/presentation/accounting_screen.dart';
import '../features/cash/presentation/cash_journal_screen.dart';
import '../features/cash/presentation/cash_session_screen.dart';
import '../features/catalog/presentation/categories_list_screen.dart';
import '../features/inventory/presentation/inventory_screen.dart';
import '../features/import/presentation/import_preview_screen.dart';
import '../features/guide/presentation/guide_screen.dart';
import '../features/receiving/presentation/receiving_screen.dart';
import '../features/reports/presentation/profit_report_screen.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/more/presentation/more_screen.dart';
import '../features/sales/presentation/sales_screen.dart';
import '../features/sync/presentation/register_enrollment_screen.dart';
import 'app_shell.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();
final _shellNavigatorKey = GlobalKey<NavigatorState>();

GoRouter buildRouter() {
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) => AppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            navigatorKey: _shellNavigatorKey,
            routes: [GoRoute(path: '/', builder: (context, state) => const HomeScreen())],
          ),
          StatefulShellBranch(routes: [GoRoute(path: '/sell', builder: (context, state) => const SalesScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/stock', builder: (context, state) => const CategoriesListScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/alerts', builder: (context, state) => const AlertsScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/more', builder: (context, state) => const MoreScreen())]),
        ],
      ),
      GoRoute(path: '/receiving', builder: (context, state) => const ReceivingScreen(), parentNavigatorKey: _rootNavigatorKey),
      GoRoute(path: '/inventory', builder: (context, state) => const InventoryScreen(), parentNavigatorKey: _rootNavigatorKey),
      GoRoute(path: '/import-inventory', builder: (context, state) => const ImportInventoryScreen(), parentNavigatorKey: _rootNavigatorKey),
      GoRoute(path: '/guide', builder: (context, state) => const GuideScreen(), parentNavigatorKey: _rootNavigatorKey),
      GoRoute(path: '/report', builder: (context, state) => const ProfitReportScreen(), parentNavigatorKey: _rootNavigatorKey),
      GoRoute(path: '/backup', builder: (context, state) => const BackupScreen(), parentNavigatorKey: _rootNavigatorKey),
      GoRoute(path: '/cash/journal', builder: (context, state) => const CashJournalScreen(), parentNavigatorKey: _rootNavigatorKey),
      GoRoute(path: '/cash/sessions', builder: (context, state) => const CashSessionScreen(), parentNavigatorKey: _rootNavigatorKey),
      GoRoute(path: '/accounting', builder: (context, state) => const AccountingScreen(), parentNavigatorKey: _rootNavigatorKey),
      GoRoute(path: '/register-sync', builder: (context, state) => const RegisterEnrollmentScreen(), parentNavigatorKey: _rootNavigatorKey),
    ],
  );
}
