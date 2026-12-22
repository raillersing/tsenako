import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/theme/tokens.dart';
import '../../../app/widgets/tsenako_widgets.dart';
import '../../../core/app_strings.dart';
import '../../alerts/presentation/alerts_screen.dart';
import '../../catalog/presentation/products_list_screen.dart';
import '../../guide/presentation/guide_screen.dart';
import '../../import/presentation/import_preview_screen.dart';
import '../../receiving/presentation/receiving_screen.dart';
import '../../sales/presentation/sales_screen.dart';
import '../../sync/data/register_sync_service.dart';
import 'home_controller.dart';

String _formatFrenchDate(DateTime date) {
  const weekdays = [
    'lundi',
    'mardi',
    'mercredi',
    'jeudi',
    'vendredi',
    'samedi',
    'dimanche',
  ];
  const months = [
    'janvier',
    'février',
    'mars',
    'avril',
    'mai',
    'juin',
    'juillet',
    'août',
    'septembre',
    'octobre',
    'novembre',
    'décembre',
  ];
  return '${weekdays[date.weekday - 1]} ${date.day} ${months[date.month - 1]}';
}

/// Écran d'accueil « Marché moderne malgache ».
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

  SyncBadgeState _badgeState(LocalSyncStatus? status) {
    if (status == null || !status.configured) return SyncBadgeState.standalone;
    if (status.pendingCount > 0) return SyncBadgeState.pendingOffline;
    return SyncBadgeState.synced;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(homeControllerProvider);
    final store = ref.watch(currentStoreProvider).valueOrNull;
    final syncStatus = ref.watch(syncStatusProvider).valueOrNull;

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.homeLabel),
        actions: [
          IconButton(
            icon: const Icon(Icons.menu_book_rounded),
            tooltip: 'Guide d\'utilisation',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const GuideScreen()),
            ),
          ),
        ],
      ),
      body: _body(context, state, store?.name, syncStatus),
    );
  }

  Widget _body(
    BuildContext context,
    HomeState state,
    String? storeName,
    LocalSyncStatus? syncStatus,
  ) {
    if (state.isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: TColors.green700),
      );
    }
    if (state.error != null) {
      return EmptyState(
        icon: Icons.error_outline_rounded,
        title: 'Données indisponibles',
        message: state.error!,
        actionLabel: AppStrings.retryButton,
        onAction: () => ref.read(homeControllerProvider.notifier).load(),
      );
    }
    final summary = state.summary;
    if (summary == null) {
      return const EmptyState(
        icon: Icons.storefront_rounded,
        title: 'Aucune donnée',
        message: 'Ajoutez un produit ou enregistrez une première vente.',
      );
    }

    final displayName =
        (storeName != null && storeName.trim().isNotEmpty)
            ? storeName.trim()
            : 'Votre magasin';
    final initial = displayName.substring(0, 1).toUpperCase();
    final formattedDate = _formatFrenchDate(DateTime.now());
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return RefreshIndicator(
      color: TColors.green700,
      onRefresh: () async {
        ref.invalidate(syncStatusProvider);
        await ref.read(homeControllerProvider.notifier).load();
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          TSpace.screenPadding,
          TSpace.sm,
          TSpace.screenPadding,
          TSpace.lg,
        ),
        children: [
          TsenakoHeader(
            kicker: 'Bonjour,',
            title: 'Votre magasin',
            subtitle:
                '${storeName != null && storeName.trim().isNotEmpty ? '${storeName.trim()} • ' : ''}$formattedDate',
            trailing: CircleAvatar(
              radius: 22,
              backgroundColor: isDark ? TColors.lime : TColors.green900,
              child: Text(
                initial,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: isDark ? TColors.green900 : Colors.white,
                ),
              ),
            ),
          ),
          const SizedBox(height: TSpace.md),
          // Carte héros Chiffre d'affaires (aucun delta inventé).
          _HeroRevenueCard(
            summary: summary,
            syncState: _badgeState(syncStatus),
            pendingCount: syncStatus?.pendingCount ?? 0,
          ),
          const SizedBox(height: TSpace.md),
          // 3 actions rapides : Scanner (mango), Vente, Réception.
          const _QuickActionsRow(),
          const SizedBox(height: TSpace.md),
          // Indicateurs réels (adaptatif 1 ou 2 colonnes si écran étroit / texte 1.3×+).
          LayoutBuilder(
            builder: (context, constraints) {
              final stackVertically =
                  constraints.maxWidth < 340 ||
                  MediaQuery.textScalerOf(context).scale(14) > 19;
              final stockCard = KpiCard(
                label: 'Valeur du stock',
                icon: Icons.inventory_2_rounded,
                value: MoneyText(
                  summary.stockValueMinor,
                  size: 22,
                  color: isDark ? TColors.lime : TColors.green900,
                ),
              );
              final alertsCard = KpiCard(
                label: 'Alertes',
                icon: Icons.notifications_active_rounded,
                iconBg: summary.activeAlertsCount > 0
                    ? (isDark ? TColors.nightWarnBg : TColors.warnBg)
                    : (isDark ? TColors.nightSand : TColors.okBg),
                iconColor: summary.activeAlertsCount > 0
                    ? (isDark ? TColors.mango : TColors.mangoDark)
                    : (isDark ? TColors.lime : TColors.green700),
                value: Text(
                  '${summary.activeAlertsCount}',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: summary.activeAlertsCount > 0
                        ? (isDark ? TColors.mango : TColors.mangoDark)
                        : (isDark ? TColors.lime : TColors.green900),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                subtitle: summary.activeAlertsCount > 0
                    ? 'à traiter'
                    : 'rien à signaler',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const AlertsScreen()),
                ),
              );
              if (stackVertically) {
                return Column(
                  children: [
                    stockCard,
                    const SizedBox(height: 12),
                    alertsCard,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: stockCard),
                  const SizedBox(width: 12),
                  Expanded(child: alertsCard),
                ],
              );
            },
          ),
          const SizedBox(height: TSpace.md),
          // Raccourcis complémentaires.
          const _SecondaryShortcuts(),
          if (summary.topProducts.isNotEmpty) ...[
            const SizedBox(height: TSpace.md),
            const SectionHeader(title: AppStrings.homeTopProducts),
            const SizedBox(height: TSpace.sm),
            for (final (i, product) in summary.topProducts.indexed)
              _TopProductRow(index: i, product: product),
          ],
        ],
      ),
    );
  }
}

