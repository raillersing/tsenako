// ignore_for_file: unused_element, unused_element_parameter
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/app_strings.dart';
import '../../../core/money.dart';
import '../../alerts/presentation/alerts_screen.dart';
import '../../catalog/presentation/products_list_screen.dart';
import '../../guide/presentation/guide_screen.dart';
import '../../import/presentation/import_preview_screen.dart';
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
      appBar: AppBar(
        title: const Text(AppStrings.homeLabel),
        actions: [
          IconButton(
            icon: const Icon(Icons.menu_book_outlined),
            tooltip: 'Guide d\'utilisation',
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const GuideScreen())),
          ),
        ],
      ),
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
    if (summary == null) return const Center(child: Text('Aucune donnée.'));
    return RefreshIndicator(
      onRefresh: () => ref.read(homeControllerProvider.notifier).load(),
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: _BentoHeader(summary: summary)),
          SliverToBoxAdapter(child: _BentoGrid(summary: summary)),
          const SliverToBoxAdapter(child: _ShortcutChips()),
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
              delegate: SliverChildBuilderDelegate(
                (context, index) => _TopProductTile(
                  index: index,
                  product: summary.topProducts[index],
                ),
                childCount: summary.topProducts.length,
              ),
            ),
          const SliverPadding(padding: EdgeInsets.only(bottom: 24)),
        ],
      ),
    );
  }
}

