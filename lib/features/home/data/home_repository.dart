import 'package:drift/drift.dart';

import '../../../core/result.dart';
import '../../../core/time_utils.dart';
import '../../../database/app_database.dart';

/// Produit vendu aujourd'hui affiché dans le top produits du dashboard.
class TopProductLine {
  TopProductLine({
    required this.productId,
    required this.productName,
    required this.quantityScaled,
    required this.quantityScale,
    required this.revenueMinor,
    required this.unit,
  });

  final String productId;
  final String productName;
  final int quantityScaled;
  final int quantityScale;
  final int revenueMinor;
  final String unit;
}

/// Résumé quotidien affiché sur l'écran d'accueil.
class HomeSummary {
  HomeSummary({
    required this.todayNetSales,
    required this.todayGrossProfit,
    required this.activeAlertsCount,
    required this.stockValueMinor,
    required this.topProducts,
    required this.profitIsEstimate,
  });

  final int todayNetSales;
  final int todayGrossProfit;
  final int activeAlertsCount;
  final int stockValueMinor;
  final List<TopProductLine> topProducts;
  final bool profitIsEstimate;
}

/// Erreurs métier du repository d'accueil.
enum HomeError { databaseError }

/// Repository d'agrégation pour le tableau de bord d'accueil.
class HomeRepository {
  HomeRepository(this._db);

  final AppDatabase _db;

  /// Construit le résumé de la journée pour un magasin.
  Future<AppResult<HomeSummary, HomeError>> getSummary(String storeId) async {
    try {
      final today = DateTime.now();
      final start = DateTime(today.year, today.month, today.day);
      final end = DateTime(today.year, today.month, today.day, 23, 59, 59);

      final allSales = await (_db.select(
        _db.sales,
      )..orderBy([(s) => OrderingTerm.desc(s.saleDate)])).get();
      final todaySales = allSales
          .where(
            (s) =>
                s.storeId == storeId &&
                s.saleDate.isAfter(
                  start.subtract(const Duration(seconds: 1)),
                ) &&
                s.saleDate.isBefore(end.add(const Duration(seconds: 1))),
          )
          .toList();

      final todayNetSales = todaySales.fold(
        0,
        (sum, s) => sum + s.netAmountMinor,
      );

      final saleIds = todaySales.map((s) => s.id).toSet();
      final saleLines = saleIds.isEmpty
          ? const <SaleLine>[]
          : await (_db.select(
              _db.saleLines,
            )..where((l) => l.saleId.isIn(saleIds))).get();

      final productIds = saleLines.map((l) => l.productId).toSet();
      final products = await (_db.select(
        _db.products,
      )..where((p) => p.id.isIn(productIds))).get();
      final quantityScaleByProduct = {
        for (final p in products) p.id: p.quantityScale,
      };

      final saleLineIds = saleLines.map((l) => l.id).toSet();
      final allocations = saleLineIds.isEmpty
          ? const <SaleBatchAllocation>[]
          : await (_db.select(
              _db.saleBatchAllocations,
            )..where((a) => a.saleLineId.isIn(saleLineIds))).get();

      final allocationsBySaleLine = <String, List<SaleBatchAllocation>>{};
      for (final allocation in allocations) {
        allocationsBySaleLine
            .putIfAbsent(allocation.saleLineId, () => [])
            .add(allocation);
      }

      var todayCogs = 0;
      var profitIsEstimate = false;

      for (final line in saleLines) {
        final lineAllocations = allocationsBySaleLine[line.id] ?? const [];
        final scale = quantityScaleByProduct[line.productId] ?? 1000;

        if (lineAllocations.isEmpty) {
          final snapshotCost = line.unitCostSnapshotMinor;
          if (snapshotCost == null) {
            profitIsEstimate = true;
          } else {
            todayCogs += (line.quantityScaled * snapshotCost) ~/ scale;
          }
        } else {
          for (final allocation in lineAllocations) {
            final cost = allocation.unitCostMinor;
            if (cost == null) {
              profitIsEstimate = true;
              continue;
            }
            todayCogs += (allocation.quantityAllocatedScaled * cost) ~/ scale;
          }
        }
      }

      final todayGrossProfit = todayNetSales - todayCogs;

      final activeAlertsCount = await _activeAlertsCount(storeId);
      final stockValueMinor = await _stockValueMinor();
      final topProducts = await _topProducts(storeId, start, end);

      return Success(
        HomeSummary(
          todayNetSales: todayNetSales,
          todayGrossProfit: todayGrossProfit,
          activeAlertsCount: activeAlertsCount,
          stockValueMinor: stockValueMinor,
          topProducts: topProducts,
          profitIsEstimate: profitIsEstimate,
        ),
      );
    } on Exception catch (_) {
      return const Failure(HomeError.databaseError);
    }
  }

