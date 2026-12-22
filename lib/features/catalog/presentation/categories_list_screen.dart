import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/theme/tokens.dart';
import '../../../app/widgets/tsenako_widgets.dart';
import '../../../database/app_database.dart';
import '../../import/presentation/import_preview_screen.dart';
import '../../receiving/presentation/receiving_screen.dart';
import 'categories_list_controller.dart';
import 'category_form_screen.dart';
import 'products_list_screen.dart';

/// Onglet Stock / Catégories (addendum §15.5 : conserve l'écran existant
/// Catégories avec résumé réel de valeur de stock et accès Produits/Réception).
class CategoriesListScreen extends ConsumerWidget {
  const CategoriesListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(categoriesListControllerProvider);
    final homeState = ref.watch(homeControllerProvider);
    final summary = homeState.summary;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Stock'),
        actions: [
          IconButton(
            icon: const Icon(Icons.inventory_2_outlined),
            tooltip: 'Voir les produits',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ProductsListScreen()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.upload_file_outlined),
            tooltip: 'Importer un inventaire (Excel)',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ImportInventoryScreen()),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'categories_list_fab',
        onPressed: () => _openForm(context, ref),
        backgroundColor: TColors.mango,
        foregroundColor: Colors.white,
        tooltip: 'Ajouter une catégorie',
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'Catégorie',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: _buildBody(context, ref, state, summary?.stockValueMinor, isDark),
    );
  }

  Widget _buildBody(
    BuildContext context,
    WidgetRef ref,
    CategoriesListState state,
    int? stockValueMinor,
    bool isDark,
  ) {
    if (state.loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (state.error != null) {
      return EmptyState(
        icon: Icons.cloud_off_rounded,
        title: 'Chargement impossible',
        message: state.error!,
        actionLabel: 'Réessayer',
        onAction: () =>
            ref.read(categoriesListControllerProvider.notifier).load(),
      );
    }

    return RefreshIndicator(
      color: TColors.green700,
      onRefresh: () async {
        await Future.wait([
          ref.read(categoriesListControllerProvider.notifier).load(),
          ref.read(homeControllerProvider.notifier).load(),
        ]);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          TSpace.screenPadding,
          TSpace.sm,
          TSpace.screenPadding,
          96,
        ),
        children: [
          if (stockValueMinor != null) ...[
            _StockHeroCard(
              stockValueMinor: stockValueMinor,
              categoryCount: state.categories.length,
            ),
            const SizedBox(height: TSpace.md),
          ],
          _QuickStockActions(
            onProducts: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ProductsListScreen()),
            ),
            onReceive: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ReceivingScreen()),
            ),
            onImport: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ImportInventoryScreen()),
            ),
          ),
          const SizedBox(height: TSpace.md),
          if (state.categories.isEmpty)
            EmptyState(
              icon: Icons.folder_open_rounded,
              title: 'Aucune catégorie',
              message: 'Créez votre première catégorie de produits.',
              actionLabel: 'Ajouter une catégorie',
              onAction: () => _openForm(context, ref),
            )
          else ...[
            SectionHeader(
              title: 'Vos catégories (${state.categories.length})',
              actionLabel: 'Produits',
              onAction: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const ProductsListScreen()),
              ),
            ),
            const SizedBox(height: TSpace.sm),
            for (final (index, category) in state.categories.indexed)
              _CategoryCard(
                category: category,
                paletteIndex: index,
                isDark: isDark,
                onTap: () => _openForm(context, ref, category),
                onMore: () => _showActions(context, ref, category),
              ),
          ],
        ],
      ),
    );
  }

  Future<void> _openForm(
    BuildContext context,
    WidgetRef ref, [
    Category? category,
  ]) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => CategoryFormScreen(category: category)),
    );
    if (changed == true) {
      ref.read(categoriesListControllerProvider.notifier).load();
    }
  }

  void _showActions(BuildContext context, WidgetRef ref, Category category) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Modifier'),
              onTap: () {
                Navigator.of(context).pop();
                _openForm(context, ref, category);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: TColors.danger),
              title: const Text(
                'Supprimer',
                style: TextStyle(color: TColors.danger),
              ),
              onTap: () {
                Navigator.of(context).pop();
                _confirmDeactivate(context, ref, category);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDeactivate(
    BuildContext context,
    WidgetRef ref,
    Category category,
  ) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer la catégorie ?'),
        content: const Text(
          'La catégorie sera désactivée. Les produits associés ne seront plus classés ici.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Annuler'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: TColors.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              ref
                  .read(categoriesListControllerProvider.notifier)
                  .deactivate(category.id);
              Navigator.of(context).pop();
            },
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
  }
}

