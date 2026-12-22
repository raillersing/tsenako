import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/theme/tokens.dart';
import '../../../app/widgets/tsenako_widgets.dart';
import '../../../core/app_strings.dart';
import '../../../core/result.dart';
import '../../../database/app_database.dart';
import '../../catalog/presentation/barcode_scanner_screen.dart';
import '../../catalog/presentation/products_list_controller.dart';
import '../../catalog/presentation/products_list_screen.dart';
import '../../sync/data/register_sync_service.dart';
import '../data/sale_repository.dart';
import '../domain/cart_model.dart';
import 'payment_dialog.dart';

/// Convertit le statut réel de synchronisation en état visuel 3 niveaux.
SyncBadgeState _toSyncBadgeState(LocalSyncStatus status) {
  if (!status.configured) return SyncBadgeState.standalone;
  if (status.pendingCount > 0 || !status.canSellOnline) {
    return SyncBadgeState.pendingOffline;
  }
  return SyncBadgeState.synced;
}

/// Calcule la quantité maximale vendable pour un produit en tenant compte
/// du stock disponible ET des `offlineQuotas` si la caisse est enrôlée hors ligne.
Future<int> _getEffectiveStockScaled(
  WidgetRef ref,
  String productId,
  LocalSyncStatus? syncStatus,
) async {
  final stockResult = await ref
      .read(stockRepositoryProvider)
      .getAvailableQuantity(productId);
  final stock = stockResult.value ?? 0;

  if (syncStatus != null &&
      syncStatus.configured &&
      !syncStatus.canSellOnline &&
      syncStatus.canSellOffline) {
    try {
      final quotaRemaining = await ref
          .read(registerSyncServiceProvider)
          .getRemainingOfflineQuotaScaled(productId);
      if (quotaRemaining != null) {
        return math.min(stock, quotaRemaining);
      }
    } catch (_) {
      // Conserve le stock physique si la table des quotas n'est pas lisible.
    }
  }
  return stock;
}

/// Formate une quantité mesurée (kg, L…) à la française sans zéros inutiles.
String _formatScaledStock(Product product, int stockScaled) {
  if (product.quantityScale >= 1000) {
    final qty = stockScaled / product.quantityScale;
    final formatted = qty
        .toStringAsFixed(qty.truncateToDouble() == qty ? 0 : 3)
        .replaceAll(RegExp(r'0+$'), '')
        .replaceAll(RegExp(r'\.$'), '')
        .replaceAll('.', ',');
    final unit = product.unit.trim().isEmpty ? 'u' : product.unit.trim();
    return '$formatted $unit';
  }
  return '$stockScaled';
}

String _stockLabel(Product product, int? stockScaled) {
  if (stockScaled == null) return 'En stock';
  if (stockScaled <= 0) return 'Épuisé';
  final formatted = _formatScaledStock(product, stockScaled);
  if (product.minStockScaled > 0 && stockScaled <= product.minStockScaled) {
    return 'Plus que $formatted';
  }
  return 'Stock : $formatted';
}

/// Écran de vente / caisse avec panier (Phase 4 : vitesse au comptoir).
class SalesScreen extends ConsumerStatefulWidget {
  const SalesScreen({super.key});

