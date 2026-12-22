import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/app_database.dart';
import '../features/cash/data/cash_journal_repository.dart';
import '../features/cash/data/cash_session_repository.dart';
import '../features/catalog/data/category_repository.dart';
import '../features/catalog/data/product_repository.dart';
import '../features/alerts/presentation/alerts_controller.dart';
import '../features/backup/presentation/backup_controller.dart';
import '../features/receiving/data/stock_receipt_repository.dart';
import '../features/reports/presentation/profit_report_controller.dart';
import '../features/receiving/presentation/receiving_controller.dart';
import '../features/stock/data/stock_repository.dart';
import '../features/catalog/presentation/categories_list_controller.dart';
import '../features/catalog/presentation/product_form_controller.dart';
import '../features/catalog/presentation/products_list_controller.dart';
import '../features/home/presentation/home_controller.dart';
import '../features/import/data/inventory_import_service.dart';
import '../features/inventory/presentation/inventory_controller.dart';
import '../features/onboarding/data/settings_repository.dart';
import '../features/sales/data/sale_repository.dart';
import '../features/onboarding/presentation/onboarding_controller.dart';
import '../features/pin_login/presentation/pin_login_controller.dart';
import '../features/sales/domain/cart_model.dart';
import '../features/sales/presentation/cart_controller.dart';
import '../features/sync/data/register_sync_service.dart';
import 'margin_target_controller.dart';
import 'theme_controller.dart';

/// Database unique du provider tree.
final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

/// Repository de configuration.
final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  return SettingsRepository(ref.watch(databaseProvider));
});

/// Repository du catalogue de catégories.
final categoryRepositoryProvider = Provider<CategoryRepository>((ref) {
  return CategoryRepository(ref.watch(databaseProvider));
});

/// Repository du catalogue de produits.
final productRepositoryProvider = Provider<ProductRepository>((ref) {
  return ProductRepository(ref.watch(databaseProvider));
});

/// Repository des ventes et paiements.
final saleRepositoryProvider = Provider<SaleRepository>((ref) {
  return SaleRepository(ref.watch(databaseProvider));
});

/// Service de synchronisation durable caisse <-> serveur local.
final registerSyncServiceProvider = Provider<RegisterSyncService>((ref) {
  return RegisterSyncService(ref.watch(databaseProvider));
});

/// État réel de la file de synchronisation locale (3 états pour SyncStatusPill).
final syncStatusProvider = FutureProvider.autoDispose<LocalSyncStatus>((ref) {
  return ref.watch(registerSyncServiceProvider).getStatus();
});

/// Repository des réceptions de stock.
final stockReceiptRepositoryProvider = Provider<StockReceiptRepository>((ref) {
  return StockReceiptRepository(ref.watch(databaseProvider));
});

/// Repository de stock (lecture/écriture append-only par lots).
final stockRepositoryProvider = Provider<StockRepository>((ref) {
  return StockRepository(ref.watch(databaseProvider));
});

/// Service d'import d'inventaire depuis Excel.
final inventoryImportServiceProvider = Provider<InventoryImportService>((ref) {
  return InventoryImportService(ref.watch(databaseProvider));
});

/// Repository des alertes de stock et de péremption.
final alertRepositoryProvider = Provider<AlertRepository>((ref) {
  return AlertRepository(ref.watch(databaseProvider));
});

/// Repository des rapports de marge.
final profitReportRepositoryProvider = Provider<ProfitReportRepository>((ref) {
  return ProfitReportRepository(ref.watch(databaseProvider));
});

/// Repository de sauvegarde et d'export local.
final backupRepositoryProvider = Provider<BackupRepository>((ref) {
  return BackupRepository(ref.watch(databaseProvider));
});

/// Repository du tableau de bord d'accueil.
final homeRepositoryProvider = Provider<HomeRepository>((ref) {
  return HomeRepository(ref.watch(databaseProvider));
});

