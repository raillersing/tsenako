import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../app/providers.dart';
import '../../../core/app_strings.dart';
import '../../../core/money.dart';
import '../../../core/result.dart';
import '../../../database/app_database.dart';
import '../../catalog/presentation/barcode_scanner_screen.dart';
import '../../catalog/presentation/products_list_controller.dart';
import '../../catalog/presentation/products_list_screen.dart';
import '../../sync/data/register_sync_service.dart';
import '../data/sale_repository.dart';
import '../domain/cart_model.dart';
import 'payment_dialog.dart';

/// Écran de vente / caisse avec panier.
class SalesScreen extends ConsumerStatefulWidget {
  const SalesScreen({super.key});

  @override
  ConsumerState<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends ConsumerState<SalesScreen> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cartState = ref.watch(cartControllerProvider);
    final productsState = ref.watch(productsListControllerProvider);

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.sellScreenTitle)),
      body: Column(
        children: [
          _ScanSearchBar(
            controller: _searchController,
            onChanged: (query) => ref
                .read(productsListControllerProvider.notifier)
                .setQuery(query),
            onScan: () => _openScanner(context, ref),
          ),
          Expanded(
            child: Column(
              children: [
                if (cartState.isEmpty && productsState.products.isNotEmpty)
                  const _EmptyCartHint(),
                Expanded(
                  child: _ProductGrid(
                    state: productsState,
                    cartState: cartState,
                    onProductTap: (product) =>
                        _addProductToCart(context, ref, product),
                    onBrowseAll: () => _openCatalog(context, ref),
                    onScan: () => _openScanner(context, ref),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: cartState.isEmpty
          ? null
          : _CartSummary(
              totalMinor: cartState.totalMinor,
              itemCount: cartState.lines.length,
              onPayPressed: () => _showPaymentDialog(context, ref, cartState),
              onOpenCart: () => _showCartSheet(context, ref),
            ),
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

    // Produit au poids / volume : le vendeur pèse d'abord (0,05 à 1 kg
    // typiquement), on ne jette pas 1 unité entière dans le panier.
    if (product.quantityScale >= 1000) {
      if (!context.mounted) return;
      final scaled = await _promptMeasuredQuantity(
        context,
        product,
        initialScaled: null,
      );
      if (scaled == null || !context.mounted) return;
      final result = controller.addProduct(
        product,
        quantityScaled: scaled,
        stockScaled: stock,
      );
      if (result.error == CartError.outOfStock) {
        _showMessage(context, AppStrings.cartOutOfStock);
      }
      return;
    }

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

  /// Feuille d'édition du panier : lignes avec steppers, ouverture pouce-first.
  Future<void> _showCartSheet(BuildContext context, WidgetRef ref) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(sheetContext).size.height * 0.7,
          ),
          child: Consumer(
            builder: (context, sheetRef, _) {
              final cart = sheetRef.watch(cartControllerProvider);
              if (cart.isEmpty) {
                // Panier vidé depuis la feuille : on la referme automatiquement.
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (sheetContext.mounted) Navigator.of(sheetContext).pop();
                });
              }
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        Text(
                          'Panier • ${cart.lines.length}',
                          style: GoogleFonts.fraunces(
                            fontWeight: FontWeight.w900,
                            fontSize: 20,
                          ),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: () => sheetRef
                              .read(cartControllerProvider.notifier)
                              .clear(),
                          child: const Text('Vider'),
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      padding: const EdgeInsets.only(top: 4),
                      itemCount: cart.lines.length,
                      itemBuilder: (context, index) =>
                          _CartLineTile(line: cart.lines[index], index: index),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                    child: Row(
                      children: [
                        Text(
                          'À payer',
                          style: Theme.of(sheetContext).textTheme.titleMedium,
                        ),
                        const Spacer(),
                        Text(
                          Money.fromMinor(cart.totalMinor)!.format('MGA'),
                          style: _priceStyle(size: 24),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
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

    bool syncConfigured = false;
    bool canSellOnline = true;
    bool canSellOffline = false;
    bool revokedOrPending = false;
    try {
      final syncStatus = await ref.read(registerSyncServiceProvider).getStatus();
      syncConfigured = syncStatus.configured;
      canSellOnline = syncStatus.canSellOnline;
      canSellOffline = syncStatus.canSellOffline;
      revokedOrPending = syncStatus.revoked || syncStatus.pendingRevocation;
    } catch (_) {
      syncConfigured = false;
    }
    if (!context.mounted) return;

    final saleRepository = ref.read(saleRepositoryProvider);
    final AppResult<String, SaleError> createResult;
    if (syncConfigured) {
      if (revokedOrPending || (!canSellOnline && !canSellOffline)) {
        _showMessage(context, AppStrings.cartOfflineNotAuthorized);
        return;
      }
      final enforceOffline = !canSellOnline && canSellOffline;
      final durableResult = await saleRepository.createDurableSale(
        storeId: store.id,
        lines: cartState.lines,
        payment: result,
        soldOffline: enforceOffline,
        enforceOfflineQuota: enforceOffline,
      );
      createResult = durableResult.when(
        success: (o) => Success(o.saleId),
        failure: (e) => Failure(e),
      );
    } else {
      createResult = await saleRepository.createSaleFromCart(
        storeId: store.id,
        lines: cartState.lines,
        payment: result,
      );
    }

    if (!context.mounted) return;

    createResult.when(
      success: (_) {
        final message = syncConfigured
            ? AppStrings.paymentSuccessLocalPending
            : AppStrings.paymentSuccess;
        _showMessage(context, message);
        ref.read(cartControllerProvider.notifier).clear();
        if (syncConfigured) {
          // Synchronisation automatique en arrière-plan sans erreur non gérée.
          ref
              .read(registerSyncServiceProvider)
              .syncNow()
              .catchError((_) => const SyncCycleReport(online: false));
        }
      },
      failure: (error) {
        final message = switch (error) {
          SaleError.emptyCart => 'Le panier est vide.',
          SaleError.noCashAccount => 'Aucun compte de caisse.',
          SaleError.insufficientStock =>
            'Article indisponible : stock insuffisant pour finaliser.',
          SaleError.offlineQuotaExhausted =>
            AppStrings.cartOfflineQuotaExhausted,
          SaleError.offlineNotAuthorized => AppStrings.cartOfflineNotAuthorized,
          SaleError.offlineAuthorizationExpired =>
            AppStrings.cartOfflineAuthExpired,
          SaleError.forbiddenRole =>
            'Droits insuffisants pour exécuter cette opération.',
          SaleError.saleNotFound => 'Vente introuvable.',
          SaleError.exceedsSoldQuantity =>
            'Quantité supérieure à la vente d\'origine.',
          SaleError.reasonRequired => 'Un motif est requis.',
          SaleError.duplicateOperation => 'Vente déjà enregistrée.',
          SaleError.databaseError =>
            'Erreur lors de l\'enregistrement de la vente.',
        };
        _showMessage(context, message);
      },
    );
  }
}

/// Feuille de saisie du poids / volume d'un produit mesuré.
/// Renvoie la quantité en unités internes, ou null si annulée.
/// Le stock est vérifié dans la feuille : l'erreur s'affiche sur place
/// au lieu de disparaître derrière un snackbar.
Future<int?> _promptMeasuredQuantity(
  BuildContext context,
  Product product, {
  required int? initialScaled,
}) {
  final unit = product.unit.trim().isEmpty ? 'u' : product.unit;
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => _MeasuredQuantitySheet(
      product: product,
      unit: unit,
      initialScaled: initialScaled,
    ),
  );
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

  /// Saisie exacte du poids / volume d'une ligne déjà au panier.
  Future<void> _editLineQuantity(
    BuildContext context,
    WidgetRef ref,
    Product product,
  ) async {
    final scaled = await _promptMeasuredQuantity(
      context,
      product,
      initialScaled: line.quantityScaled,
    );
    if (scaled == null || !context.mounted) return;
    final stockResult = await ref
        .read(stockRepositoryProvider)
        .getAvailableQuantity(product.id);
    final stock = stockResult.value ?? 0;
    final result = ref
        .read(cartControllerProvider.notifier)
        .setQuantity(index, scaled, stockScaled: stock);
    if (context.mounted && result.error == CartError.outOfStock) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(AppStrings.cartOutOfStock)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unitPrice = Money.fromMinor(line.unitPriceMinor)!.format('MGA');
    final lineTotal = Money.fromMinor(line.lineTotalMinor)!.format('MGA');
    final product = line.product;
    final scale = product.quantityScale;
    final quantity = line.quantityScaled / scale;
    final quantityDisplay = quantity.toStringAsFixed(
      quantity.truncateToDouble() == quantity ? 0 : 2,
    );
    // Produit au poids / volume : pas de 0,05 (50 unités internes) et
    // quantité tapable — un client achète 0,05 à 1 kg, pas des kilos entiers.
    final isMeasured = scale >= 1000;
    final stepScaled = isMeasured ? scale ~/ 20 : null;
    final stepLabel = isMeasured ? '0,05 ${product.unit}' : 'une unité';

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$unitPrice / ${product.unit}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            _CartStepper(
              icon: Icons.remove,
              tooltip: 'Retirer $stepLabel',
              onPressed: () => ref
                  .read(cartControllerProvider.notifier)
                  .decrementLine(index, stepScaled: stepScaled),
            ),
            SizedBox(
              width: 48,
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: isMeasured
                    ? () => _editLineQuantity(context, ref, product)
                    : null,
                child: Text(
                  quantityDisplay,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    decoration: isMeasured ? TextDecoration.underline : null,
                    decorationColor: Theme.of(context)
                        .colorScheme
                        .outlineVariant,
                  ),
                ),
              ),
            ),
            _CartStepper(
              icon: Icons.add,
              solid: true,
              tooltip: 'Ajouter $stepLabel',
              onPressed: () async {
                final stockResult = await ref
                    .read(stockRepositoryProvider)
                    .getAvailableQuantity(product.id);
                final stock = stockResult.value ?? 0;
                final result = ref
                    .read(cartControllerProvider.notifier)
                    .incrementLine(
                      index,
                      stepScaled: stepScaled,
                      stockScaled: stock,
                    );
                if (context.mounted && result.error == CartError.outOfStock) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(AppStrings.cartOutOfStock)),
                  );
                }
              },
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 92,
              child: Text(
                lineTotal,
                textAlign: TextAlign.end,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            SizedBox(
              width: 44,
              child: IconButton(
                icon: const Icon(Icons.delete_outline),
                tooltip: 'Retirer du panier',
                onPressed: () =>
                    ref.read(cartControllerProvider.notifier).removeLine(index),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Feuille de saisie du poids / volume pour un produit mesuré (scale ≥ 1000).
/// Clavier numérique, raccourcis usuels du commerce de détail
/// (50 g → 1 kg), prix total recalculé en direct, stock vérifié sur place.
class _MeasuredQuantitySheet extends ConsumerStatefulWidget {
  const _MeasuredQuantitySheet({
    required this.product,
    required this.unit,
    required this.initialScaled,
  });

  final Product product;
  final String unit;

  /// Quantité pré-remplie en unités internes (édition d'une ligne panier),
  /// ou null pour une première saisie.
  final int? initialScaled;

  @override
  ConsumerState<_MeasuredQuantitySheet> createState() =>
      _MeasuredQuantitySheetState();
}

class _MeasuredQuantitySheetState
    extends ConsumerState<_MeasuredQuantitySheet> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialScaled == null
        ? ''
        : _formatQuantity(widget.initialScaled! / widget.product.quantityScale),
  );
  String? _error;
  int? _stockScaled;

  @override
  void initState() {
    super.initState();
    Future(() async {
      final result = await ref
          .read(stockRepositoryProvider)
          .getAvailableQuantity(widget.product.id);
      if (mounted) setState(() => _stockScaled = result.value ?? 0);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Affichage à la française : virgule décimale.
  static String _formatQuantity(double quantity) {
    final text = quantity.toStringAsFixed(
      quantity.truncateToDouble() == quantity ? 0 : 3,
    );
    return text.replaceAll('.', ',');
  }

  int get _scaled {
    final raw = _controller.text.replaceAll(',', '.').trim();
    final value = double.tryParse(raw);
    if (value == null || value <= 0) return 0;
    return (value * widget.product.quantityScale).round();
  }

  /// Libellés des raccourcis selon l'unité : grammes pour le kg,
  /// millilitres pour le litre, sinon la fraction brute.
  List<(String, double)> get _quickAmounts {
    switch (widget.unit.toLowerCase()) {
      case 'kg':
        return const [
          ('50 g', 0.05),
          ('100 g', 0.1),
          ('250 g', 0.25),
          ('500 g', 0.5),
          ('1 kg', 1),
        ];
      case 'l':
        return const [
          ('50 mL', 0.05),
          ('100 mL', 0.1),
          ('250 mL', 0.25),
          ('500 mL', 0.5),
          ('1 L', 1),
        ];
      default:
        return [
          ('0,05 ${widget.unit}', 0.05),
          ('0,1 ${widget.unit}', 0.1),
          ('0,25 ${widget.unit}', 0.25),
          ('0,5 ${widget.unit}', 0.5),
          ('1 ${widget.unit}', 1),
        ];
    }
  }

  void _applyQuickAmount(double amount) {
    setState(() {
      _error = null;
      _controller.text = _formatQuantity(amount);
    });
  }

  Future<void> _submit() async {
    final scaled = _scaled;
    if (scaled <= 0) {
      setState(() => _error = 'Entrez une quantité, ex : 0,25');
      return;
    }
    final stock = _stockScaled ?? 0;
    if (scaled > stock) {
      setState(
        () => _error =
            'Stock insuffisant (disponible : '
            '${_formatQuantity(stock / widget.product.quantityScale)} ${widget.unit})',
      );
      return;
    }
    Navigator.of(context).pop(scaled);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final scaled = _scaled;
    final totalMinor = scaled <= 0
        ? null
        : (scaled * widget.product.salePriceMinor) ~/
              widget.product.quantityScale;
    final stockText = _stockScaled == null
        ? ''
        : 'Disponible : ${_formatQuantity(_stockScaled! / widget.product.quantityScale)} ${widget.unit}';

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 4,
          bottom: MediaQuery.of(context).viewInsets.bottom + 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.product.name,
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 2),
            Text(
              'Quantité vendue en ${widget.unit} • $stockText',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              autofocus: widget.initialScaled == null,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                // Chiffres et un seul séparateur (virgule ou point).
                TextInputFormatter.withFunction((oldValue, newValue) {
                  final text = newValue.text.replaceAll(',', '.');
                  final parts = text.split('.');
                  if (parts.length > 2) return oldValue;
                  if (parts.length == 2 && parts[1].length > 3) {
                    return oldValue;
                  }
                  if (text.isNotEmpty &&
                      double.tryParse(text) == null &&
                      text != '.') {
                    return oldValue;
                  }
                  return newValue;
                }),
              ],
              decoration: InputDecoration(
                labelText: 'Quantité en ${widget.unit}',
                hintText: 'Ex : 0,25',
                suffixText: widget.unit,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onChanged: (_) => setState(() => _error = null),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _quickAmounts
                  .map(
                    (amount) => ActionChip(
                      label: Text(amount.$1),
                      onPressed: () => _applyQuickAmount(amount.$2),
                    ),
                  )
                  .toList(),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: scheme.error)),
            ],
            const SizedBox(height: 14),
            if (totalMinor != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  'Total : ${Money.fromMinor(totalMinor)!.format('MGA')}',
                  style: _priceStyle(size: 20),
                ),
              ),
            FilledButton(
              onPressed: _submit,
              style: FilledButton.styleFrom(
                backgroundColor: _ink(context),
                foregroundColor: scheme.surface,
                padding: const EdgeInsets.all(14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: const Text('Ajouter au panier'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Stepper de panier façon prototype : chip circulaire 44dp, bord encre
/// pour « − », encre pleine pour « + ». Cible tactile conforme.
class _CartStepper extends StatelessWidget {
  const _CartStepper({
    required this.icon,
    required this.tooltip,
    this.solid = false,
    this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final bool solid;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = _ink(context);
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      padding: const EdgeInsets.all(2),
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      icon: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: solid ? ink : scheme.surface,
          border: solid ? null : Border.all(color: scheme.outlineVariant),
        ),
        child: Icon(
          icon,
          size: 20,
          color: solid ? scheme.surface : scheme.onSurface,
        ),
      ),
    );
  }
}

/// Encre du design system : noir bleuté en mode clair, blanc en mode sombre.
Color _ink(BuildContext context) =>
    Theme.of(context).brightness == Brightness.light
    ? const Color(0xFF0A0F1E)
    : Theme.of(context).colorScheme.onSurface;

/// Prix « éditorial » du prototype : Fraunces extra-gras, chiffres tabulaires.
TextStyle _priceStyle({double size = 15}) => GoogleFonts.fraunces(
  fontWeight: FontWeight.w900,
  fontSize: size,
  fontFeatures: const [FontFeature.tabularFigures()],
);

/// Barre de scan du prototype : bordure encre 1.5px + ombre pleine 4px,
/// pastille scanner encre à l'intérieur, focus d'accueil permanent.
class _ScanSearchBar extends StatelessWidget {
  const _ScanSearchBar({
    required this.controller,
    required this.onChanged,
    required this.onScan,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = _ink(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Container(
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: ink, width: 1.5),
          boxShadow: [
            BoxShadow(color: ink, offset: const Offset(0, 4), blurRadius: 0),
          ],
        ),
        padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
        child: Row(
          children: [
            Icon(Icons.my_location, size: 18, color: scheme.onSurfaceVariant),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: controller,
                onChanged: onChanged,
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  isDense: true,
                  hintText: 'Rechercher un produit…',
                ),
              ),
            ),
            const SizedBox(width: 8),
            Semantics(
              button: true,
              label: 'Scanner un code-barre',
              child: Material(
                color: ink,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: onScan,
                  child: SizedBox.square(
                    dimension: 44,
                    child: Icon(
                      Icons.qr_code_scanner,
                      size: 20,
                      color: scheme.surface,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Grille 2 colonnes tap-to-add, avec états chargement / erreur / vide.
class _ProductGrid extends StatelessWidget {
  const _ProductGrid({
    required this.state,
    required this.cartState,
    required this.onProductTap,
    required this.onBrowseAll,
    required this.onScan,
  });

  final ProductsListState state;
  final CartState cartState;
  final ValueChanged<Product> onProductTap;
  final VoidCallback onBrowseAll;
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    if (state.loading && state.products.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state.error != null && state.products.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_outlined, size: 40),
              const SizedBox(height: 12),
              Text(state.error!),
              const SizedBox(height: 12),
              FilledButton.tonal(
                onPressed: onBrowseAll,
                child: const Text('Réessayer'),
              ),
            ],
          ),
        ),
      );
    }
    if (state.products.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                state.query.isEmpty
                    ? Icons.storefront_outlined
                    : Icons.search_off,
                size: 48,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 12),
              Text(
                state.query.isEmpty
                    ? 'Aucun produit au catalogue.\nCréez vos produits depuis le catalogue.'
                    : 'Aucun produit ne correspond à « ${state.query} ».',
                textAlign: TextAlign.center,
              ),
              if (state.query.isEmpty) ...[
                const SizedBox(height: 16),
                FilledButton.tonal(
                  onPressed: onScan,
                  child: const Text('Scanner un code-barre'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: onBrowseAll,
                  icon: const Icon(Icons.inventory_2_outlined),
                  label: const Text('Ouvrir le catalogue'),
                ),
              ],
            ],
          ),
        ),
      );
    }

    final showBrowseAll =
        state.query.isEmpty && state.selectedCategoryId == null;
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 200,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.92,
      ),
      itemCount: state.products.length + (showBrowseAll ? 1 : 0),
      itemBuilder: (context, index) {
        if (showBrowseAll && index == state.products.length) {
          return _BrowseAllCard(onTap: onBrowseAll);
        }
        final product = state.products[index];
        final quantityInCart = cartState.lines
            .firstWhere(
              (l) => l.product.id == product.id,
              orElse: () => CartLine(product: product, quantityScaled: 0),
            )
            .quantityScaled;
        return _ProductQuickCard(
          product: product,
          quantityInCartScaled: quantityInCart,
          onTap: () => onProductTap(product),
        );
      },
    );
  }
}

/// Carte produit rapide, langage « editorial bento » du prototype :
/// slot image sur fond lime, nom gras, prix en Fraunces 900, badge pill.
class _ProductQuickCard extends StatelessWidget {
  const _ProductQuickCard({
    required this.product,
    required this.quantityInCartScaled,
    required this.onTap,
  });

  final Product product;
  final int quantityInCartScaled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final price = Money.fromMinor(product.salePriceMinor)!.format('MGA');
    final quantityInCart = quantityInCartScaled / product.quantityScale;
    final badge = quantityInCartScaled > 0
        ? quantityInCart.toStringAsFixed(
            quantityInCart.truncateToDouble() == quantityInCart ? 0 : 2,
          )
        : null;

    return Semantics(
      button: true,
      label:
          '${product.name}, $price${badge != null ? ', $badge au panier' : ''}',
      child: Material(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _ProductThumb(product: product, badge: badge),
                ),
                const SizedBox(height: 8),
                Text(
                  product.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w700, height: 1.15),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        price,
                        style: _priceStyle(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.add_circle,
                      size: 18,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Slot image d'une carte : photo locale si elle existe, sinon tuile lime
/// avec la première lettre du produit (comme le prototype).
class _ProductThumb extends StatelessWidget {
  const _ProductThumb({required this.product, this.badge});

  final Product product;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final path = product.imageUrl;
    final badgeLetter = product.name.isNotEmpty
        ? product.name.substring(0, 1).toUpperCase()
        : '?';

    Widget placeholder = Center(
      child: Text(
        badgeLetter,
        style: GoogleFonts.fraunces(
          fontWeight: FontWeight.w900,
          fontSize: 26,
          color: const Color(0xFF0B6B4D),
        ),
      ),
    );

    final Widget thumb;
    if (path == null || path.isEmpty) {
      thumb = placeholder;
    } else {
      thumb = Image.file(
        File(path),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => placeholder,
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: ColoredBox(color: const Color(0xFFEAF7EF), child: thumb),
        ),
        if (badge != null)
          Positioned(
            top: 6,
            right: 6,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: scheme.primary,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                badge!,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: scheme.onPrimary,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Dernière tuile de la grille : accès au catalogue complet.
class _BrowseAllCard extends StatelessWidget {
  const _BrowseAllCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      color: Theme.of(context).colorScheme.surfaceContainerLowest,
      child: InkWell(
        onTap: onTap,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.category_outlined,
                size: 32,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 8),
              Text(
                'Tout le\ncatalogue',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CartSummary extends StatelessWidget {
  const _CartSummary({
    required this.totalMinor,
    required this.itemCount,
    required this.onPayPressed,
    required this.onOpenCart,
  });

  final int totalMinor;
  final int itemCount;
  final VoidCallback onPayPressed;
  final VoidCallback onOpenCart;

  @override
  Widget build(BuildContext context) {
    final total = Money.fromMinor(totalMinor)!.format('MGA');
    final scheme = Theme.of(context).colorScheme;
    final ink = _ink(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Material(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: onOpenCart,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  padding: const EdgeInsets.symmetric(
                    vertical: 10,
                    horizontal: 14,
                  ),
                  child: Row(
                    children: [
                      Text(
                        '$itemCount ${itemCount > 1 ? 'articles' : 'article'}',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.keyboard_arrow_up,
                        size: 20,
                        color: scheme.primary,
                      ),
                      const Spacer(),
                      Text(
                        AppStrings.cartTotalLabel,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(width: 8),
                      Text(total, style: _priceStyle(size: 22)),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 56,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: ink,
                  foregroundColor: scheme.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: onPayPressed,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(AppStrings.cartPayButton),
                    const SizedBox(width: 6),
                    const Icon(Icons.arrow_forward, size: 18),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// État vide du panier, boîte en pointillés du prototype.
class _EmptyCartHint extends StatelessWidget {
  const _EmptyCartHint();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
        child: Text(
          'Panier vide — tape un produit',
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ),
    );
  }
}
