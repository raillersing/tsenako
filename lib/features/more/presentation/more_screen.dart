import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers.dart';
import '../../../app/theme/tokens.dart';
import '../../../app/theme_controller.dart';
import '../../../app/widgets/tsenako_widgets.dart';
import '../../../core/app_strings.dart';
import '../../accounting/presentation/accounting_screen.dart';
import '../../backup/presentation/backup_screen.dart';
import '../../cash/presentation/cash_journal_screen.dart';
import '../../cash/presentation/cash_session_screen.dart';
import '../../catalog/presentation/products_list_screen.dart';
import '../../guide/presentation/guide_screen.dart';
import '../../import/presentation/import_preview_screen.dart';
import '../../inventory/presentation/inventory_screen.dart';
import '../../receiving/presentation/receiving_screen.dart';
import '../../reports/presentation/profit_report_screen.dart';
import '../../sync/data/register_sync_service.dart';
import '../../sync/presentation/register_enrollment_screen.dart';

/// Écran Plus : carte magasin, état de synchro réel, grille d'accès et réglages.
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  static const String _appVersion = '2.9.1+8';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeState = ref.watch(themePreferenceControllerProvider);
    final marginTarget = ref.watch(marginTargetControllerProvider);
    final store = ref.watch(currentStoreProvider).valueOrNull;
    final syncStatus = ref.watch(syncStatusProvider).valueOrNull;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final storeName = store?.name ?? 'Tsenako';
    final currency = store?.currencyCode ?? 'MGA';
    final syncState = _resolveSyncState(syncStatus);

    return Scaffold(
      appBar: AppBar(title: const Text('Plus')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          TSpace.screenPadding,
          TSpace.sm,
          TSpace.screenPadding,
          TSpace.lg,
        ),
        children: [
          // Carte magasin
          Card(
            child: Padding(
              padding: const EdgeInsets.all(TSpace.md),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: isDark ? TColors.lime : TColors.green900,
                    child: Text(
                      storeName.isNotEmpty
                          ? storeName.substring(0, 1).toUpperCase()
                          : 'T',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: isDark ? TColors.green900 : Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          storeName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Devise : $currency',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Carte état de synchronisation réelle (inspirée de 02a écran 05)
          Material(
            color: TColors.green900,
            borderRadius: BorderRadius.circular(TRadius.card),
            child: InkWell(
              borderRadius: BorderRadius.circular(TRadius.card),
              onTap: () => _push(
                context,
                '/register-sync',
                const RegisterEnrollmentScreen(),
              ),
              child: Padding(
                padding: const EdgeInsets.all(TSpace.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: const BoxDecoration(
                            color: TColors.lime,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.sync_rounded,
                            color: TColors.green900,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Liaison serveur & synchro',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _syncSubtitle(syncStatus),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: Colors.white70,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: Colors.white70,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SyncStatusPill(
                      state: syncState,
                      pendingCount: syncStatus?.pendingCount ?? 0,
                      onDark: true,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: TSpace.lg),
          const SectionHeader(title: 'Outils magasin'),
          const SizedBox(height: TSpace.sm),
          // Grille 2 colonnes des modules métier
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.32,
            children: [
              _ModuleCard(
                icon: Icons.point_of_sale_rounded,
                title: 'Caisse',
                subtitle: 'Sessions & journal',
                onTap: () => _push(
                  context,
                  '/cash/sessions',
                  const CashSessionScreen(),
                ),
              ),
              _ModuleCard(
                icon: Icons.inventory_rounded,
                title: 'Réception',
                subtitle: 'Entrées & lots',
                onTap: () => _push(
                  context,
                  '/receiving',
                  const ReceivingScreen(),
                ),
              ),
              _ModuleCard(
                icon: Icons.category_rounded,
                title: 'Catalogue',
                subtitle: 'Produits & prix',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ProductsListScreen()),
                ),
              ),
              _ModuleCard(
                icon: Icons.insert_chart_rounded,
                title: AppStrings.profitReportTitle,
                subtitle: 'Ventes & marge',
                onTap: () => _push(
                  context,
                  '/report',
                  const ProfitReportScreen(),
                ),
              ),
              _ModuleCard(
                icon: Icons.upload_file_rounded,
                title: 'Import Excel',
                subtitle: 'Catalogue & stock',
                onTap: () => _push(
                  context,
                  '/import-inventory',
                  const ImportInventoryScreen(),
                ),
              ),
              _ModuleCard(
                icon: Icons.fact_check_rounded,
                title: 'Inventaire',
                subtitle: 'Comptage & écarts',
                onTap: () => _push(
                  context,
                  '/inventory',
                  const InventoryScreen(),
                ),
              ),
              _ModuleCard(
                icon: Icons.save_alt_rounded,
                title: AppStrings.backupTitle,
                subtitle: 'Export & sécurité',
                onTap: () => _push(
                  context,
                  '/backup',
                  const BackupScreen(),
                ),
              ),
              _ModuleCard(
                icon: Icons.menu_book_rounded,
                title: 'Guide',
                subtitle: 'Leçons rapides',
                onTap: () => _push(
                  context,
                  '/guide',
                  const GuideScreen(),
                ),
              ),
            ],
          ),
          const SizedBox(height: TSpace.lg),
          const SectionHeader(title: 'Finances'),
          const SizedBox(height: TSpace.sm),
          Card(
            child: Column(
              children: [
                ListTile(
                  minTileHeight: 60,
                  leading: const Icon(Icons.receipt_long_rounded),
                  title: const Text(
                    'Journal de caisse',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _push(
                    context,
                    '/cash/journal',
                    const CashJournalScreen(),
                  ),
                ),
                const Divider(indent: 56),
                ListTile(
                  minTileHeight: 60,
                  leading: const Icon(Icons.account_balance_wallet_rounded),
                  title: const Text(
                    'Comptabilité',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text('Dépenses • Fournisseurs'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _push(
                    context,
                    '/accounting',
                    const AccountingScreen(),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: TSpace.lg),
          const SectionHeader(title: 'Réglages'),
          const SizedBox(height: TSpace.sm),
          Card(
            child: Column(
              children: [
                ListTile(
                  minTileHeight: 64,
                  leading: const Icon(Icons.brightness_6_rounded),
                  title: const Text(
                    'Thème',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(_label(themeState.mode)),
                  trailing: DropdownButtonHideUnderline(
                    child: DropdownButton<AppThemeMode>(
                      value: themeState.mode,
                      onChanged: (mode) {
                        if (mode != null) {
                          ref
                              .read(themePreferenceControllerProvider.notifier)
                              .setMode(mode);
                        }
                      },
                      items: const [
                        DropdownMenuItem(
                          value: AppThemeMode.system,
                          child: Text('Système'),
                        ),
                        DropdownMenuItem(
                          value: AppThemeMode.light,
                          child: Text('Clair'),
                        ),
                        DropdownMenuItem(
                          value: AppThemeMode.dark,
                          child: Text('Sombre'),
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(indent: 56),
                ListTile(
                  minTileHeight: 64,
                  leading: const Icon(Icons.percent_rounded),
                  title: const Text(
                    'Marge cible',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text('Seuil d\'alerte sur les fiches produit'),
                  trailing: Text(
                    '$marginTarget %',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  onTap: () => _editMarginTarget(context, ref, marginTarget),
                ),
                const Divider(indent: 56),
                const ListTile(
                  minTileHeight: 64,
                  leading: Icon(Icons.info_outline_rounded),
                  title: Text(
                    'À propos • v$_appVersion',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    'Outil de gestion interne — pas une caisse fiscale certifiée.',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: TSpace.md),
          Text(
            'Tsenako v$_appVersion',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  SyncBadgeState _resolveSyncState(LocalSyncStatus? status) {
    if (status == null || !status.configured) return SyncBadgeState.standalone;
    if (status.pendingCount > 0) return SyncBadgeState.pendingOffline;
    return SyncBadgeState.synced;
  }

  String _syncSubtitle(LocalSyncStatus? status) {
    if (status == null || !status.configured) {
      return 'Mode autonome — enrôler pour relier au PC';
    }
    if (status.pendingCount > 0) {
      return '${status.pendingCount} vente(s) en attente d\'envoi';
    }
    return status.registerName ?? 'Caisse reliée au serveur local';
  }

  void _push(BuildContext context, String location, Widget fallback) {
    try {
      GoRouter.of(context).push(location);
    } catch (_) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => fallback));
    }
  }

  Future<void> _editMarginTarget(
    BuildContext context,
    WidgetRef ref,
    int current,
  ) async {
    var value = current.toDouble();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setState) => AlertDialog(
          title: const Text('Marge cible'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${value.round()} %',
                style: Theme.of(dialogContext).textTheme.headlineSmall,
              ),
              Slider(
                value: value,
                min: 0,
                max: 100,
                divisions: 20,
                label: '${value.round()} %',
                onChanged: (v) => setState(() => value = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true && context.mounted) {
      await ref
          .read(marginTargetControllerProvider.notifier)
          .setTarget(value.round());
    }
  }

  String _label(AppThemeMode mode) {
    return switch (mode) {
      AppThemeMode.system => 'Suivre le réglage du téléphone',
      AppThemeMode.light => 'Toujours clair',
      AppThemeMode.dark => 'Toujours sombre',
    };
  }
}

class _ModuleCard extends StatelessWidget {
  const _ModuleCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: isDark ? TColors.nightCard : TColors.paper,
        borderRadius: BorderRadius.circular(TRadius.card),
        border: Border.all(
          color: isDark ? TColors.nightLine : TColors.line,
        ),
        boxShadow: isDark ? null : const [TShadow.card],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(TRadius.card),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(TRadius.card),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: isDark ? TColors.nightSand : TColors.sand,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    icon,
                    size: 20,
                    color: isDark ? TColors.lime : TColors.green900,
                  ),
                ),
                const Spacer(),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
