import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/app_strings.dart';

/// Écran de sauvegarde et d'export local.
class BackupScreen extends ConsumerWidget {
  const BackupScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(backupControllerProvider);

    return Scaffold(
      backgroundColor: const Color(0xFFFCFCF9),
      appBar: AppBar(backgroundColor: Colors.white, title: const Text('Sauvegarde', style: TextStyle(fontFamily: 'Fraunces', fontWeight: FontWeight.w900)), centerTitle: false),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          _ActionCard(
            icon: Icons.save_alt,
            title: AppStrings.backupDatabaseButton,
            subtitle: AppStrings.backupDatabaseSubtitle,
            isLoading: state.isBackingUp,
            onTap: () => _pickDirectoryAnd(
              context,
              (directory) => ref
                  .read(backupControllerProvider.notifier)
                  .backupDatabase(directory),
            ),
          ),
          const SizedBox(height: 16),
          _ActionCard(
            icon: Icons.file_download_outlined,
            title: AppStrings.backupExportCsvButton,
            subtitle: AppStrings.backupExportCsvSubtitle,
            isLoading: state.isExporting,
            onTap: () => _pickDirectoryAnd(
              context,
              (directory) => ref
                  .read(backupControllerProvider.notifier)
                  .exportSalesCsv(directory),
            ),
          ),
          const SizedBox(height: 16),
          _ActionCard(
            icon: Icons.restore,
            title: AppStrings.backupRestoreButton,
            subtitle: AppStrings.backupRestoreSubtitle,
            isLoading: state.isRestoring,
            onTap: () => _pickFileAndRestore(context, ref),
          ),
          if (state.previewManifest != null) ...[
            const SizedBox(height: 16),
            _MessageCard(
              icon: Icons.info_outline,
              message:
                  '${AppStrings.backupPreviewTitle}: v${state.previewManifest!['schemaVersion']} — ${state.previewManifest!['counts']}',
              color: Theme.of(context).colorScheme.tertiary,
            ),
          ],
          if (state.lastRestorePath != null) ...[
            const SizedBox(height: 16),
            _MessageCard(
              icon: Icons.check_circle_outline,
              message:
                  '${AppStrings.backupRestoreSuccess}\n${state.lastRestorePath}',
              color: Theme.of(context).colorScheme.primary,
            ),
          ],
          if (state.error != null) ...[
            const SizedBox(height: 16),
            _MessageCard(
              icon: Icons.error_outline,
              message: state.error!,
              color: Theme.of(context).colorScheme.error,
            ),
          ],
          if (state.lastBackupPath != null) ...[
            const SizedBox(height: 16),
            _MessageCard(
              icon: Icons.check_circle_outline,
              message: '${AppStrings.backupSuccess}\n${state.lastBackupPath}',
              color: Theme.of(context).colorScheme.primary,
            ),
          ],
          if (state.lastExportPath != null) ...[
            const SizedBox(height: 16),
            _MessageCard(
              icon: Icons.check_circle_outline,
              message:
                  '${AppStrings.backupExportSuccess}\n${state.lastExportPath}',
              color: Theme.of(context).colorScheme.primary,
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _pickDirectoryAnd(
    BuildContext context,
    Future<void> Function(Directory directory) action,
  ) async {
    final result = await FilePicker.getDirectoryPath();
    if (result == null) return;
    await action(Directory(result));
  }

  Future<void> _pickFileAndRestore(BuildContext context, WidgetRef ref) async {
    final result = await FilePicker.pickFiles(
      type: FileType.any,
    );
    if (result.isEmpty || result.first.path == null) return;
    final file = File(result.first.path!);
    // Prévisualise puis restaure avec confirmation
    await ref.read(backupControllerProvider.notifier).previewBackup(file);
    if (!context.mounted) return;
    final state = ref.read(backupControllerProvider);
    if (state.error != null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text(AppStrings.backupRestoreButton),
        content: Text(
          'Restaurer ${file.path.split(Platform.pathSeparator).last} ?\n'
          'Un backup de sécurité sera créé automatiquement.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Restaurer'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(backupControllerProvider.notifier).restoreBackup(file);
    }
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.isLoading,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool isLoading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: Theme.of(context).colorScheme.outlineVariant)),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: isLoading ? null : onTap,
        child: Padding(padding: const EdgeInsets.all(16), child: Row(children: [if (isLoading) const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2)) else Container(width: 36, height: 36, decoration: BoxDecoration(color: const Color(0xFFEAF7EF), borderRadius: BorderRadius.circular(10)), child: Icon(icon, color: const Color(0xFF0B6B4D), size: 18)), const SizedBox(width: 16), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontWeight: FontWeight.w700)), const SizedBox(height: 4), Text(subtitle, style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)))]),), const Icon(Icons.chevron_right, size: 18)])),
      ),
    );
  }
}

class _MessageCard extends StatelessWidget {
  const _MessageCard({
    required this.icon,
    required this.message,
    required this.color,
  });

  final IconData icon;
  final String message;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: color.withValues(alpha: 0.08),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
