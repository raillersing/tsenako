import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/money.dart';
import '../../../database/app_database.dart';
import '../../import/presentation/import_preview_screen.dart';
import 'barcode_scanner_screen.dart';
import 'product_form_screen.dart';
import 'products_list_controller.dart';

class ProductsListScreen extends ConsumerStatefulWidget {
  const ProductsListScreen({super.key, this.pickerMode = false});

  /// En mode picker, le tap sur un produit le retourne (pop avec le produit).
  final bool pickerMode;

  @override
  ConsumerState<ProductsListScreen> createState() => _ProductsListScreenState();
}

class _ProductsListScreenState extends ConsumerState<ProductsListScreen> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(productsListControllerProvider);
    final categoriesAsync = ref.watch(categoriesListControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Produits'),
        actions: [
          IconButton(
            icon: const Icon(Icons.upload_file_outlined),
            tooltip: 'Importer (Excel)',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ImportInventoryScreen()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.qr_code_scanner),
            tooltip: 'Scanner un produit',
            onPressed: () => _openScanner(context, ref),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'products_list_fab',
        onPressed: () => _openForm(context),
        tooltip: 'Ajouter un produit',
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Rechercher un produit',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          ref
                              .read(productsListControllerProvider.notifier)
                              .setQuery('');
                        },
                      )
                    : null,
                border: const OutlineInputBorder(),
              ),
              onChanged: (value) => ref
                  .read(productsListControllerProvider.notifier)
                  .setQuery(value),
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                FilterChip(
                  label: const Text('Toutes'),
                  selected: state.selectedCategoryId == null,
                  onSelected: (_) => ref
                      .read(productsListControllerProvider.notifier)
                      .setCategory(null),
                ),
                const SizedBox(width: 8),
                ...categoriesAsync.categories.map((category) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(category.name),
                      selected: state.selectedCategoryId == category.id,
                      onSelected: (_) => ref
                          .read(productsListControllerProvider.notifier)
                          .setCategory(category.id),
                    ),
                  );
                }),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(child: _buildBody(context, state)),
        ],
      ),
    );
  }

  Future<void> _openForm(BuildContext context, {Product? product}) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ProductFormScreen(product: product)),
    );
    if (saved == true && context.mounted) {
      ref.read(productsListControllerProvider.notifier).load();
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Produit enregistré.')));
    }
  }

  Future<void> _openScanner(BuildContext context, WidgetRef ref) async {
    final result = await Navigator.of(context).push<ScanResult>(
      MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
    );
    if (result == null || !context.mounted) return;

    switch (result) {
      case ScanFoundProduct(:final productId):
        final product = await ref
            .read(productRepositoryProvider)
            .getById(productId);
        if (!context.mounted) return;
        if (product != null) {
          _showProductFound(context, product);
        } else {
          _showMessage(context, 'Produit introuvable.');
        }
      case ScanUnknownBarcode(:final rawValue):
        _showUnknownBarcode(context, rawValue);
      case ScanInvalidBarcode(:final rawValue):
        _showMessage(
          context,
          rawValue.isEmpty
              ? 'Code-barre invalide ou non standard.'
              : 'Code-barre invalide : $rawValue',
        );
    }
  }

  void _showProductFound(BuildContext context, Product product) {
    final price = Money.fromMinor(product.salePriceMinor)!.format('MGA');
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(product.name),
        content: Text('Code interne : ${product.internalCode}\nPrix : $price'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  void _showUnknownBarcode(BuildContext context, String rawValue) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Code-barre inconnu'),
        content: Text(
          'Aucun produit ne correspond à : $rawValue\n\nVous pourrez l\'associer depuis la fiche produit.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _buildBody(BuildContext context, ProductsListState state) {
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
                  ref.read(productsListControllerProvider.notifier).load(),
              child: const Text('Réessayer'),
            ),
          ],
        ),
      );
    }

    if (state.products.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.inventory_2_outlined, size: 64),
            const SizedBox(height: 16),
            const Text(
              'Aucun produit',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 8),
            Text(
              state.query.isNotEmpty
                  ? 'Aucun résultat pour "${state.query}"'
                  : state.selectedCategoryId != null
                  ? 'Aucun produit dans cette catégorie.'
                  : 'Commencez par ajouter un produit.',
              textAlign: TextAlign.center,
            ),
            if (state.query.isNotEmpty || state.selectedCategoryId != null) ...[
              const SizedBox(height: 16),
              FilledButton.tonal(
                onPressed: () {
                  _searchController.clear();
                  ref
                      .read(productsListControllerProvider.notifier)
                      .setQuery('');
                  ref
                      .read(productsListControllerProvider.notifier)
                      .setCategory(null);
                },
                child: const Text('Réinitialiser les filtres'),
              ),
            ],
          ],
        ),
      );
    }

    return ListView.builder(
      itemCount: state.products.length,
      itemBuilder: (context, index) {
        final product = state.products[index];
        return ProductListTile(
          product: product,
          onTap: () {
            if (widget.pickerMode) {
              Navigator.of(context).pop(product);
            } else {
              _openForm(context, product: product);
            }
          },
        );
      },
    );
  }
}

class ProductListTile extends StatelessWidget {
  const ProductListTile({super.key, required this.product, this.onTap});

  final Product product;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final price = Money.fromMinor(product.salePriceMinor)!.format('MGA');
    return ListTile(
      title: Text(product.name),
      subtitle: Text('${product.internalCode} • ${product.unit}'),
      trailing: Text(
        price,
        style: Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontWeight: FontWeight.w600),
      ),
      onTap: onTap,
    );
  }
}