/// Repository d'inventaire physique.
final inventoryRepositoryProvider = Provider<InventoryRepository>((ref) {
  return InventoryRepository(ref.watch(databaseProvider));
});

/// Controller de l'écran d'alertes.
final alertsControllerProvider =
    StateNotifierProvider.autoDispose<AlertsController, AlertsState>((ref) {
      final repository = ref.watch(alertRepositoryProvider);
      final settingsRepository = ref.watch(settingsRepositoryProvider);
      final storeAsync = ref.watch(currentStoreProvider);
      final store = storeAsync.valueOrNull;
      if (store == null) {
        return AlertsController(repository, settingsRepository, '');
      }
      return AlertsController(repository, settingsRepository, store.id);
    });

/// Controller de l'écran de rapport de marge.
final profitReportControllerProvider =
    StateNotifierProvider.autoDispose<
      ProfitReportController,
      ProfitReportState
    >((ref) {
      final repository = ref.watch(profitReportRepositoryProvider);
      final storeAsync = ref.watch(currentStoreProvider);
      final store = storeAsync.valueOrNull;
      if (store == null) {
        return ProfitReportController(repository, '');
      }
      return ProfitReportController(repository, store.id);
    });

/// Controller de l'écran de sauvegarde/export local.
final backupControllerProvider =
    StateNotifierProvider.autoDispose<BackupController, BackupState>((ref) {
      final repository = ref.watch(backupRepositoryProvider);
      final storeAsync = ref.watch(currentStoreProvider);
      final store = storeAsync.valueOrNull;
      if (store == null) {
        return BackupController(repository, '');
      }
      return BackupController(repository, store.id);
    });

/// Controller du tableau de bord d'accueil.
final homeControllerProvider =
    StateNotifierProvider.autoDispose<HomeController, HomeState>((ref) {
      final repository = ref.watch(homeRepositoryProvider);
      final storeAsync = ref.watch(currentStoreProvider);
      final store = storeAsync.valueOrNull;
      if (store == null) {
        return HomeController(repository, '');
      }
      return HomeController(repository, store.id);
    });

/// Controller du parcours d'inventaire physique.
final inventoryControllerProvider =
    StateNotifierProvider.autoDispose<InventoryController, InventoryState>((
      ref,
    ) {
      final repository = ref.watch(inventoryRepositoryProvider);
      final storeAsync = ref.watch(currentStoreProvider);
      final store = storeAsync.valueOrNull;
      if (store == null) {
        return InventoryController(repository, '');
      }
      return InventoryController(repository, store.id);
    });

/// Repository du journal de caisse.
final cashJournalRepositoryProvider = Provider<CashJournalRepository>((ref) {
  return CashJournalRepository(ref.watch(databaseProvider));
});

/// Repository des sessions de caisse.
final cashSessionRepositoryProvider = Provider<CashSessionRepository>((ref) {
  return CashSessionRepository(ref.watch(databaseProvider));
});

/// Liste des écritures de caisse du magasin actuel.
final cashJournalEntriesProvider = FutureProvider.autoDispose
    .family<List<CashJournalEntry>, int>((ref, limit) async {
      final repository = ref.watch(cashJournalRepositoryProvider);
      final store = await ref.watch(currentStoreProvider.future);
      if (store == null) return const [];
      return repository.listEntries(store.id, limit: limit);
    });

/// Liste des sessions d'un compte de caisse.
final cashAccountSessionsProvider = FutureProvider.autoDispose
    .family<List<CashSessionView>, String>((ref, cashAccountId) async {
      final repository = ref.watch(cashSessionRepositoryProvider);
      return repository.listSessions(cashAccountId);
    });

/// Comptes de trésorerie actifs.
final cashAccountsProvider = FutureProvider.autoDispose<List<CashAccount>>((
  ref,
) async {
  final repository = ref.watch(settingsRepositoryProvider);
  return repository.getCashAccounts();
});