class _HeroRevenueCard extends StatelessWidget {
  const _HeroRevenueCard({
    required this.summary,
    required this.syncState,
    required this.pendingCount,
  });

  final HomeSummary summary;
  final SyncBadgeState syncState;
  final int pendingCount;

  @override
  Widget build(BuildContext context) {
    final marginLabel = summary.profitIsEstimate
        ? 'Marge estimée : '
        : 'Marge du jour : ';

    return Container(
      decoration: BoxDecoration(
        color: TColors.green900,
        borderRadius: BorderRadius.circular(TRadius.hero),
        boxShadow: const [TShadow.card],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const WovenAccentStrip(),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text(
                      "Chiffre d'affaires du jour",
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.2,
                        color: TColors.lime,
                      ),
                    ),
                    SyncStatusPill(
                      state: syncState,
                      pendingCount: pendingCount,
                      compact: true,
                      onDark: true,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                MoneyText(
                  summary.todayNetSales,
                  size: 38,
                  color: Colors.white,
                  useDisplayFont: true,
                ),
                if (summary.dailySalesMinor.any((v) => v > 0)) ...[
                  const SizedBox(height: 14),
                  _SevenDayBars(values: summary.dailySalesMinor),
                ],
                const SizedBox(height: 12),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 4,
                  children: [
                    Text(
                      marginLabel,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Colors.white70,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    MoneyText(
                      summary.todayGrossProfit,
                      size: 13.5,
                      color: summary.todayGrossProfit < 0
                          ? TColors.nightDanger
                          : TColors.lime,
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

class _SevenDayBars extends StatelessWidget {
  const _SevenDayBars({required this.values});

  final List<int> values;

  @override
  Widget build(BuildContext context) {
    final max = values.fold<int>(0, (m, v) => v > m ? v : m);
    return Semantics(
      label: 'Chiffre d\'affaires des 7 derniers jours',
      child: SizedBox(
        height: 36,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final (i, value) in values.indexed) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: Container(
                  height: value <= 0 || max <= 0
                      ? 4
                      : 6 + ((value / max) * 30),
                  decoration: BoxDecoration(
                    color: TColors.lime.withValues(
                      alpha: i == values.length - 1 ? 1.0 : 0.45,
                    ),
                    borderRadius: BorderRadius.circular(6),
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

class _QuickActionsRow extends StatelessWidget {
  const _QuickActionsRow();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _QuickActionButton(
            label: 'Scanner',
            icon: Icons.qr_code_scanner_rounded,
            highlight: true,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SalesScreen()),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _QuickActionButton(
            label: 'Vente',
            icon: Icons.point_of_sale_rounded,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SalesScreen()),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _QuickActionButton(
            label: 'Stock +',
            icon: Icons.inventory_rounded,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ReceivingScreen()),
            ),
          ),
        ),
      ],
    );
  }
}

class _QuickActionButton extends StatelessWidget {
  const _QuickActionButton({
    required this.label,
    required this.icon,
    required this.onTap,
    this.highlight = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = highlight
        ? TColors.mango
        : (isDark ? TColors.nightCard : TColors.paper);
    final fg = highlight
        ? Colors.white
        : (isDark ? TColors.nightInk : TColors.green900);
    final border = highlight
        ? TColors.mango
        : (isDark ? TColors.nightLine : TColors.line);

    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(TRadius.button),
        border: Border.all(color: border),
        boxShadow: isDark ? null : const [TShadow.card],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(TRadius.button),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(TRadius.button),
          child: Container(
            constraints: const BoxConstraints(minHeight: 76),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 24, color: fg),
                const SizedBox(height: 6),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SecondaryShortcuts extends StatelessWidget {
  const _SecondaryShortcuts();

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        ActionChip(
          avatar: const Icon(Icons.inventory_2_outlined, size: 16),
          label: const Text('Produits'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const ProductsListScreen()),
          ),
        ),
        ActionChip(
          avatar: const Icon(Icons.upload_file_rounded, size: 16),
          label: const Text('Importer Excel'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const ImportInventoryScreen()),
          ),
        ),
        ActionChip(
          avatar: const Icon(Icons.notifications_outlined, size: 16),
          label: const Text('Alertes'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const AlertsScreen()),
          ),
        ),
        ActionChip(
          avatar: const Icon(Icons.menu_book_outlined, size: 16),
          label: const Text('Guide'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const GuideScreen()),
          ),
        ),
      ],
    );
  }
}

class _TopProductRow extends StatelessWidget {
  const _TopProductRow({required this.index, required this.product});

  final int index;
  final TopProductLine product;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final quantityDisplay = (product.quantityScaled / product.quantityScale)
        .toStringAsFixed(
          product.quantityScaled % product.quantityScale == 0 ? 0 : 2,
        );

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        leading: CircleAvatar(
          backgroundColor: isDark ? TColors.nightSand : TColors.sand,
          child: Text(
            '${index + 1}',
            style: TextStyle(
              color: isDark ? TColors.lime : TColors.green900,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        title: Text(
          product.productName,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
        subtitle: Text('$quantityDisplay ${product.unit}'),
        trailing: MoneyText(
          product.revenueMinor,
          size: 15,
          color: isDark ? TColors.nightInk : TColors.ink,
        ),
      ),
    );
  }
}
