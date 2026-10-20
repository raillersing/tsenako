import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/home/data/home_repository.dart';

Future<String> _createStore(AppDatabase db) async {
  final id = 'store-home-1';
  final now = TimeUtils.nowUtc();
  await db
      .into(db.stores)
      .insert(
        StoresCompanion.insert(
          id: id,
          name: 'Magasin Dashboard',
          createdAtUtc: now,
          updatedAtUtc: now,
        ),
      );
  return id;
}

Future<String> _createProduct(AppDatabase db, String storeId) async {
  final id = 'product-home-1';
  final now = TimeUtils.nowUtc();
  await db
      .into(db.products)
      .insert(
        ProductsCompanion.insert(
          id: id,
          storeId: storeId,
          internalCode: 'P001',
          name: 'Riz 1kg',
          unit: 'kg',
          salePriceMinor: 5000,
          minStockScaled: const Value(1000),
          createdAtUtc: now,
          updatedAtUtc: now,
        ),
      );
  return id;
}

Future<String> _createBatch(
  AppDatabase db,
  String productId, {
  required int unitCostMinor,
  required int initialQuantity,
  DateTime? expiryDate,
}) async {
  final id = 'batch-home-${DateTime.now().millisecondsSinceEpoch}';
  final now = TimeUtils.nowUtc();
  await db
      .into(db.stockBatches)
      .insert(
        StockBatchesCompanion.insert(
          id: id,
          productId: productId,
          receivedDate: now,
          unitCostMinor: Value(unitCostMinor),
          expiryDate: Value(expiryDate),
          createdAtUtc: now,
        ),
      );
  await db
      .into(db.stockMovements)
      .insert(
        StockMovementsCompanion.insert(
          id: '$id-in',
          storeId: 'store-home-1',
          productId: productId,
          batchId: Value(id),
          movementType: 'receipt_in',
          quantitySignedScaled: initialQuantity * 1000,
          unitCostMinor: Value(unitCostMinor),
          operationId: 'op-$id',
          movementDate: now,
          createdAtUtc: now,
        ),
      );
  return id;
}

Future<void> _createSale(
  AppDatabase db,
  String storeId,
  String productId, {
  required int quantity,
  required int unitPrice,
  required int lineTotal,
  DateTime? saleDate,
  String? saleIdSuffix,
}) async {
  final now = TimeUtils.nowUtc();
  final stamp = DateTime.now().microsecondsSinceEpoch;
  final saleId = 'sale-home-${saleIdSuffix ?? stamp}';
  await db
      .into(db.sales)
      .insert(
        SalesCompanion.insert(
          id: saleId,
          storeId: storeId,
          documentNumber: 'V-TEST',
          operationId: 'op-$saleId',
          totalMinor: Value(lineTotal),
          netAmountMinor: Value(lineTotal),
          status: const Value('final'),
          saleDate: saleDate ?? now,
          createdAtUtc: now,
        ),
      );
  await db
      .into(db.saleLines)
      .insert(
        SaleLinesCompanion.insert(
          id: '$saleId-line',
          saleId: saleId,
          productId: productId,
          productNameSnapshot: 'Riz 1kg',
          quantityScaled: quantity * 1000,
          unitPriceMinor: unitPrice,
          lineTotalMinor: lineTotal,
          unitCostSnapshotMinor: const Value(3000),
          createdAtUtc: now,
        ),
      );
}

