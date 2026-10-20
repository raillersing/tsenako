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
    this.dailySalesMinor = const [],
  });

  final int todayNetSales;
  final int todayGrossProfit;
  final int activeAlertsCount;
  final int stockValueMinor;
  final List<TopProductLine> topProducts;
  final bool profitIsEstimate;

  /// CA net par jour des 7 derniers jours (du plus ancien à aujourd'hui),
  /// pour le mini-graphique de la carte « Chiffre d'affaires ».
  final List<int> dailySalesMinor;
}

/// Erreurs métier du repository d'accueil.
enum HomeError { databaseError }

/// Repository d'agrégation pour le tableau de bord d'accueil.
///
/// Performance : chaque table n'est lue qu'une fois par résumé, les ventes
/// sont filtrées en SQL sur la fenêtre utile (7 jours) et les lectures
/// indépendantes (stock vs ventes du jour) s'exécutent en parallèle.
class HomeRepository {
  HomeRepository(this._db);

  final AppDatabase _db;

  /// Construit le résumé de la journée pour un magasin.
  Future<AppResult<HomeSummary, HomeError>> getSummary(String storeId) async {
    try {
      final now = DateTime.now();
      final startOfDay = DateTime(now.year, now.month, now.day);
      final weekStart = startOfDay.subtract(const Duration(days: 6));

      // Ventes du magasin sur 7 jours seulement : filtrage en SQL.
      final weekSales =
          await (_db.select(_db.sales)
                ..where(
                  (s) =>
                      s.storeId.equals(storeId) &
                      s.saleDate.isBiggerOrEqualValue(weekStart),
                )
                ..orderBy([(s) => OrderingTerm.desc(s.saleDate)]))
              .get();

      // Alertes + valeur de stock : une seule lecture partagée du stock,
      // lancée en parallèle des requêtes de ventes du jour.
      final stockOverviewFuture = _stockOverview(storeId);

      final todaySales = weekSales
          .where(
            (s) =>
                !s.saleDate.isBefore(startOfDay) &&
                s.saleDate.isBefore(startOfDay.add(const Duration(days: 1))),
          )
          .toList();
      final todayNetSales = todaySales.fold(
        0,
        (sum, s) => sum + s.netAmountMinor,
      );

      // COGS + top produits : mêmes lignes réutilisées pour les deux.
      final cogsData = await _todayCogsAndTop(todaySales);

      final stockOverview = await stockOverviewFuture;

      return Success(
        HomeSummary(
          todayNetSales: todayNetSales,
          todayGrossProfit: todayNetSales - cogsData.cogsMinor,
          activeAlertsCount: stockOverview.alertsCount,
          stockValueMinor: stockOverview.stockValueMinor,
          topProducts: cogsData.topProducts,
          profitIsEstimate: cogsData.profitIsEstimate,
          dailySalesMinor: _dailySalesMinor(weekSales),
        ),
      );
    } on Exception catch (_) {
      return const Failure(HomeError.databaseError);
    }
  }