/// Fournisseurs actifs du magasin.
final suppliersProvider = FutureProvider.autoDispose<List<Supplier>>((
  ref,
) async {
  final repository = ref.watch(settingsRepositoryProvider);
  final storeAsync = ref.watch(currentStoreProvider);
  final store = storeAsync.valueOrNull;
  if (store == null) return const [];
  return repository.listSuppliers(store.id);
});

/// Magasin actuellement configuré, ou null si onboarding non terminé.
final currentStoreProvider = FutureProvider.autoDispose((ref) async {
  final repository = ref.watch(settingsRepositoryProvider);
  return repository.getStore();
});

/// Controller de la liste des catégories.
final categoriesListControllerProvider =
    StateNotifierProvider.autoDispose<
      CategoriesListController,
      CategoriesListState
    >((ref) {
      final repository = ref.watch(categoryRepositoryProvider);
      final storeAsync = ref.watch(currentStoreProvider);
      final store = storeAsync.valueOrNull;
      if (store == null) {
        return CategoriesListController(repository, '');
      }
      return CategoriesListController(repository, store.id);
    });

/// Controller de la liste des produits.
final productsListControllerProvider =
    StateNotifierProvider.autoDispose<
      ProductsListController,
      ProductsListState
    >((ref) {
      final repository = ref.watch(productRepositoryProvider);
      final storeAsync = ref.watch(currentStoreProvider);
      final store = storeAsync.valueOrNull;
      if (store == null) {
        return ProductsListController(repository, '');
      }
      return ProductsListController(repository, store.id);
    });

/// Controller du formulaire produit.
/// Clé famille : (produit édité, code-barres initial pré-scanné) — le code
/// fait partie de la clé pour survivre à une recréation du controller
/// quand `currentStoreProvider` se résout (provider autoDispose).
final productFormControllerProvider = StateNotifierProvider.autoDispose
    .family<ProductFormController, ProductFormState, (Product?, String?)>((
      ref,
      args,
    ) {
      final (product, initialBarcode) = args;
      final repository = ref.watch(productRepositoryProvider);
      final storeAsync = ref.watch(currentStoreProvider);
      final store = storeAsync.valueOrNull;
      if (store == null) {
        return ProductFormController(
          repository,
          '',
          product: product,
          initialBarcode: initialBarcode,
        );
      }
      return ProductFormController(
        repository,
        store.id,
        product: product,
        initialBarcode: initialBarcode,
      );
    });

/// Controller du panier de vente.
final cartControllerProvider =
    StateNotifierProvider.autoDispose<CartController, CartState>((ref) {
      return CartController();
    });

/// Controller du brouillon de réception de stock.
final receivingControllerProvider =
    StateNotifierProvider.autoDispose<ReceivingController, ReceivingDraftState>(
      (ref) {
        return ReceivingController();
      },
    );

/// Controller de l'onboarding.
final onboardingControllerProvider =
    StateNotifierProvider.autoDispose<OnboardingController, OnboardingState>((
      ref,
    ) {
      return OnboardingController(ref.watch(settingsRepositoryProvider));
    });

/// Controller de l'écran de connexion par PIN.
final pinLoginControllerProvider =
    StateNotifierProvider.autoDispose<PinLoginController, PinLoginState>((ref) {
      return PinLoginController(ref.watch(settingsRepositoryProvider));
    });

/// Controller de la préférence de thème (clair / sombre / système).
final themePreferenceControllerProvider =
    StateNotifierProvider<ThemePreferenceController, ThemePreferenceState>((
      ref,
    ) {
      return ThemePreferenceController(ref.watch(settingsRepositoryProvider));
    });

/// Controller de la cible de marge du magasin (fiche produit + réglages).
final marginTargetControllerProvider =
    StateNotifierProvider<MarginTargetController, int>((ref) {
      return MarginTargetController(ref.watch(settingsRepositoryProvider));
    });