void main() {
  group('HomeRepository', () {
    late AppDatabase db;
    late HomeRepository repository;

    setUp(() {
      db = AppDatabase.inMemory();
      repository = HomeRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('valorise le stock à la pièce avec l’échelle du produit', () async {
      final storeId = await _createStore(db);
      final productId = await _createProduct(db, storeId);
      await (db.update(
        db.products,
      )..where((p) => p.id.equals(productId))).write(
        const ProductsCompanion(quantityScale: Value(1), unit: Value('pc')),
      );
      final batchId = await _createBatch(
        db,
        productId,
        unitCostMinor: 3000,
        initialQuantity: 9,
      );
      await (db.update(db.stockMovements)
            ..where((m) => m.batchId.equals(batchId)))
          .write(const StockMovementsCompanion(quantitySignedScaled: Value(9)));
      final result = await repository.getSummary(storeId);
      expect(result.isSuccess, isTrue);
      expect(result.value!.stockValueMinor, 27000);
    });

    test(
      'getSummary retourne des zéros quand il n\'y a aucune donnée',
      () async {
        final storeId = await _createStore(db);

        final result = await repository.getSummary(storeId);

        expect(result.isSuccess, isTrue);
        final summary = result.value!;
        expect(summary.todayNetSales, 0);
        expect(summary.todayGrossProfit, 0);
        expect(summary.activeAlertsCount, 0);
        expect(summary.stockValueMinor, 0);
        expect(summary.topProducts, isEmpty);
      },
    );

    test('getSummary agrège les ventes du jour et les top produits', () async {
      final storeId = await _createStore(db);
      final productId = await _createProduct(db, storeId);
      await _createBatch(
        db,
        productId,
        unitCostMinor: 3000,
        initialQuantity: 10,
      );
      await _createSale(
        db,
        storeId,
        productId,
        quantity: 2,
        unitPrice: 5000,
        lineTotal: 10000,
      );

      final result = await repository.getSummary(storeId);

      expect(result.isSuccess, isTrue);
      final summary = result.value!;
      expect(summary.todayNetSales, 10000);
      expect(summary.todayGrossProfit, 4000);
      expect(summary.topProducts.length, 1);
      expect(summary.topProducts.first.productName, 'Riz 1kg');
      expect(summary.topProducts.first.revenueMinor, 10000);
    });

    test('getSummary calcule la valeur du stock disponible', () async {
      final storeId = await _createStore(db);
      final productId = await _createProduct(db, storeId);
      await _createBatch(
        db,
        productId,
        unitCostMinor: 3000,
        initialQuantity: 5,
      );

      final result = await repository.getSummary(storeId);

      expect(result.isSuccess, isTrue);
      final summary = result.value!;
      expect(summary.stockValueMinor, 15000);
    });

    test('getSummary compte les alertes de stock et de péremption', () async {
      final storeId = await _createStore(db);
      final productId = await _createProduct(db, storeId);
      await (db.update(db.products)..where((p) => p.id.equals(productId)))
          .write(ProductsCompanion(minStockScaled: const Value(5000)));

      final result = await repository.getSummary(storeId);

      expect(result.isSuccess, isTrue);
      final summary = result.value!;
      expect(summary.activeAlertsCount, greaterThanOrEqualTo(1));
    });

    test(
      'getSummary renvoie le CA par jour des 7 derniers jours (sparkline)',
      () async {
        final storeId = await _createStore(db);
        final productId = await _createProduct(db, storeId);

        // Magasin secondaire pour vérifier l'isolation par magasin.
        final otherStoreId = 'store-home-other';
        final now = TimeUtils.nowUtc();
        await db
            .into(db.stores)
            .insert(
              StoresCompanion.insert(
                id: otherStoreId,
                name: 'Autre magasin',
                createdAtUtc: now,
                updatedAtUtc: now,
              ),
            );

        DateTime daysAgo(int days) {
          final now = DateTime.now();
          final today = DateTime(now.year, now.month, now.day);
          return today
              .subtract(Duration(days: days))
              .add(const Duration(hours: 12));
        }

        // Vente du jour.
        await _createSale(
          db,
          storeId,
          productId,
          quantity: 1,
          unitPrice: 5000,
          lineTotal: 5000,
          saleDate: daysAgo(0),
          saleIdSuffix: 'today',
        );
        // Vente d'il y a 2 jours.
        await _createSale(
          db,
          storeId,
          productId,
          quantity: 1,
          unitPrice: 3000,
          lineTotal: 3000,
          saleDate: daysAgo(2),
          saleIdSuffix: 'd2',
        );
        // Vente hors fenêtre (> 7 jours) : ignorée.
        await _createSale(
          db,
          storeId,
          productId,
          quantity: 1,
          unitPrice: 99000,
          lineTotal: 99000,
          saleDate: daysAgo(10),
          saleIdSuffix: 'old',
        );
        // Vente d'un autre magasin : ignorée.
        await _createSale(
          db,
          otherStoreId,
          productId,
          quantity: 1,
          unitPrice: 77000,
          lineTotal: 77000,
          saleDate: daysAgo(0),
          saleIdSuffix: 'other-store',
        );

        final result = await repository.getSummary(storeId);

        expect(result.isSuccess, isTrue);
        final summary = result.value!;
        expect(summary.dailySalesMinor.length, 7);
        expect(summary.dailySalesMinor[6], 5000, reason: 'aujourd’hui');
        expect(summary.dailySalesMinor[4], 3000, reason: 'il y a 2 jours');
        expect(summary.dailySalesMinor[0], 0);
        expect(summary.dailySalesMinor.every((v) => v <= 5000), isTrue);
      },
    );
  });
}