  /// Agrège le CA net par jour civil sur les 7 derniers jours.
  /// Les ventes couvrent déjà la fenêtre : aucune requête de plus.
  List<int> _dailySalesMinor(List<Sale> weekSales) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final buckets = List<int>.filled(7, 0);
    for (final sale in weekSales) {
      final date = DateTime(
        sale.saleDate.year,
        sale.saleDate.month,
        sale.saleDate.day,
      );
      final daysAgo = today.difference(date).inDays;
      if (daysAgo >= 0 && daysAgo < 7) {
        buckets[6 - daysAgo] += sale.netAmountMinor;
      }
    }
    return buckets;
  }

  /// Charge alertes et valeur de stock avec une lecture unique
  /// (produits actifs, leurs lots, leurs mouvements) au lieu de trois scans.
  Future<({int alertsCount, int stockValueMinor})> _stockOverview(
    String storeId,
  ) async {
    final today = TimeUtils.todayInZone('UTC');

    final products =
        await (_db.select(_db.products)..where(
              (p) => p.storeId.equals(storeId) & p.archived.equals(false),
            ))
            .get();
    final productIds = products.map((p) => p.id).toSet();

    final batches = productIds.isEmpty
        ? const <StockBatche>[]
        : await (_db.select(
            _db.stockBatches,
          )..where((b) => b.productId.isIn(productIds))).get();
    final movements = productIds.isEmpty
        ? const <StockMovement>[]
        : await (_db.select(
            _db.stockMovements,
          )..where((m) => m.productId.isIn(productIds))).get();

    // Une seule passe sur les mouvements : quantité par produit et
    // quantité restante par lot.
    final productQuantity = <String, int>{};
    final remainingByBatch = <String, int>{};
    for (final movement in movements) {
      productQuantity[movement.productId] =
          (productQuantity[movement.productId] ?? 0) +
          movement.quantitySignedScaled;
      final batchId = movement.batchId;
      if (batchId != null) {
        remainingByBatch[batchId] =
            (remainingByBatch[batchId] ?? 0) + movement.quantitySignedScaled;
      }
    }

    var alerts = 0;
    for (final batch in batches) {
      final expiry = batch.expiryDate;
      if (expiry == null) continue;
      final days = expiry.difference(today).inDays;
      if (days <= 30) alerts++; // périmé ou périme sous 30 jours
    }
    for (final product in products) {
      final available = productQuantity[product.id] ?? 0;
      if (available <= 0) {
        alerts++;
      } else if (product.minStockScaled > 0 &&
          available <= product.minStockScaled) {
        alerts++;
      }
    }

    final batchById = {for (final b in batches) b.id: b};
    final scaleByProduct = {
      for (final product in products) product.id: product.quantityScale,
    };
    var stockValue = 0;
    for (final entry in remainingByBatch.entries) {
      if (entry.value <= 0) continue;
      final batch = batchById[entry.key];
      if (batch == null) continue;
      if (batch.expiryDate != null && batch.expiryDate!.isBefore(today)) {
        continue;
      }
      final cost = batch.unitCostMinor;
      if (cost == null) continue;
      final scale = scaleByProduct[batch.productId];
      if (scale == null || scale <= 0) continue;
      stockValue += (entry.value * cost) ~/ scale;
    }

    return (alertsCount: alerts, stockValueMinor: stockValue);
  }

  /// COGS du jour et top produits, calculés sur les mêmes lignes de vente.
  Future<
    ({int cogsMinor, bool profitIsEstimate, List<TopProductLine> topProducts})
  >
  _todayCogsAndTop(List<Sale> todaySales) async {
    if (todaySales.isEmpty) {
      return (
        cogsMinor: 0,
        profitIsEstimate: false,
        topProducts: const <TopProductLine>[],
      );
    }

    final saleIds = todaySales.map((s) => s.id).toSet();
    final saleLines = await (_db.select(
      _db.saleLines,
    )..where((l) => l.saleId.isIn(saleIds))).get();

    final productIds = saleLines.map((l) => l.productId).toSet();
    final products = await (_db.select(
      _db.products,
    )..where((p) => p.id.isIn(productIds))).get();
    final productById = {for (final p in products) p.id: p};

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

    var cogs = 0;
    var profitIsEstimate = false;
    final grouped = <String, TopProductAccumulator>{};

    for (final line in saleLines) {
      final product = productById[line.productId];
      final scale = product?.quantityScale ?? 1000;

      final lineAllocations = allocationsBySaleLine[line.id] ?? const [];
      if (lineAllocations.isEmpty) {
        final snapshotCost = line.unitCostSnapshotMinor;
        if (snapshotCost == null) {
          profitIsEstimate = true;
        } else {
          cogs += (line.quantityScaled * snapshotCost) ~/ scale;
        }
      } else {
        for (final allocation in lineAllocations) {
          final cost = allocation.unitCostMinor;
          if (cost == null) {
            profitIsEstimate = true;
            continue;
          }
          cogs += (allocation.quantityAllocatedScaled * cost) ~/ scale;
        }
      }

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

    return (
      cogsMinor: cogs,
      profitIsEstimate: profitIsEstimate,
      topProducts: sorted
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
          .toList(),
    );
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
