import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers.dart';
import '../../../app/theme_controller.dart';
import '../../../core/app_strings.dart';
import '../../backup/presentation/backup_screen.dart';
import '../../cash/presentation/cash_journal_screen.dart';
import '../../cash/presentation/cash_session_screen.dart';
import '../../accounting/presentation/accounting_screen.dart';
import '../../guide/presentation/guide_screen.dart';
import '../../inventory/presentation/inventory_screen.dart';
import '../../import/presentation/import_preview_screen.dart';
import '../../receiving/presentation/receiving_screen.dart';
import '../../reports/presentation/profit_report_screen.dart';
import '../../sync/presentation/register_enrollment_screen.dart';

class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeState = ref.watch(themePreferenceControllerProvider);
    final marginTarget = ref.watch(marginTargetControllerProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Plus')),
      body: ListView(
        children: [
          const _SectionHeader('Aide'),
          ListTile(
            leading: const Icon(Icons.menu_book_outlined),
            title: const Text(
              'Guide d\'utilisation',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: const Text(
              'Petites leçons illustrées : vendre, réceptionner, importer…',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _push(context, '/guide', const GuideScreen()),
          ),
          const _SectionHeader('Apparence'),
          ListTile(
            leading: const Icon(Icons.brightness_6_outlined),
            title: const Text('Thème'),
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
          const _SectionHeader('Vente'),
          ListTile(
            leading: const Icon(Icons.percent),
            title: const Text('Cible de marge'),
            subtitle: const Text(
              'Avertit quand la marge d\'un produit passe sous cette cible',
            ),
            trailing: Text(
              '$marginTarget %',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            onTap: () => _editMarginTarget(context, ref, marginTarget),
          ),
          const _SectionHeader('Stock'),
          ListTile(
            leading: const Icon(Icons.inventory_2_outlined),
            title: const Text('Réception de stock'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _push(context, '/receiving', const ReceivingScreen()),
          ),
          ListTile(
            leading: const Icon(Icons.fact_check_outlined),
            title: const Text('Inventaire'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _push(context, '/inventory', const InventoryScreen()),
          ),
          ListTile(
            leading: const Icon(Icons.upload_file_outlined),
            title: const Text('Importer un inventaire (Excel)'),
            subtitle: const Text('Produits, prix et stock initial depuis un .xlsx'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _push(
              context,
              '/import-inventory',
              const ImportInventoryScreen(),
            ),
          ),
          const _SectionHeader('Reporting'),
          ListTile(
            leading: const Icon(Icons.insert_chart_outlined),
            title: const Text(AppStrings.profitReportTitle),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _push(context, '/report', const ProfitReportScreen()),
          ),
          const _SectionHeader('Sauvegarde'),
          ListTile(
            leading: const Icon(Icons.save_alt),
            title: const Text(AppStrings.backupTitle),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _push(context, '/backup', const BackupScreen()),
          ),
          const _SectionHeader('Caisse'),
          ListTile(
            leading: const Icon(Icons.sync_lock_outlined),
            title: const Text('Liaison serveur & synchro'),
            subtitle: const Text(
              'Enrôler la caisse Android, quotas hors ligne et file d\'envoi',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _push(
              context,
              '/register-sync',
              const RegisterEnrollmentScreen(),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.receipt_long_outlined),
            title: const Text('Journal de caisse'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _push(context, '/cash/journal', const CashJournalScreen()),
          ),
          ListTile(
            leading: const Icon(Icons.point_of_sale_outlined),
            title: const Text('Sessions de caisse'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _push(context, '/cash/sessions', const CashSessionScreen()),
          ),
          ListTile(
            leading: const Icon(Icons.account_balance_wallet_outlined),
            title: const Text('Comptabilité'),
            subtitle: const Text('Journal • Sessions • Dépenses • Fournisseurs'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _push(context, '/accounting', const AccountingScreen()),
          ),
          const _SectionHeader('À propos'),
          const ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('Tsenako'),
            subtitle: Text('Gestion de mini-marché, version 2.9.1+8'),
          ),
        ],
      ),
    );
  }

  void _push(BuildContext context, String location, Widget fallback) {
    try {
      GoRouter.of(context).push(location);
    } catch (_) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => fallback));
    }
  }

  /// Édition de la cible de marge : slider 0–100 %, persistée immédiatement.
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
          title: const Text('Cible de marge'),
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
      await ref.read(marginTargetControllerProvider.notifier).setTarget(
        value.round(),
      );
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

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          color: Theme.of(context).colorScheme.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
