import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/app_strings.dart';
import '../../../core/money.dart';
import '../../../database/app_database.dart';
import '../../catalog/presentation/barcode_scanner_screen.dart';
import '../../catalog/presentation/products_list_screen.dart';
import '../data/sale_repository.dart';
import '../domain/cart_model.dart';
import 'payment_dialog.dart';

/// Écran de vente / caisse avec panier.
class SalesScreen extends ConsumerWidget {
  const SalesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cartState = ref.watch(cartControllerProvider);

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.sellScreenTitle)),
      body: _buildBody(context, ref, cartState),
      floatingActionButton: FloatingActionButton(
        heroTag: 'sales_scan_fab',
        onPressed: () => _openScanner(context, ref),
        tooltip: AppStrings.cartScanProduct,
        child: const Icon(Icons.qr_code_scanner),
      ),
      bottomNavigationBar: cartState.isEmpty
          ? null
          : _CartSummary(
              totalMinor: cartState.totalMinor,
              onPayPressed: () => _showPaymentDialog(context, ref, cartState),
            ),
    );
  }

  Widget _buildBody(BuildContext context, WidgetRef ref, CartState cartState) {
    if (cartState.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.shopping_cart_outlined,
                size: 64,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text(
                AppStrings.cartEmptyTitle,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(AppStrings.cartEmptySubtitle, textAlign: TextAlign.center),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: () => _openCatalog(context, ref),
                icon: const Icon(Icons.inventory_2_outlined),
                label: const Text(AppStrings.cartAddProduct),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      itemCount: cartState.lines.length,
      itemBuilder: (context, index) {
        final line = cartState.lines[index];
        return _CartLineTile(line: line, index: index);
      },
    );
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
        if (product != null && !product.archived) {
          await _addProductToCart(context, ref, product);
        } else {
          _showMessage(context, AppStrings.cartProductNotFound);
        }
      case ScanUnknownBarcode(:final rawValue):
        _showMessage(context, '${AppStrings.cartUnknownBarcode}\n$rawValue');
      case ScanInvalidBarcode(:final rawValue):
        _showMessage(
          context,
          rawValue.isEmpty
              ? 'Code-barre invalide ou non standard.'
              : 'Code-barre invalide : $rawValue',
        );
    }
  }

  Future<void> _addProductToCart(
    BuildContext context,
    WidgetRef ref,
    Product product,
  ) async {
    final controller = ref.read(cartControllerProvider.notifier);
    final stockResult = await ref
        .read(stockRepositoryProvider)
        .getAvailableQuantity(product.id);
    final stock = stockResult.value ?? 0;
    final result = controller.addProduct(product, stockScaled: stock);
    if (context.mounted && result.error == CartError.outOfStock) {
      _showMessage(context, AppStrings.cartOutOfStock);
    }
  }

  Future<void> _openCatalog(BuildContext context, WidgetRef ref) async {
    final product = await Navigator.of(context).push<Product>(
      MaterialPageRoute(builder: (_) => const _ProductPickerScreen()),
    );
    if (product != null && context.mounted) {
      await _addProductToCart(context, ref, product);
    }
  }

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _showPaymentDialog(
    BuildContext context,
    WidgetRef ref,
    CartState cartState,
  ) async {
    final accounts = await ref
        .read(settingsRepositoryProvider)
        .getCashAccounts();
    if (!context.mounted) return;

    if (accounts.isEmpty) {
      _showMessage(context, 'Aucun compte de caisse configuré.');
      return;
    }

    final result = await showDialog<PaymentResult>(
      context: context,
      builder: (context) => PaymentDialog(
        totalMinor: cartState.totalMinor,
        cashAccounts: accounts,
      ),
    );

    if (result == null || !context.mounted) return;

    Store? store;
    try {
      store = await ref.read(currentStoreProvider.future);
    } on Exception catch (_) {
      store = null;
    }
    if (!context.mounted) return;
    if (store == null) {
      _showMessage(context, 'Magasin non configuré.');
      return;
    }

    final createResult = await ref
        .read(saleRepositoryProvider)
        .createSaleFromCart(
          storeId: store.id,
          lines: cartState.lines,
          payment: result,
        );

    if (!context.mounted) return;

    createResult.when(
      success: (_) {
        _showMessage(context, AppStrings.paymentSuccess);
        ref.read(cartControllerProvider.notifier).clear();
      },
      failure: (error) {
        final message = switch (error) {
          SaleError.emptyCart => 'Le panier est vide.',
          SaleError.noCashAccount => 'Aucun compte de caisse.',
          SaleError.insufficientStock => 'Stock insuffisant pour finaliser.',
          SaleError.duplicateOperation => 'Vente déjà enregistrée.',
          SaleError.databaseError =>
            'Erreur lors de l\'enregistrement de la vente.',
        };
        _showMessage(context, message);
      },
    );
  }
}

class _ProductPickerScreen extends StatelessWidget {
  const _ProductPickerScreen();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text(AppStrings.cartAddProduct)),
    body: const ProductsListScreen(pickerMode: true),
  );
}

class _CartLineTile extends ConsumerWidget {
  const _CartLineTile({required this.line, required this.index});

  final CartLine line;
  final int index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unitPrice = Money.fromMinor(line.unitPriceMinor)!.format('MGA');
    final lineTotal = Money.fromMinor(line.lineTotalMinor)!.format('MGA');
    final product = line.product;
    final scale = product.quantityScale;
    final quantity = line.quantityScaled / scale;

    return ListTile(
      title: Text(product.name),
      subtitle: Text(
        '$unitPrice × ${quantity.toStringAsFixed(quantity.truncateToDouble() == quantity ? 0 : 2)} ${product.unit}',
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(Icons.remove_circle_outline),
            onPressed: () =>
                ref.read(cartControllerProvider.notifier).decrementLine(index),
          ),
          Text('${line.quantityScaled ~/ scale}'),
          IconButton(
            icon: const Icon(Icons.add_circle_outline),
            onPressed: () async {
              final stockResult = await ref
                  .read(stockRepositoryProvider)
                  .getAvailableQuantity(product.id);
              final stock = stockResult.value ?? 0;
              final result = ref
                  .read(cartControllerProvider.notifier)
                  .incrementLine(index, stockScaled: stock);
              if (context.mounted && result.error == CartError.outOfStock) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(AppStrings.cartOutOfStock)),
                );
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: () =>
                ref.read(cartControllerProvider.notifier).removeLine(index),
          ),
          SizedBox(
            width: 80,
            child: Text(
              lineTotal,
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _CartSummary extends StatelessWidget {
  const _CartSummary({required this.totalMinor, required this.onPayPressed});

  final int totalMinor;
  final VoidCallback onPayPressed;

  @override
  Widget build(BuildContext context) {
    final total = Money.fromMinor(totalMinor)!.format('MGA');
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  AppStrings.cartTotalLabel,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text(
                  total,
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 56,
              child: FilledButton(
                onPressed: onPayPressed,
                child: const Text(AppStrings.cartPayButton),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
