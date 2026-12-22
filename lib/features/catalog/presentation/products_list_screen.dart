import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/theme/tokens.dart';
import '../../../app/widgets/tsenako_widgets.dart';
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
    final isDark = Theme.of(context).brightness == Brightness.dark;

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
        backgroundColor: TColors.mango,
        foregroundColor: Colors.white,
        tooltip: 'Ajouter un produit',
        child: const Icon(Icons.add_rounded),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              TSpace.screenPadding,
              TSpace.sm,
              TSpace.screenPadding,
              TSpace.sm,
            ),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Rechercher un produit',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear_rounded),
                        onPressed: () {
                          _searchController.clear();
                          ref
                              .read(productsListControllerProvider.notifier)
                              .setQuery('');
                        },
                      )
                    : null,
              ),
              onChanged: (value) => ref
                  .read(productsListControllerProvider.notifier)
                  .setQuery(value),
            ),
          ),
          SizedBox(
            height: 46,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(
                horizontal: TSpace.screenPadding,
              ),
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
          const SizedBox(height: 4),
          Expanded(child: _buildBody(context, state, isDark)),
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
    final price = formatMoneyAr(product.salePriceMinor);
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

  Widget _buildBody(
    BuildContext context,
    ProductsListState state,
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
            ref.read(productsListControllerProvider.notifier).load(),
      );
    }

    if (state.products.isEmpty) {
      final hasFilter =
          state.query.isNotEmpty || state.selectedCategoryId != null;
      return EmptyState(
        icon: hasFilter ? Icons.search_off_rounded : Icons.inventory_2_rounded,
        title: 'Aucun produit',
        message: state.query.isNotEmpty
            ? 'Aucun résultat pour "${state.query}"'
            : state.selectedCategoryId != null
            ? 'Aucun produit dans cette catégorie.'
            : 'Commencez par ajouter un produit.',
        actionLabel: hasFilter ? 'Réinitialiser les filtres' : null,
        onAction: hasFilter
            ? () {
                _searchController.clear();
                ref.read(productsListControllerProvider.notifier).setQuery('');
                ref
                    .read(productsListControllerProvider.notifier)
                    .setCategory(null);
              }
            : null,
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(
        TSpace.screenPadding,
        TSpace.sm,
        TSpace.screenPadding,
        96,
      ),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? TColors.nightCard : TColors.paper;
    final line = isDark ? TColors.nightLine : TColors.line;
    final ink = isDark ? TColors.nightInk : TColors.ink;
    final inkSoft = isDark ? TColors.nightInkSoft : TColors.inkSoft;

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
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: isDark ? TColors.nightSand : TColors.sand,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Center(
                    child: Text(
                      productMonogram(product.name),
                      style: TextStyle(
                        fontFamily: TFonts.display,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: isDark ? TColors.lime : TColors.green900,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        product.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${product.internalCode} • ${product.unit}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, color: inkSoft),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                MoneyText(
                  product.salePriceMinor,
                  size: 16,
                  color: ink,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
