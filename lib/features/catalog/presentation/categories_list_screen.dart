import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../import/presentation/import_preview_screen.dart';
import '../../../database/app_database.dart';
import 'categories_list_controller.dart';
import 'category_form_screen.dart';

class CategoriesListScreen extends ConsumerWidget {
  const CategoriesListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(categoriesListControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Catégories'),
        actions: [
          IconButton(
            icon: const Icon(Icons.upload_file_outlined),
            tooltip: 'Importer un inventaire (Excel)',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ImportInventoryScreen()),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'categories_list_fab',
        onPressed: () => _openForm(context, ref),
        tooltip: 'Ajouter une catégorie',
        child: const Icon(Icons.add),
      ),
      body: _buildBody(context, ref, state),
    );
  }

  Widget _buildBody(
    BuildContext context,
    WidgetRef ref,
    CategoriesListState state,
  ) {
    if (state.loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (state.error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(state.error!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.tonal(
              onPressed: () =>
                  ref.read(categoriesListControllerProvider.notifier).load(),
              child: const Text('Réessayer'),
            ),
          ],
        ),
      );
    }

    if (state.categories.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.folder_open_outlined, size: 64),
            const SizedBox(height: 16),
            const Text(
              'Aucune catégorie',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 8),
            const Text(
              'Créez votre première catégorie de produits.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => _openForm(context, ref),
              child: const Text('Ajouter une catégorie'),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      itemCount: state.categories.length,
      itemBuilder: (context, index) {
        final category = state.categories[index];
        return ListTile(
          leading: _colorCircle(category.colorHex),
          title: Text(category.name),
          trailing: IconButton(
            icon: const Icon(Icons.more_vert),
            onPressed: () => _showActions(context, ref, category),
          ),
          onTap: () => _openForm(context, ref, category),
        );
      },
    );
  }

  Widget? _colorCircle(String? colorHex) {
    if (colorHex == null || colorHex.isEmpty) return null;
    final color = _parseColor(colorHex);
    if (color == null) return null;
    return CircleAvatar(backgroundColor: color, radius: 14);
  }

  Color? _parseColor(String hex) {
    final buffer = StringBuffer();
    if (hex.length == 6 || hex.length == 7) buffer.write('ff');
    buffer.write(hex.replaceFirst('#', ''));
    final value = int.tryParse(buffer.toString(), radix: 16);
    if (value == null) return null;
    return Color(value);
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
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit),
              title: const Text('Modifier'),
              onTap: () {
                Navigator.of(context).pop();
                _openForm(context, ref, category);
              },
            ),
            ListTile(
              leading: Icon(
                Icons.delete,
                color: Theme.of(context).colorScheme.error,
              ),
              title: Text(
                'Supprimer',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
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