class _BentoHeader extends StatelessWidget {
  const _BentoHeader({required this.summary});
  final HomeSummary summary;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Votre magasin',
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w900, letterSpacing: -1),
          ),
          const SizedBox(height: 4),
          Text(
            'Aujourd’hui • ${summary.activeAlertsCount} alerte${summary.activeAlertsCount > 1 ? 's' : ''}',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _BentoGrid extends StatelessWidget {
  const _BentoGrid({required this.summary});
  final HomeSummary summary;
  @override
  Widget build(BuildContext context) {
    final kpis = Column(
      children: [
        _KpiCard(
          label: 'Alertes',
          value: summary.activeAlertsCount.toString(),
          icon: Icons.warning_amber_rounded,
          color: summary.activeAlertsCount > 0
              ? const Color(0xFF9A5A0A)
              : Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(height: 12),
        _KpiCard(
          label: 'Valeur du stock',
          value: Money.formatMinor(summary.stockValueMinor),
          icon: Icons.inventory_2_outlined,
          color: Theme.of(context).colorScheme.primary,
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 390 ||
                  MediaQuery.textScalerOf(context).scale(14) > 19) {
                return Column(
                  children: [
                    const _HeroScanCard(),
                    const SizedBox(height: 12),
                    kpis,
                  ],
                );
              }
              return Row(
                children: [
                  const Expanded(child: _HeroScanCard()),
                  const SizedBox(width: 12),
                  Expanded(child: kpis),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFF0A0F1E),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Chiffre d’affaires — aujourd’hui',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: const Color(0xFF94A3B8),
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  Money.formatMinor(summary.todayNetSales),
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 28,
                  ),
                ),
                if (summary.dailySalesMinor.any((v) => v > 0)) ...[
                  const SizedBox(height: 10),
                  _Sparkline(values: summary.dailySalesMinor),
                  const SizedBox(height: 4),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEAF7EF),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: const Color(0xFFD1FAE5)),
                      ),
                      child: const Text(
                        'Aujourd’hui',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          color: Color(0xFF0B6B4D),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Marge ${Money.formatMinor(summary.todayGrossProfit)}${summary.profitIsEstimate ? ' • est.' : ''}',
                        style: const TextStyle(
                          color: Color(0xFF94A3B8),
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Mini-graphe du CA des 7 derniers jours : 7 barres fines fondues à la
/// base, la barre d'aujourd'hui à pleine opacité. Pas d'axe : la carte
/// affiche déjà le total du jour en gros.
class _Sparkline extends StatelessWidget {
  const _Sparkline({required this.values});

  final List<int> values;

  @override
  Widget build(BuildContext context) {
    final max = values.fold<int>(0, (m, v) => v > m ? v : m);
    return Semantics(
      label: 'Chiffre d’affaires des 7 derniers jours',
      child: SizedBox(
        height: 30,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final (i, value) in values.indexed) ...[
              if (i > 0) const SizedBox(width: 2),
              Expanded(
                child: Container(
                  height: value <= 0 ? 2 : 4 + ((value / max) * 26),
                  decoration: BoxDecoration(
                    color: const Color(0xFF14B87A)
                        .withValues(alpha: i == values.length - 1 ? 1 : 0.45),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _HeroScanCard extends StatefulWidget {
  const _HeroScanCard();
  @override
  State<_HeroScanCard> createState() => _HeroScanCardState();
}

class _HeroScanCardState extends State<_HeroScanCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  late final Animation<double> _pulse;
  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
    _pulse = Tween<double>(
      begin: 0.92,
      end: 1.08,
    ).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut));
    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = Theme.of(context).brightness == Brightness.light
        ? const Color(0xFF0A0F1E)
        : scheme.onSurface;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () =>
          Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const SalesScreen())),
      child: Container(
        height: 148,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: scheme.outlineVariant),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Stack(
          children: [
            // shutter corners
            Positioned(
              top: 0,
              left: 0,
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(color: ink, width: 2),
                    top: BorderSide(color: ink, width: 2),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 0,
              right: 0,
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  border: Border(
                    right: BorderSide(color: ink, width: 2),
                    top: BorderSide(color: ink, width: 2),
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 0,
              left: 0,
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(color: ink, width: 2),
                    bottom: BorderSide(color: ink, width: 2),
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 0,
              right: 0,
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  border: Border(
                    right: BorderSide(color: ink, width: 2),
                    bottom: BorderSide(color: ink, width: 2),
                  ),
                ),
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AnimatedBuilder(
                      animation: _pulse,
                      builder: (_, child) =>
                          Transform.scale(scale: _pulse.value, child: child),
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: ink,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.qr_code_scanner,
                          color: scheme.surface,
                          size: 18,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Scanner',
                        style: Theme.of(context).textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w900),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: ink,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '→ Vente éclair',
                    style: TextStyle(
                      color: scheme.surface,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ShortcutChips extends StatelessWidget {
  const _ShortcutChips();
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          ActionChip(
            label: const Text('Vente'),
            avatar: const Icon(Icons.point_of_sale, size: 18),
            backgroundColor: scheme.inverseSurface,
            labelStyle: TextStyle(color: scheme.onInverseSurface),
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const SalesScreen())),
          ),
          ActionChip(
            label: const Text('+ Stock'),
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const ReceivingScreen())),
          ),
          ActionChip(
            label: const Text('Alertes'),
            avatar: const Icon(Icons.notifications, size: 16),
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const AlertsScreen())),
          ),
          ActionChip(
            label: const Text('Produits'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ProductsListScreen()),
            ),
          ),
          ActionChip(
            label: const Text('Importer Excel'),
            avatar: const Icon(Icons.upload_file, size: 18),
            backgroundColor: const Color(0xFFEAF7EF),
            labelStyle: const TextStyle(
              color: Color(0xFF0B6B4D),
              fontWeight: FontWeight.w700,
            ),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ImportInventoryScreen()),
            ),
          ),
          ActionChip(
            label: const Text('Guide'),
            avatar: const Icon(Icons.menu_book_outlined, size: 16),
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const GuideScreen())),
          ),
        ],
      ),
    );
  }
}

class _KpiGrid extends StatelessWidget {
  const _KpiGrid({required this.summary});
  final HomeSummary summary;
  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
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
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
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
  Widget build(BuildContext context) => const SizedBox.shrink();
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
  Widget build(BuildContext context) => const SizedBox.shrink();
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