class _StockHeroCard extends StatelessWidget {
  const _StockHeroCard({
    required this.stockValueMinor,
    required this.categoryCount,
  });

  final int stockValueMinor;
  final int categoryCount;

  @override
  Widget build(BuildContext context) {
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
                const Text(
                  'Valeur du stock',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: TColors.lime,
                  ),
                ),
                const SizedBox(height: 8),
                MoneyText(
                  stockValueMinor,
                  size: 32,
                  color: Colors.white,
                  useDisplayFont: true,
                ),
                const SizedBox(height: 6),
                Text(
                  '$categoryCount catégorie${categoryCount > 1 ? 's' : ''} active${categoryCount > 1 ? 's' : ''}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: Colors.white70,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickStockActions extends StatelessWidget {
  const _QuickStockActions({
    required this.onProducts,
    required this.onReceive,
    required this.onImport,
  });

  final VoidCallback onProducts;
  final VoidCallback onReceive;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    Widget tile(IconData icon, String label, VoidCallback onTap) {
      return Expanded(
        child: Material(
          color: isDark ? TColors.nightCard : TColors.paper,
          borderRadius: BorderRadius.circular(TRadius.button),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(TRadius.button),
            child: Container(
              constraints: const BoxConstraints(minHeight: 68),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(TRadius.button),
                border: Border.all(
                  color: isDark ? TColors.nightLine : TColors.line,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: 22,
                    color: isDark ? TColors.lime : TColors.green900,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: isDark ? TColors.nightInk : TColors.ink,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        tile(Icons.list_alt_rounded, 'Produits', onProducts),
        const SizedBox(width: 10),
        tile(Icons.move_to_inbox_rounded, 'Réception', onReceive),
        const SizedBox(width: 10),
        tile(Icons.upload_file_rounded, 'Excel', onImport),
      ],
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({
    required this.category,
    required this.paletteIndex,
    required this.isDark,
    required this.onTap,
    required this.onMore,
  });

  final Category category;
  final int paletteIndex;
  final bool isDark;
  final VoidCallback onTap;
  final VoidCallback onMore;

  (Color bg, Color fg) _warmTone() {
    final lightPairs = <(Color, Color)>[
      (TColors.okBg, TColors.green700),
      (TColors.warnBg, TColors.mangoDark),
      (TColors.sand, TColors.green900),
      (TColors.dangerBg, TColors.danger),
    ];
    final darkPairs = <(Color, Color)>[
      (TColors.nightSand, TColors.lime),
      (TColors.nightWarnBg, TColors.nightWarn),
      (TColors.nightLine, TColors.nightInk),
      (TColors.nightDangerBg, TColors.nightDanger),
    ];
    final list = isDark ? darkPairs : lightPairs;
    return list[paletteIndex % list.length];
  }

  @override
  Widget build(BuildContext context) {
    final bg = isDark ? TColors.nightCard : TColors.paper;
    final line = isDark ? TColors.nightLine : TColors.line;
    final ink = isDark ? TColors.nightInk : TColors.ink;
    final (chipBg, chipFg) = _warmTone();

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: line),
        boxShadow: isDark ? null : const [TShadow.card],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: chipBg,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Center(
                    child: Text(
                      productMonogram(category.name),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: chipFg,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    category.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: ink,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.more_vert_rounded),
                  color: isDark ? TColors.nightInkSoft : TColors.inkSoft,
                  onPressed: onMore,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
