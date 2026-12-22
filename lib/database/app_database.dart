import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

/// Magasin unique local.
class Stores extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  TextColumn get currencyCode => text().withDefault(const Constant('MGA'))();
  TextColumn get locale => text().withDefault(const Constant('fr'))();
  TextColumn get timezone => text().withDefault(const Constant('UTC'))();
  TextColumn get firstDayOfWeek =>
      text().withDefault(const Constant('monday'))();
  DateTimeColumn get fiscalYearStart =>
      dateTime().withDefault(currentDateAndTime)();
  TextColumn get expiryThresholdsJson =>
      text().withDefault(const Constant('[3,7,14,30]'))();
  DateTimeColumn get createdAtUtc => dateTime()();
  DateTimeColumn get updatedAtUtc => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Paramètres clé/valeur de l'application (JSON pour les valeurs structurées).
class AppSettings extends Table {
  TextColumn get key => text().withLength(min: 1, max: 80)();
  TextColumn get value => text()();
  DateTimeColumn get updatedAtUtc => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

/// Utilisateurs locaux (propriétaire, caissier).
class LocalUsers extends Table {
  TextColumn get id => text()();
  TextColumn get storeId => text().references(Stores, #id)();
  TextColumn get displayName => text().withLength(min: 1, max: 120)();
  TextColumn get role => text().withLength(min: 1, max: 20)();
  TextColumn get pinHash => text().nullable()();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAtUtc => dateTime()();
  DateTimeColumn get updatedAtUtc => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Comptes de trésorerie.
class CashAccounts extends Table {
  TextColumn get id => text()();
  TextColumn get storeId => text().references(Stores, #id)();
  TextColumn get name => text().withLength(min: 1, max: 80)();
  TextColumn get accountType => text().withLength(min: 1, max: 40)();
  IntColumn get openingBalanceMinor =>
      integer().withDefault(const Constant(0))();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAtUtc => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Catégories de produits.
class Categories extends Table {
  TextColumn get id => text()();
  TextColumn get storeId => text().references(Stores, #id)();
  TextColumn get name => text().withLength(min: 1, max: 80)();
  TextColumn get colorHex => text().nullable()();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAtUtc => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Produits.
class Products extends Table {
  TextColumn get id => text()();
  TextColumn get storeId => text().references(Stores, #id)();
  TextColumn get categoryId => text().nullable().references(Categories, #id)();
  TextColumn get internalCode => text().withLength(min: 1, max: 40)();
  TextColumn get name => text().withLength(min: 1, max: 150)();
  TextColumn get unit => text().withLength(min: 1, max: 20)();
  IntColumn get quantityScale => integer().withDefault(const Constant(1000))();
  IntColumn get salePriceMinor => integer()();
  IntColumn get minStockScaled => integer().withDefault(const Constant(0))();
  BoolColumn get trackExpiry => boolean().withDefault(const Constant(false))();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
  TextColumn get imageUrl => text().nullable()();
  DateTimeColumn get createdAtUtc => dateTime()();
  DateTimeColumn get updatedAtUtc => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Codes-barres associés à un produit (plusieurs par produit possible).
class ProductBarcodes extends Table {
  TextColumn get id => text()();
  TextColumn get productId => text().references(Products, #id)();
  TextColumn get rawCode => text().withLength(min: 1, max: 80)();
  TextColumn get normalizedCode => text().withLength(min: 1, max: 80)();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAtUtc => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Fournisseurs.
class Suppliers extends Table {
  TextColumn get id => text()();
  TextColumn get storeId => text().references(Stores, #id)();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  TextColumn get phone => text().nullable()();
  TextColumn get email => text().nullable()();
  TextColumn get note => text().nullable()();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAtUtc => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Catégories de dépenses d'exploitation.
class ExpenseCategories extends Table {
  TextColumn get id => text()();
  TextColumn get storeId => text().references(Stores, #id)();
  TextColumn get name => text().withLength(min: 1, max: 80)();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAtUtc => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Lots de stock.
class StockBatches extends Table {
  TextColumn get id => text()();
  TextColumn get productId => text().references(Products, #id)();
  TextColumn get lotNumber => text().nullable()();
  DateTimeColumn get expiryDate => dateTime().nullable()();
  DateTimeColumn get receivedDate => dateTime()();
  IntColumn get unitCostMinor => integer().nullable()();
  TextColumn get supplierId => text().nullable().references(Suppliers, #id)();
  DateTimeColumn get createdAtUtc => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Réceptions de stock.
class StockReceipts extends Table {
  TextColumn get id => text()();
  TextColumn get storeId => text().references(Stores, #id)();
  TextColumn get supplierId => text().nullable().references(Suppliers, #id)();
  TextColumn get documentNumber => text().withLength(min: 1, max: 40)();
  TextColumn get operationId => text()();
  DateTimeColumn get receiptDate => dateTime()();
  DateTimeColumn get createdAtUtc => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Lignes de réception.
class StockReceiptLines extends Table {
  TextColumn get id => text()();
  TextColumn get receiptId => text().references(StockReceipts, #id)();
  TextColumn get productId => text().references(Products, #id)();
  TextColumn get batchId => text().references(StockBatches, #id)();
  IntColumn get quantityReceivedScaled => integer()();
  IntColumn get unitCostMinor => integer().nullable()();
  DateTimeColumn get createdAtUtc => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Mouvements de stock (append-only).
class StockMovements extends Table {
  TextColumn get id => text()();
  TextColumn get storeId => text().references(Stores, #id)();
  TextColumn get productId => text().references(Products, #id)();
  TextColumn get batchId => text().nullable().references(StockBatches, #id)();
  TextColumn get movementType => text().withLength(min: 1, max: 40)();
  IntColumn get quantitySignedScaled => integer()();
  IntColumn get unitCostMinor => integer().nullable()();
  TextColumn get operationId => text()();
  TextColumn get sourceId => text().nullable()();
  DateTimeColumn get movementDate => dateTime()();
  DateTimeColumn get createdAtUtc => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Ventes.
class Sales extends Table {
  TextColumn get id => text()();
  TextColumn get storeId => text().references(Stores, #id)();
  TextColumn get documentNumber => text().withLength(min: 1, max: 40)();
  TextColumn get operationId => text()();
  IntColumn get totalMinor => integer().withDefault(const Constant(0))();
  IntColumn get discountMinor => integer().withDefault(const Constant(0))();
  IntColumn get netAmountMinor => integer().withDefault(const Constant(0))();
  TextColumn get status => text().withDefault(const Constant('final'))();
  DateTimeColumn get saleDate => dateTime()();
  DateTimeColumn get createdAtUtc => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Lignes de vente.
class SaleLines extends Table {
  TextColumn get id => text()();
  TextColumn get saleId => text().references(Sales, #id)();
  TextColumn get productId => text().references(Products, #id)();
  TextColumn get productNameSnapshot => text()();
  IntColumn get quantityScaled => integer()();
  IntColumn get unitPriceMinor => integer()();
  IntColumn get discountMinor => integer().withDefault(const Constant(0))();
  IntColumn get lineTotalMinor => integer()();
  IntColumn get unitCostSnapshotMinor => integer().nullable()();
  DateTimeColumn get createdAtUtc => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Allocations de vente sur lots (FEFO).
class SaleBatchAllocations extends Table {
  TextColumn get id => text()();
  TextColumn get saleLineId => text().references(SaleLines, #id)();
  TextColumn get batchId => text().references(StockBatches, #id)();
  IntColumn get quantityAllocatedScaled => integer()();
  IntColumn get unitCostMinor => integer().nullable()();
  DateTimeColumn get createdAtUtc => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Paiements.
class Payments extends Table {
  TextColumn get id => text()();
  TextColumn get saleId => text().references(Sales, #id)();
  TextColumn get cashAccountId => text().references(CashAccounts, #id)();
  TextColumn get paymentType => text().withLength(min: 1, max: 40)();
  IntColumn get amountMinor => integer()();
  DateTimeColumn get paymentDate => dateTime()();
  DateTimeColumn get createdAtUtc => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Écritures de trésorerie.
class CashLedgerEntries extends Table {
  TextColumn get id => text()();
  TextColumn get cashAccountId => text().references(CashAccounts, #id)();
  TextColumn get entryType => text().withLength(min: 1, max: 40)();
  IntColumn get amountSignedMinor => integer()();
  TextColumn get sourceType => text().withLength(min: 1, max: 40)();
  TextColumn get sourceId => text()();
  TextColumn get operationId => text()();
  DateTimeColumn get entryDate => dateTime()();
  DateTimeColumn get createdAtUtc => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Transferts internes entre comptes.
class CashTransfers extends Table {
  TextColumn get id => text()();
  TextColumn get storeId => text().references(Stores, #id)();
  @ReferenceName('outgoingTransfers')
  TextColumn get sourceAccountId => text().references(CashAccounts, #id)();
  @ReferenceName('incomingTransfers')
  TextColumn get destinationAccountId => text().references(CashAccounts, #id)();
  IntColumn get amountMinor => integer()();
  TextColumn get operationId => text()();
  DateTimeColumn get transferDate => dateTime()();
  DateTimeColumn get createdAtUtc => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Sessions de caisse.
class CashSessions extends Table {
  TextColumn get id => text()();
  TextColumn get cashAccountId => text().references(CashAccounts, #id)();
  DateTimeColumn get openedAtUtc => dateTime()();
  DateTimeColumn get closedAtUtc => dateTime().nullable()();
  IntColumn get expectedBalanceMinor => integer().nullable()();
  IntColumn get countedBalanceMinor => integer().nullable()();
  IntColumn get differenceMinor => integer().nullable()();
  TextColumn get closureNote => text().nullable()();
  DateTimeColumn get createdAtUtc => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Paiements fournisseurs.
class SupplierPayments extends Table {
  TextColumn get id => text()();
  TextColumn get storeId => text().references(Stores, #id)();
  TextColumn get supplierId => text().references(Suppliers, #id)();
  TextColumn get cashAccountId => text().references(CashAccounts, #id)();
  IntColumn get amountMinor => integer()();
  TextColumn get status => text().withDefault(const Constant('unpaid'))();
  TextColumn get operationId => text()();
  DateTimeColumn get paymentDate => dateTime()();
  DateTimeColumn get createdAtUtc => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Dépenses d'exploitation.
class OperatingExpenses extends Table {
  TextColumn get id => text()();
  TextColumn get storeId => text().references(Stores, #id)();
  TextColumn get expenseCategoryId =>
      text().references(ExpenseCategories, #id)();
  TextColumn get cashAccountId => text().references(CashAccounts, #id)();
  TextColumn get description => text()();
  IntColumn get amountMinor => integer()();
  TextColumn get operationId => text()();
  DateTimeColumn get expenseDate => dateTime()();
  DateTimeColumn get createdAtUtc => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Sessions d'inventaire.
class InventoryCounts extends Table {
  TextColumn get id => text()();
  TextColumn get storeId => text().references(Stores, #id)();
  TextColumn get status => text().withDefault(const Constant('draft'))();
  DateTimeColumn get countDate => dateTime()();
  TextColumn get operationId => text()();
  DateTimeColumn get createdAtUtc => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Lignes de comptage d'inventaire.
class InventoryCountLines extends Table {
  TextColumn get id => text()();
  TextColumn get inventoryCountId => text().references(InventoryCounts, #id)();
  TextColumn get productId => text().references(Products, #id)();
  TextColumn get batchId => text().nullable().references(StockBatches, #id)();
  IntColumn get countedQuantityScaled => integer()();
  IntColumn get expectedQuantityScaled => integer().nullable()();
  IntColumn get differenceScaled => integer().nullable()();
  DateTimeColumn get createdAtUtc => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Événements d'audit.
class AuditEvents extends Table {
  TextColumn get id => text()();
  TextColumn get storeId => text().references(Stores, #id)();
  TextColumn get userId => text().nullable().references(LocalUsers, #id)();
  TextColumn get operationId => text()();
  TextColumn get action => text()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text().nullable()();
  TextColumn get reason => text().nullable()();
  TextColumn get detailsJson => text().nullable()();
  DateTimeColumn get createdAtUtc => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Acquittements d'alertes.
class AlertAcknowledgements extends Table {
  TextColumn get id => text()();
  TextColumn get storeId => text().references(Stores, #id)();
  TextColumn get alertType => text()();
  TextColumn get entityId => text()();
  TextColumn get userId => text().references(LocalUsers, #id)();
  DateTimeColumn get acknowledgedAtUtc => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// File durable de synchronisation (outbox transactionnel par operation_id).
class SyncOutbox extends Table {
  TextColumn get id => text()();
  TextColumn get operationId => text()();
  TextColumn get storeId => text().references(Stores, #id)();
  TextColumn get entityType => text().withLength(min: 1, max: 40)();
  TextColumn get entityId => text()();
  TextColumn get payloadJson => text()();
  TextColumn get status => text().withDefault(const Constant('pending'))();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();
  TextColumn get serverResultId => text().nullable()();
  DateTimeColumn get createdAtUtc => dateTime()();
  DateTimeColumn get updatedAtUtc => dateTime()();
  DateTimeColumn get ackedAtUtc => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Quotas hors ligne réservés à cette caisse par produit.
class OfflineQuotas extends Table {
  TextColumn get productId => text().references(Products, #id)();
  TextColumn get storeId => text().references(Stores, #id)();
  IntColumn get allocatedScaled => integer().withDefault(const Constant(0))();
  IntColumn get consumedScaled => integer().withDefault(const Constant(0))();
  IntColumn get serverVersion => integer().withDefault(const Constant(1))();
  DateTimeColumn get updatedAtUtc => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {productId};
}

@DriftDatabase(
  tables: [
    Stores,
    AppSettings,
    LocalUsers,
    CashAccounts,
    Categories,
    Products,
    ProductBarcodes,
    Suppliers,
    ExpenseCategories,
    StockBatches,
    StockReceipts,
    StockReceiptLines,
    StockMovements,
    Sales,
    SaleLines,
    SaleBatchAllocations,
    Payments,
    CashLedgerEntries,
    CashTransfers,
    CashSessions,
    SupplierPayments,
    OperatingExpenses,
    InventoryCounts,
    InventoryCountLines,
    AuditEvents,
    AlertAcknowledgements,
    SyncOutbox,
    OfflineQuotas,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : super(executor ?? driftDatabase(name: 'tsenako'));

  /// Base en mémoire pour les tests.
  AppDatabase.inMemory() : super(NativeDatabase.memory());

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await customStatement('PRAGMA foreign_keys = ON');
      await customStatement(
        'CREATE UNIQUE INDEX IF NOT EXISTS idx_sales_operation_id ON sales(operation_id)',
      );
      await customStatement(
        'CREATE UNIQUE INDEX IF NOT EXISTS idx_stock_receipts_operation_id ON stock_receipts(operation_id)',
      );
      await customStatement(
        'CREATE UNIQUE INDEX IF NOT EXISTS idx_cash_ledger_operation ON cash_ledger_entries(operation_id, source_id)',
      );
      await customStatement(
        'CREATE UNIQUE INDEX IF NOT EXISTS idx_sync_outbox_operation_id ON sync_outbox(operation_id)',
      );
    },
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.addColumn(products, products.imageUrl);
      }
      if (from < 3) {
        await m.createTable(syncOutbox);
        await m.createTable(offlineQuotas);
        await customStatement(
          'CREATE UNIQUE INDEX IF NOT EXISTS idx_sync_outbox_operation_id ON sync_outbox(operation_id)',
        );
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      await customStatement(
        'CREATE UNIQUE INDEX IF NOT EXISTS idx_sales_operation_id ON sales(operation_id)',
      );
      await customStatement(
        'CREATE UNIQUE INDEX IF NOT EXISTS idx_stock_receipts_operation_id ON stock_receipts(operation_id)',
      );
      await customStatement(
        'CREATE UNIQUE INDEX IF NOT EXISTS idx_sync_outbox_operation_id ON sync_outbox(operation_id)',
      );
    },
  );

  Future<bool> isOnboardingComplete() async {
    final row = await (select(
      appSettings,
    )..where((s) => s.key.equals('onboarding_complete'))).getSingleOrNull();
    return row?.value == 'true';
  }
}
