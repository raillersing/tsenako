import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/app_strings.dart';
import '../../import/presentation/import_preview_screen.dart';
import 'inventory_controller.dart';
import 'inventory_count_screen.dart';

/// Écran de liste des comptages d'inventaire.
class InventoryScreen extends ConsumerStatefulWidget {
  const InventoryScreen({super.key});

  @override
  ConsumerState<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends ConsumerState<InventoryScreen> {
  @override
  void initState() {
    super.initState();
    Future(() => ref.read(inventoryControllerProvider.notifier).loadCounts());
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(inventoryControllerProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Inventaire', style: TextStyle(fontFamily: 'Fraunces', fontWeight: FontWeight.w900)), centerTitle: false),
      body: _body(context, state),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _createCount(context),
        icon: const Icon(Icons.add),
        label: const Text('Nouveau comptage'),
      ),
    );
  }

  Widget _body(BuildContext context, InventoryState state) {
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
                    ref.read(inventoryControllerProvider.notifier).loadCounts(),
                child: const Text(AppStrings.retryButton),
              ),
            ],
          ),
        ),
      );
    }

    if (state.counts.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const _ImportExcelCard(),
          const SizedBox(height: 24),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.inventory_2_outlined,
                size: 56,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text(
                AppStrings.inventoryEmpty,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              const Text(
                AppStrings.inventoryEmptySubtitle,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ],
      );
    }

    return RefreshIndicator(
      onRefresh: () =>
          ref.read(inventoryControllerProvider.notifier).loadCounts(),
      child: ListView.builder(
        itemCount: state.counts.length + 1,
        itemBuilder: (context, index) {
          // Carte d'import Excel toujours visible en tête de liste.
          if (index == 0) return const _ImportExcelCard();
          final count = state.counts[index - 1];
          return _CountTile(
            count: count,
            onTap: () => _openCount(context, count.id),
          );
        },
      ),
    );
  }

  Future<void> _createCount(BuildContext context) async {
    final controller = ref.read(inventoryControllerProvider.notifier);
    final count = await controller.createCount();
    if (count != null && context.mounted) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => InventoryCountScreen(countId: count.id),
        ),
      );
      controller.loadCounts();
    }
  }

  Future<void> _openCount(BuildContext context, String countId) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => InventoryCountScreen(countId: countId)),
    );
    ref.read(inventoryControllerProvider.notifier).loadCounts();
  }
}

/// Carte d'import Excel : mise en avant volontairement forte pour que
/// l'utilisateur trouve le moyen le plus rapide de remplir son inventaire.
class _ImportExcelCard extends StatelessWidget {
  const _ImportExcelCard();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? TColors.nightSand : TColors.okBg;
    final accent = isDark ? TColors.lime : TColors.green900;
    final ink = isDark ? TColors.nightInk : TColors.ink;
    final inkSoft = isDark ? TColors.nightInkSoft : TColors.inkSoft;
    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(TRadius.button),
        border: Border.all(color: accent, width: 1.4),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(TRadius.button),
          onTap: () {
            try {
              GoRouter.of(context).push('/import-inventory');
            } catch (_) {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const ImportInventoryScreen(),
                ),
              );
            }
          },
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.upload_file,
                    color: isDark ? TColors.green900 : Colors.white,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Importer un inventaire (Excel)',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          color: ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Produits, prix, stock initial, DLC et codes-barres '
                        'depuis un fichier .xlsx',
                        style: TextStyle(fontSize: 12.5, color: inkSoft),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: accent),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CountTile extends StatelessWidget {
  const _CountTile({required this.count, required this.onTap});

  final InventoryCountView count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isFinalized = count.status == 'finalized';
    final date =
        '${count.countDate.day.toString().padLeft(2, '0')}/'
        '${count.countDate.month.toString().padLeft(2, '0')}/'
        '${count.countDate.year}';

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final badgeBg = isFinalized
        ? (isDark ? TColors.nightSand : TColors.okBg)
        : (isDark ? TColors.nightWarnBg : TColors.warnBg);
    final badgeFg = isFinalized
        ? (isDark ? TColors.lime : TColors.green700)
        : (isDark ? TColors.nightWarn : TColors.mangoDark);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Material(
        color: Colors.transparent,
        child: ListTile(
          leading: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              isFinalized ? Icons.check_circle : Icons.edit,
              color: badgeFg,
              size: 18,
            ),
          ),
          title: Text(
            'Comptage du $date',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            '${count.lines.length} produit(s)',
            style: TextStyle(
              fontSize: 12.5,
              color: isDark ? TColors.nightInkSoft : TColors.inkSoft,
            ),
          ),
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(TRadius.chip),
            ),
            child: Text(
              isFinalized ? 'Finalisé' : 'Brouillon',
              style: TextStyle(
                fontSize: 12,
                color: badgeFg,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          onTap: onTap,
        ),
      ),
    );
  }
}
