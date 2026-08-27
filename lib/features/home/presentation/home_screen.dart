import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/app_strings.dart';
import '../../../core/money.dart';
import '../../alerts/presentation/alerts_screen.dart';
import '../../catalog/presentation/products_list_screen.dart';
import '../../receiving/presentation/receiving_screen.dart';
import '../../sales/presentation/sales_screen.dart';
import 'home_controller.dart';

/// Écran d'accueil du tableau de bord.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  @override
  void initState() {
    super.initState();
    Future(() => ref.read(homeControllerProvider.notifier).load());
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(homeControllerProvider);

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.homeLabel)),
      body: _body(context, state),
    );
  }

  Widget _body(BuildContext context, HomeState state) {
    if (state.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (state.error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
              const SizedBox(height: 16),
              Text(state.error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () =>
                    ref.read(homeControllerProvider.notifier).load(),
                child: const Text(AppStrings.retryButton),
              ),
            ],
          ),
        ),
      );
    }

    final summary = state.summary;
    if (summary == null) {
      return const Center(child: Text('Aucune donnée.'));
    }

    return RefreshIndicator(
      onRefresh: () => ref.read(homeControllerProvider.notifier).load(),
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: _KpiGrid(summary: summary)),
          const SliverToBoxAdapter(child: _ShortcutsSection()),
          if (summary.topProducts.isNotEmpty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Text(
                  AppStrings.homeTopProducts,
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          if (summary.topProducts.isNotEmpty)
            SliverList(
              delegate: SliverChildBuilderDelegate((context, index) {
                final product = summary.topProducts[index];
                return _TopProductTile(index: index, product: product);
              }, childCount: summary.topProducts.length),
            ),
          const SliverPadding(padding: EdgeInsets.only(bottom: 24)),
        ],
      ),
    );
  }
}

class _KpiGrid extends StatelessWidget {
  const _KpiGrid({required this.summary});

  final HomeSummary summary;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _KpiCard(
                  label: AppStrings.homeNetSales,
                  value: Money.formatMinor(summary.todayNetSales),
                  icon: Icons.point_of_sale,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _KpiCard(
                  label: AppStrings.homeGrossProfit,
                  value: Money.formatMinor(summary.todayGrossProfit),
                  icon: Icons.trending_up,
                  color: summary.todayGrossProfit >= 0
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.error,
                  subtitle: summary.profitIsEstimate ? 'Estimation' : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _KpiCard(
                  label: AppStrings.homeActiveAlerts,
                  value: summary.activeAlertsCount.toString(),
                  icon: Icons.notifications,
                  color: summary.activeAlertsCount > 0
                      ? Theme.of(context).colorScheme.tertiary
                      : Theme.of(context).colorScheme.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _KpiCard(
                  label: AppStrings.homeStockValue,
                  value: Money.formatMinor(summary.stockValueMinor),
                  icon: Icons.inventory_2,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.subtitle,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 20, color: color),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              value,
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w700, color: color),
            ),
            if (subtitle != null)
              Text(
                subtitle!,
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(color: Theme.of(context).colorScheme.tertiary),
              ),
          ],
        ),
      ),
    );
  }
}

class _ShortcutsSection extends StatelessWidget {
  const _ShortcutsSection();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              AppStrings.homeShortcuts,
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _ShortcutChip(
                label: AppStrings.homeNewSale,
                icon: Icons.point_of_sale,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SalesScreen()),
                  );
                },
              ),
              _ShortcutChip(
                label: AppStrings.homeReceiving,
                icon: Icons.inventory_2,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const ReceivingScreen()),
                  );
                },
              ),
              _ShortcutChip(
                label: AppStrings.alertsLabel,
                icon: Icons.notifications,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const AlertsScreen()),
                  );
                },
              ),
              _ShortcutChip(
                label: AppStrings.homeProducts,
                icon: Icons.list,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const ProductsListScreen(),
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ShortcutChip extends StatelessWidget {
  const _ShortcutChip({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      avatar: Icon(icon, size: 18),
      label: Text(label),
      onPressed: onTap,
    );
  }
}

class _TopProductTile extends StatelessWidget {
  const _TopProductTile({required this.index, required this.product});

  final int index;
  final TopProductLine product;

  @override
  Widget build(BuildContext context) {
    final quantityDisplay = (product.quantityScaled / product.quantityScale)
        .toStringAsFixed(2);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: Theme.of(context).colorScheme.primaryContainer,
          child: Text(
            '${index + 1}',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onPrimaryContainer,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        title: Text(product.productName),
        subtitle: Text('$quantityDisplay ${product.unit}'),
        trailing: Text(
          Money.formatMinor(product.revenueMinor),
          style: Theme.of(context).textTheme.titleSmall
              ?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