  Future<int> _activeAlertsCount(String storeId) async {
    final today = TimeUtils.todayInZone('UTC');

    final allProducts =
        await (_db.select(_db.products)..where(
              (p) => p.storeId.equals(storeId) & p.archived.equals(false),
            ))
            .get();
    final activeProductIds = allProducts.map((p) => p.id).toSet();

    final allBatches = await (_db.select(
      _db.stockBatches,
    )..where((b) => b.productId.isIn(activeProductIds))).get();

    final productQuantity = <String, int>{};

    final movements = await (_db.select(
      _db.stockMovements,
    )..where((m) => m.productId.isIn(activeProductIds))).get();
    for (final movement in movements) {
      productQuantity[movement.productId] =
          (productQuantity[movement.productId] ?? 0) +
          movement.quantitySignedScaled;
    }

    var count = 0;

    for (final batch in allBatches) {
      if (batch.expiryDate == null) continue;
      final days = batch.expiryDate!.difference(today).inDays;
      if (days <= 30 && days >= 0) {
        count++;
      } else if (days < 0) {
        count++;
      }
    }

    for (final product in allProducts) {
      final available = productQuantity[product.id] ?? 0;
      if (available <= 0) {
        count++;
      } else if (product.minStockScaled > 0 &&
          available <= product.minStockScaled) {
        count++;
      }
    }

    return count;
  }

  Future<int> _stockValueMinor() async {
    final today = TimeUtils.todayInZone('UTC');

    final movements = await _db.select(_db.stockMovements).get();
    final batchIds = movements
        .where((m) => m.batchId != null)
        .map((m) => m.batchId!)
        .toSet();

    if (batchIds.isEmpty) return 0;

    final batches = await (_db.select(
      _db.stockBatches,
    )..where((b) => b.id.isIn(batchIds))).get();
    final batchById = {for (final b in batches) b.id: b};

    final remainingByBatch = <String, int>{};
    for (final movement in movements) {
      final batchId = movement.batchId;
      if (batchId == null) continue;
      remainingByBatch[batchId] =
          (remainingByBatch[batchId] ?? 0) + movement.quantitySignedScaled;
    }

    var value = 0;
    for (final entry in remainingByBatch.entries) {
      if (entry.value <= 0) continue;
      final batch = batchById[entry.key];
      if (batch == null) continue;
      if (batch.expiryDate != null && batch.expiryDate!.isBefore(today)) {
        continue;
      }
      final cost = batch.unitCostMinor;
      if (cost == null) continue;
      value += (entry.value * cost) ~/ 1000;
    }

    return value;
  }

  Future<List<TopProductLine>> _topProducts(
    String storeId,
    DateTime start,
    DateTime end,
  ) async {
    final allSales = await (_db.select(
      _db.sales,
    )..orderBy([(s) => OrderingTerm.desc(s.saleDate)])).get();
    final todaySales = allSales
        .where(
          (s) =>
              s.storeId == storeId &&
              s.saleDate.isAfter(start.subtract(const Duration(seconds: 1))) &&
              s.saleDate.isBefore(end.add(const Duration(seconds: 1))),
        )
        .toList();

    if (todaySales.isEmpty) return const [];

    final saleIds = todaySales.map((s) => s.id).toSet();
    final saleLines = await (_db.select(
      _db.saleLines,
    )..where((l) => l.saleId.isIn(saleIds))).get();

    final productIds = saleLines.map((l) => l.productId).toSet();
    final products = await (_db.select(
      _db.products,
    )..where((p) => p.id.isIn(productIds))).get();
    final productById = {for (final p in products) p.id: p};

    final grouped = <String, TopProductAccumulator>{};
    for (final line in saleLines) {
      final product = productById[line.productId];
      if (product == null) continue;
      final entry = grouped.putIfAbsent(
        line.productId,
        () => TopProductAccumulator(
          productId: line.productId,
          productName: product.name,
          quantityScale: product.quantityScale,
          unit: product.unit,
        ),
      );
      entry.quantityScaled += line.quantityScaled;
      entry.revenueMinor += line.lineTotalMinor;
    }

    final sorted = grouped.values.toList()
      ..sort((a, b) => b.revenueMinor.compareTo(a.revenueMinor));

    return sorted
        .take(5)
        .map(
          (a) => TopProductLine(
            productId: a.productId,
            productName: a.productName,
            quantityScaled: a.quantityScaled,
            quantityScale: a.quantityScale,
            revenueMinor: a.revenueMinor,
            unit: a.unit,
          ),
        )
        .toList();
  }
}

class TopProductAccumulator {
  TopProductAccumulator({
    required this.productId,
    required this.productName,
    required this.quantityScale,
    required this.unit,
  });

  final String productId;
  final String productName;
  final int quantityScale;
  final String unit;
  int quantityScaled = 0;
  int revenueMinor = 0;
}