  @override
  ConsumerState<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends ConsumerState<SalesScreen> {
  final _searchController = TextEditingController();
  List<Category> _categories = const [];
  Map<String, int> _stockByProduct = const {};
  LocalSyncStatus? _syncStatus;
  String? _loadedStoreId;
  String _lastProductsSignature = '';
  bool _loadingMeta = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _syncMetadataIfNeeded(
    String? storeId,
    List<Product> products,
    LocalSyncStatus? syncStatus,
  ) {
    final sig =
        '${storeId ?? ''}|${syncStatus?.configured}|${syncStatus?.canSellOnline}|${syncStatus?.pendingCount}|${products.map((p) => p.id).join(',')}';
    if (sig == _lastProductsSignature || _loadingMeta) return;
    _lastProductsSignature = sig;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadMetadata(storeId, products, syncStatus);
    });
  }

  Future<void> _loadMetadata(
    String? storeId,
    List<Product> products,
    LocalSyncStatus? syncStatus,
  ) async {
    _loadingMeta = true;
    try {
      LocalSyncStatus? effectiveSync = syncStatus;
      if (effectiveSync == null) {
        try {
          effectiveSync = await ref
              .read(registerSyncServiceProvider)
              .getStatus();
        } catch (_) {
          effectiveSync = null;
        }
      }

      List<Category> categories = _categories;
      if (storeId != null && storeId.isNotEmpty && storeId != _loadedStoreId) {
        try {
          categories = await ref
              .read(categoryRepositoryProvider)
              .listActive(storeId);
          _loadedStoreId = storeId;
        } catch (_) {
          categories = const [];
        }
      }

      final stockMap = <String, int>{};
      final offlineQuotaActive =
          effectiveSync != null &&
          effectiveSync.configured &&
          !effectiveSync.canSellOnline &&
          effectiveSync.canSellOffline;
      for (final p in products) {
        try {
          final res = await ref
              .read(stockRepositoryProvider)
              .getAvailableQuantity(p.id);
          var avail = res.value ?? 0;
          if (offlineQuotaActive) {
            final quota = await ref
                .read(registerSyncServiceProvider)
                .getRemainingOfflineQuotaScaled(p.id);
            if (quota != null) {
              avail = math.min(avail, quota);
            }
          }
          stockMap[p.id] = avail;
        } catch (_) {
          stockMap[p.id] = 0;
        }
      }

      if (!mounted) return;
      setState(() {
        _syncStatus = effectiveSync;
        _categories = categories;
        _stockByProduct = stockMap;
      });
    } finally {
      _loadingMeta = false;
    }
  }

  Future<void> _refreshStockAndSync() async {
    _lastProductsSignature = '';
    ref.invalidate(syncStatusProvider);
    final store = ref.read(currentStoreProvider).valueOrNull;
    final products = ref.read(productsListControllerProvider).products;
    await _loadMetadata(store?.id, products, null);
  }

  @override
  Widget build(BuildContext context) {
    final cartState = ref.watch(cartControllerProvider);
    final productsState = ref.watch(productsListControllerProvider);
    final storeId = ref.watch(currentStoreProvider).valueOrNull?.id;
    final syncAsync = ref.watch(syncStatusProvider);
    final syncStatus = syncAsync.valueOrNull ?? _syncStatus;

    _syncMetadataIfNeeded(storeId, productsState.products, syncAsync.valueOrNull);

    final badgeState = syncStatus != null
        ? _toSyncBadgeState(syncStatus)
        : SyncBadgeState.standalone;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Column(
              children: [
                // En-tête compact : titre + pastille synchro réelle 3 états.
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    TSpace.screenPadding,
                    TSpace.sm,
                    TSpace.screenPadding,
                    TSpace.sm,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          AppStrings.sellScreenTitle,
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                      ),
                      const SizedBox(width: 8),
                      SyncStatusPill(
                        state: badgeState,
                        pendingCount: syncStatus?.pendingCount ?? 0,
                        compact: true,
                      ),
                    ],
                  ),
                ),

                // Ligne recherche + bouton scanner carré 56×56 mango.
                _ScanSearchBar(
                  controller: _searchController,
                  onChanged: (query) => ref
                      .read(productsListControllerProvider.notifier)
                      .setQuery(query),
                  onClear: () {
                    _searchController.clear();
                    ref
                        .read(productsListControllerProvider.notifier)
                        .setQuery('');
                  },
                  onScan: () => _openScanner(context, ref),
                ),

                // Chips catégories horizontales (réelles uniquement).
                if (_categories.isNotEmpty)
                  SizedBox(
                    height: 44,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(
                        horizontal: TSpace.screenPadding,
                      ),
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: const Text('Tout'),
                            selected: productsState.selectedCategoryId == null,
                            onSelected: (_) => ref
                                .read(productsListControllerProvider.notifier)
                                .setCategory(null),
                          ),
                        ),
                        ..._categories.map(
                          (cat) => Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(cat.name),
                              selected:
                                  productsState.selectedCategoryId == cat.id,
                              onSelected: (_) => ref
                                  .read(productsListControllerProvider.notifier)
                                  .setCategory(cat.id),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                if (_categories.isNotEmpty) const SizedBox(height: 4),

                // Bandeau discret de quota hors ligne actif.
                if (syncStatus != null &&
                    syncStatus.configured &&
                    !syncStatus.canSellOnline &&
                    syncStatus.canSellOffline)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      TSpace.screenPadding,
                      0,
                      TSpace.screenPadding,
                      8,
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: isDark ? TColors.nightSand : TColors.warnBg,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.offline_pin_rounded,
                            size: 16,
                            color: isDark ? TColors.mango : TColors.mangoDark,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Mode hors ligne : ventes limitées aux quotas attribués.',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? TColors.nightInk
                                    : TColors.mangoDark,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                // Grille produits 2 cols (<600 dp) / 3 cols (≥600 dp).
                Expanded(
                  child: _ProductGrid(
                    state: productsState,
                    cartState: cartState,
                    stockByProduct: _stockByProduct,
                    bottomPadding: cartState.isEmpty ? 24 : 112,
                    onProductTap: (product) =>
                        _addProductToCart(context, ref, product),
                    onBrowseAll: () => _openCatalog(context, ref),
                    onScan: () => _openScanner(context, ref),
                    onRetry: () =>
                        ref.read(productsListControllerProvider.notifier).load(),
                  ),
                ),
              ],
            ),

            // Barre panier flottante `green900` avec animation d'entrée.
            Positioned(
              left: TSpace.md,
              right: TSpace.md,
              bottom: TSpace.md,
              child: SafeArea(
                top: false,
                child: AnimatedSlide(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  offset: cartState.isEmpty
                      ? const Offset(0, 1.4)
                      : Offset.zero,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 180),
                    opacity: cartState.isEmpty ? 0 : 1,
                    child: cartState.isEmpty
                        ? const SizedBox.shrink()
                        : _FloatingCartBar(
                            totalMinor: cartState.totalMinor,
                            itemCount: cartState.lines.length,
                            onPayPressed: () =>
                                _showPaymentDialog(context, ref, cartState),
                            onOpenCart: () => _showCartSheet(context, ref),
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
    final syncStatus =
        ref.read(syncStatusProvider).valueOrNull ?? _syncStatus;
    final stock = await _getEffectiveStockScaled(ref, product.id, syncStatus);
    final offlineQuotaActive =
        syncStatus != null &&
        syncStatus.configured &&
        !syncStatus.canSellOnline &&
        syncStatus.canSellOffline;

    if (product.quantityScale >= 1000) {
      if (!context.mounted) return;
      final scaled = await _promptMeasuredQuantity(
        context,
        product,
        initialScaled: null,
        effectiveStockScaled: stock,
      );
      if (scaled == null || !context.mounted) return;
      final result = controller.addProduct(
        product,
        quantityScaled: scaled,
        stockScaled: stock,
      );
      if (result.error == CartError.outOfStock) {
        _showMessage(
          context,
          offlineQuotaActive
              ? AppStrings.cartOfflineQuotaExhausted
              : '${AppStrings.cartOutOfStock} (plus que ${_formatScaledStock(product, stock)})',
        );
      }
      return;
    }

    final result = controller.addProduct(product, stockScaled: stock);
    if (context.mounted && result.error == CartError.outOfStock) {
      _showMessage(
        context,
        offlineQuotaActive
            ? AppStrings.cartOfflineQuotaExhausted
            : '${AppStrings.cartOutOfStock} (plus que ${_formatScaledStock(product, stock)})',
      );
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

  /// Feuille d'édition du panier : steppers ≥ 44 dp, suppression, total tabular.
  Future<void> _showCartSheet(BuildContext context, WidgetRef ref) {
    final syncStatus =
        ref.read(syncStatusProvider).valueOrNull ?? _syncStatus;

    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(sheetContext).size.height * 0.78,
          ),
          child: Consumer(
            builder: (context, sheetRef, _) {
              final cart = sheetRef.watch(cartControllerProvider);
              final isDark = Theme.of(context).brightness == Brightness.dark;
              final ink = isDark ? TColors.nightInk : TColors.ink;
              final lineColor = isDark ? TColors.nightLine : TColors.line;

              if (cart.isEmpty) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (sheetContext.mounted) Navigator.of(sheetContext).pop();
                });
              }

              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      TSpace.screenPadding,
                      0,
                      TSpace.md,
                      TSpace.sm,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Panier • ${cart.lines.length}',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                        ),
                        TextButton(
                          onPressed: () => sheetRef
                              .read(cartControllerProvider.notifier)
                              .clear(),
                          style: TextButton.styleFrom(
                            foregroundColor: TColors.danger,
                          ),
                          child: const Text('Vider'),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: lineColor),
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: TSpace.sm),
                      itemCount: cart.lines.length,
                      itemBuilder: (context, index) => _CartLineTile(
                        line: cart.lines[index],
                        index: index,
                        syncStatus: syncStatus,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.fromLTRB(
                      TSpace.screenPadding,
                      12,
                      TSpace.screenPadding,
                      TSpace.md,
                    ),
                    decoration: BoxDecoration(
                      color: isDark ? TColors.nightCard : TColors.paper,
                      border: Border(top: BorderSide(color: lineColor)),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Text(
                              'À payer',
                              style: Theme.of(sheetContext)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            const Spacer(),
                            MoneyText(
                              cart.totalMinor,
                              size: 26,
                              color: ink,
                              useDisplayFont: true,
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: cart.isEmpty
                              ? null
                              : () {
                                  Navigator.of(sheetContext).pop();
                                  _showPaymentDialog(context, ref, cart);
                                },
                          style: FilledButton.styleFrom(
                            backgroundColor: TColors.mango,
                            foregroundColor: Colors.white,
                            minimumSize: const Size.fromHeight(56),
                            shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(TRadius.button),
                            ),
                          ),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                AppStrings.cartPayButton,
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              SizedBox(width: 6),
                              Icon(Icons.arrow_forward_rounded, size: 20),
                            ],
                          ),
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
        _refreshStockAndSync();
        if (syncConfigured) {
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
Future<int?> _promptMeasuredQuantity(
  BuildContext context,
  Product product, {
  required int? initialScaled,
  int? effectiveStockScaled,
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
      effectiveStockScaled: effectiveStockScaled,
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

class _ScanSearchBar extends StatelessWidget {
  const _ScanSearchBar({
    required this.controller,
    required this.onChanged,
    required this.onClear,
    required this.onScan,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? TColors.nightCard : TColors.paper;
    final line = isDark ? TColors.nightLine : TColors.line;
    final inkSoft = isDark ? TColors.nightInkSoft : TColors.inkSoft;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        TSpace.screenPadding,
        0,
        TSpace.screenPadding,
        8,
      ),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 56,
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(TRadius.input),
                border: Border.all(color: line),
              ),
              alignment: Alignment.center,
              child: TextField(
                controller: controller,
                onChanged: onChanged,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Rechercher un produit…',
                  prefixIcon: Icon(Icons.search_rounded, color: inkSoft),
                  suffixIcon: controller.text.isNotEmpty
                      ? IconButton(
                          tooltip: 'Effacer',
                          icon: Icon(Icons.close_rounded, color: inkSoft),
                          onPressed: onClear,
                        )
                      : null,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  contentPadding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Semantics(
            button: true,
            label: 'Scanner un code-barre',
            child: Material(
              color: TColors.mango,
              borderRadius: BorderRadius.circular(TRadius.input),
              child: InkWell(
                borderRadius: BorderRadius.circular(TRadius.input),
                onTap: onScan,
                child: const SizedBox(
                  width: 56,
                  height: 56,
                  child: Icon(
                    Icons.qr_code_scanner,
                    size: 26,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProductGrid extends StatelessWidget {
  const _ProductGrid({
    required this.state,
    required this.cartState,
    required this.stockByProduct,
    required this.bottomPadding,
    required this.onProductTap,
    required this.onBrowseAll,
    required this.onScan,
    required this.onRetry,
  });

  final ProductsListState state;
  final CartState cartState;
  final Map<String, int> stockByProduct;
  final double bottomPadding;
  final ValueChanged<Product> onProductTap;
  final VoidCallback onBrowseAll;
  final VoidCallback onScan;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (state.loading && state.products.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state.error != null && state.products.isEmpty) {
      return EmptyState(
        icon: Icons.cloud_off_rounded,
        title: 'Chargement impossible',
        message: state.error!,
        actionLabel: 'Réessayer',
        onAction: onRetry,
      );
    }
    if (state.products.isEmpty) {
      final hasFilter =
          state.query.isNotEmpty || state.selectedCategoryId != null;
      return EmptyState(
        icon: hasFilter ? Icons.search_off_rounded : Icons.storefront_rounded,
        title: hasFilter ? 'Aucun résultat' : 'Aucun produit',
        message: hasFilter
            ? 'Aucun produit ne correspond à cette recherche.'
            : 'Ajoutez vos produits depuis le catalogue ou scannez un code-barre.',
        actionLabel: hasFilter ? null : 'Scanner un code-barre',
        onAction: hasFilter ? null : onScan,
      );
    }

    final showBrowseAll =
        state.query.isEmpty && state.selectedCategoryId == null;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final extraHeight = math.max(0.0, textScale - 1.0) * 60.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 600 ? 3 : 2;
        final tileHeight = 142.0 + extraHeight;
        return GridView.builder(
          padding: EdgeInsets.fromLTRB(
            TSpace.screenPadding,
            4,
            TSpace.screenPadding,
            bottomPadding,
          ),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisSpacing: 8,
            crossAxisSpacing: 10,
            mainAxisExtent: tileHeight,
          ),
          itemCount: state.products.length + (showBrowseAll ? 1 : 0),
          itemBuilder: (context, index) {
            if (showBrowseAll && index == state.products.length) {
              return _BrowseAllCard(onTap: onBrowseAll);
            }
            final product = state.products[index];
            final quantityInCartScaled = cartState.lines
                .firstWhere(
                  (l) => l.product.id == product.id,
                  orElse: () => CartLine(product: product, quantityScaled: 0),
                )
                .quantityScaled;
            final isMeasured = product.quantityScale >= 1000;
            final qtyDouble = quantityInCartScaled / product.quantityScale;
            final cartQtyInt = isMeasured ? 0 : qtyDouble.round();
            final cartQtyLabel = (isMeasured && quantityInCartScaled > 0)
                ? qtyDouble.toStringAsFixed(
                    qtyDouble.truncateToDouble() == qtyDouble ? 0 : 2,
                  )
                : null;

            final availScaled = stockByProduct[product.id];
            final isOutOfStock = availScaled != null && availScaled <= 0;
            final isLowStock =
                availScaled != null &&
                availScaled > 0 &&
                product.minStockScaled > 0 &&
                availScaled <= product.minStockScaled;

            return ProductTile(
              name: product.name,
              priceMinor: product.salePriceMinor,
              stockLabel: _stockLabel(product, availScaled),
              isOutOfStock: isOutOfStock,
              isLowStock: isLowStock,
              isWeightUnit: isMeasured,
              imagePath: product.imageUrl,
              cartQuantity: cartQtyInt,
              cartQuantityLabel: cartQtyLabel,
              onTap: () {
                HapticFeedback.selectionClick();
                onProductTap(product);
              },
            );
          },
        );
      },
    );
  }
}

class _BrowseAllCard extends StatelessWidget {
  const _BrowseAllCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: isDark ? TColors.nightSand : TColors.sand,
      borderRadius: BorderRadius.circular(TRadius.card),
      child: InkWell(
        borderRadius: BorderRadius.circular(TRadius.card),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(TRadius.card),
            border: Border.all(
              color: isDark ? TColors.nightLine : TColors.line,
            ),
          ),
          padding: const EdgeInsets.all(TSpace.md),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: isDark ? TColors.nightCard : TColors.paper,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.category_rounded,
                  size: 24,
                  color: isDark ? TColors.lime : TColors.green900,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Tout le\ncatalogue',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: isDark ? TColors.nightInk : TColors.green900,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Barre panier flottante `green900` (rayon 24, bouton mango « Encaisser → »).
class _FloatingCartBar extends StatelessWidget {
  const _FloatingCartBar({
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
    final articleText =
        '$itemCount ${itemCount > 1 ? 'articles' : 'article'}';

    return Container(
      decoration: BoxDecoration(
        color: TColors.green900,
        borderRadius: BorderRadius.circular(TRadius.card),
        boxShadow: const [TShadow.floating],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(TRadius.card),
          onTap: onOpenCart,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            articleText,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.white70,
                            ),
                          ),
                          const SizedBox(width: 2),
                          const Icon(
                            Icons.keyboard_arrow_up_rounded,
                            size: 16,
                            color: Colors.white70,
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      MoneyText(
                        totalMinor,
                        size: 22,
                        color: Colors.white,
                        useDisplayFont: true,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton(
                  onPressed: onPayPressed,
                  style: FilledButton.styleFrom(
                    backgroundColor: TColors.mango,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(124, 52),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        AppStrings.cartPayButton,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      SizedBox(width: 4),
                      Icon(Icons.arrow_forward_rounded, size: 18),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CartLineTile extends ConsumerWidget {
  const _CartLineTile({
    required this.line,
    required this.index,
    required this.syncStatus,
  });

  final CartLine line;
  final int index;
  final LocalSyncStatus? syncStatus;

  Future<void> _editLineQuantity(
    BuildContext context,
    WidgetRef ref,
    Product product,
  ) async {
    final stock = await _getEffectiveStockScaled(ref, product.id, syncStatus);
    if (!context.mounted) return;
    final scaled = await _promptMeasuredQuantity(
      context,
      product,
      initialScaled: line.quantityScaled,
      effectiveStockScaled: stock,
    );
    if (scaled == null || !context.mounted) return;
    final result = ref
        .read(cartControllerProvider.notifier)
        .setQuantity(index, scaled, stockScaled: stock);
    if (context.mounted && result.error == CartError.outOfStock) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(AppStrings.cartOutOfStock)),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? TColors.nightCard : TColors.paper;
    final lineColor = isDark ? TColors.nightLine : TColors.line;
    final ink = isDark ? TColors.nightInk : TColors.ink;
    final inkSoft = isDark ? TColors.nightInkSoft : TColors.inkSoft;

    final product = line.product;
    final scale = product.quantityScale;
    final quantity = line.quantityScaled / scale;
    final quantityDisplay = quantity.toStringAsFixed(
      quantity.truncateToDouble() == quantity ? 0 : 2,
    );
    final isMeasured = scale >= 1000;
    final stepScaled = isMeasured ? scale ~/ 20 : null;
    final stepLabel = isMeasured ? '0,05 ${product.unit}' : 'une unité';

    return Container(
      margin: const EdgeInsets.symmetric(
        horizontal: TSpace.screenPadding,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: lineColor),
      ),
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  product.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                    color: ink,
                  ),
                ),
              ),
              SizedBox(
                width: 44,
                height: 40,
                child: IconButton(
                  icon: const Icon(Icons.delete_outline, size: 20),
                  color: inkSoft,
                  padding: EdgeInsets.zero,
                  tooltip: 'Retirer du panier',
                  onPressed: () => ref
                      .read(cartControllerProvider.notifier)
                      .removeLine(index),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${formatMoneyAr(line.unitPriceMinor)} / ${product.unit}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: inkSoft),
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
                width: 38,
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: isMeasured
                      ? () => _editLineQuantity(context, ref, product)
                      : null,
                  child: Text(
                    quantityDisplay,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: ink,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      decoration: isMeasured ? TextDecoration.underline : null,
                      decorationColor: lineColor,
                    ),
                  ),
                ),
              ),
              _CartStepper(
                icon: Icons.add,
                solid: true,
                tooltip: 'Ajouter $stepLabel',
                onPressed: () async {
                  final stock = await _getEffectiveStockScaled(
                    ref,
                    product.id,
                    syncStatus,
                  );
                  final result = ref
                      .read(cartControllerProvider.notifier)
                      .incrementLine(
                        index,
                        stepScaled: stepScaled,
                        stockScaled: stock,
                      );
                  if (context.mounted && result.error == CartError.outOfStock) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          '${AppStrings.cartOutOfStock} (plus que ${_formatScaledStock(product, stock)})',
                        ),
                      ),
                    );
                  }
                },
              ),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: MoneyText(
                  line.lineTotalMinor,
                  size: 15.5,
                  color: ink,
                  textAlign: TextAlign.end,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Stepper circulaire ≥ 44 dp.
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final solidBg = isDark ? TColors.lime : TColors.green900;
    final solidFg = isDark ? TColors.green900 : Colors.white;
    final outlineBg = isDark ? TColors.nightSand : TColors.sand;
    final outlineFg = isDark ? TColors.nightInk : TColors.ink;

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
          color: solid ? solidBg : outlineBg,
        ),
        child: Icon(icon, size: 19, color: solid ? solidFg : outlineFg),
      ),
    );
  }
}

/// Feuille de saisie du poids / volume pour un produit mesuré (scale ≥ 1000).
class _MeasuredQuantitySheet extends ConsumerStatefulWidget {
  const _MeasuredQuantitySheet({
    required this.product,
    required this.unit,
    required this.initialScaled,
    this.effectiveStockScaled,
  });

  final Product product;
  final String unit;
  final int? initialScaled;
  final int? effectiveStockScaled;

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
  late int? _stockScaled = widget.effectiveStockScaled;

  @override
  void initState() {
    super.initState();
    if (_stockScaled == null) {
      Future(() async {
        final result = await ref
            .read(stockRepositoryProvider)
            .getAvailableQuantity(widget.product.id);
        if (mounted) setState(() => _stockScaled = result.value ?? 0);
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink = isDark ? TColors.nightInk : TColors.ink;
    final inkSoft = isDark ? TColors.nightInkSoft : TColors.inkSoft;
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
          left: TSpace.screenPadding,
          right: TSpace.screenPadding,
          top: 4,
          bottom: MediaQuery.of(context).viewInsets.bottom + TSpace.md,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.product.name,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 2),
            Text(
              'Quantité vendue en ${widget.unit} • $stockText',
              style: TextStyle(fontSize: 13, color: inkSoft),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _controller,
              autofocus: widget.initialScaled == null,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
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
              ),
              onChanged: (_) => setState(() => _error = null),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 12),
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
              const SizedBox(height: 10),
              Text(
                _error!,
                style: const TextStyle(
                  color: TColors.danger,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 14),
            if (totalMinor != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  'Total : ${formatMoneyAr(totalMinor)}',
                  style: TextStyle(
                    fontFamily: TFonts.display,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: ink,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            FilledButton(
              onPressed: _submit,
              style: FilledButton.styleFrom(
                backgroundColor: TColors.green900,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(56),
              ),
              child: const Text('Ajouter au panier'),
            ),
          ],
        ),
      ),
    );
  }
}
