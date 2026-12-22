import 'package:drift/drift.dart';

import '../../../core/result.dart';
import '../../../database/app_database.dart';

/// Ligne de vente dans le rapport de marge.
class ProfitSaleLine {
  ProfitSaleLine({
    required this.saleId,
    required this.documentNumber,
    required this.saleDate,
    required this.revenue,
    required this.cogs,
    required this.grossProfit,
    required this.isEstimate,
  });

  final String saleId;
  final String documentNumber;
  final DateTime saleDate;
  final int revenue;
  final int cogs;
  final int grossProfit;
  final bool isEstimate;
}

/// Qualité des données pour le reporting financier.
class ReportDataQuality {
  ReportDataQuality({
    required this.costCoveragePercent,
    required this.lastInventoryDate,
    required this.negativeStocksCount,
    required this.correctionsCount,
    required this.expenseCategoriesCount,
  });

  /// % de lignes avec coût disponible (0..100), null si aucune vente.
  final double? costCoveragePercent;
  final DateTime? lastInventoryDate;
  final int negativeStocksCount;
  final int correctionsCount;
  final int expenseCategoriesCount;
}

/// Comparatif avec période précédente (même portion).
class ReportComparison {
  ReportComparison({
    required this.previousRevenue,
    required this.previousCogs,
    required this.previousGrossProfit,
    this.revenueChangePercent,
    this.cogsChangePercent,
    this.marginPointsChange,
  });

  final int previousRevenue;
  final int previousCogs;
  final int previousGrossProfit;
  final double? revenueChangePercent;
  final double? cogsChangePercent;
  final double? marginPointsChange;
}

/// Produit top par quantité ou bénéfice sur une période.
class TopProductProfit {
  TopProductProfit({
    required this.productId,
    required this.productName,
    required this.quantityScaled,
    required this.quantityScale,
    required this.revenue,
    required this.cogs,
    required this.profit,
    required this.unit,
  });

  final String productId;
  final String productName;
  final int quantityScaled;
  final int quantityScale;
  final int revenue;
  final int cogs;
  final int profit;
  final String unit;
}

/// Rapport de marge brute pour une période donnée.
class ProfitReport {
  ProfitReport({
    required this.start,
    required this.end,
    required this.revenue,
    required this.cogs,
    required this.grossProfit,
    this.marginPercent,
    required this.isEstimate,
    required this.sales,
    this.comparison,
    required this.dataQuality,
    this.topByQuantity = const [],
    this.topByProfit = const [],
  });

  final DateTime start;
  final DateTime end;
  final int revenue;
  final int cogs;
  final int grossProfit;
  final double? marginPercent;
  final bool isEstimate;
  final List<ProfitSaleLine> sales;
  final ReportComparison? comparison;
  final ReportDataQuality dataQuality;
  final List<TopProductProfit> topByQuantity;
  final List<TopProductProfit> topByProfit;
}

/// Erreurs métier du repository de reporting.
enum ReportError { databaseError }

/// Repository de reporting de marge.
class ProfitReportRepository {
  ProfitReportRepository(this._db);

  final AppDatabase _db;

  /// Construit le rapport de marge pour une période [start, end] inclusive.
  /// Inclut comparatif période précédente (même portion) et qualité des données.
  Future<AppResult<ProfitReport, ReportError>> getProfitReport({
    required String storeId,
    required DateTime start,
    required DateTime end,
  }) async {
    try {
      final current = await _buildForRange(storeId, start, end);

      // Période précédente : même durée, même portion (FINANCIAL_REPORTING.md)
      final duration = end.difference(start);
      final prevEnd = start.subtract(const Duration(days: 1));
      final prevStart = prevEnd.subtract(duration);
      final previous = await _buildForRange(storeId, prevStart, prevEnd);

      ReportComparison? comparison;
      if (previous.sales.isNotEmpty ||
          previous.revenue > 0 ||
          current.sales.isNotEmpty) {
        final revenueChange = previous.revenue == 0
            ? null
            : ((current.revenue - previous.revenue) / previous.revenue) * 100;
        final cogsChange = previous.cogs == 0
            ? null
            : ((current.cogs - previous.cogs) / previous.cogs) * 100;
        final marginPointsChange =
            (current.marginPercent != null && previous.marginPercent != null)
            ? current.marginPercent! - previous.marginPercent!
            : null;
        comparison = ReportComparison(
          previousRevenue: previous.revenue,
          previousCogs: previous.cogs,
          previousGrossProfit: previous.grossProfit,
          revenueChangePercent: revenueChange,
          cogsChangePercent: cogsChange,
          marginPointsChange: marginPointsChange,
        );
      }

      final dataQuality = await _buildDataQuality(storeId);

      return Success(
        ProfitReport(
          start: start,
          end: end,
          revenue: current.revenue,
          cogs: current.cogs,
          grossProfit: current.grossProfit,
          marginPercent: current.marginPercent,
          isEstimate: current.isEstimate,
          sales: current.sales,
          comparison: comparison,
          dataQuality: dataQuality,
          topByQuantity: current.topByQuantity,
          topByProfit: current.topByProfit,
        ),
      );
    } on Exception catch (_) {
      return const Failure(ReportError.databaseError);
    }
  }

  Future<ProfitReport> _buildForRange(
    String storeId,
    DateTime start,
    DateTime end,
  ) async {
    final startDay = DateTime.utc(start.year, start.month, start.day);
    final endExclusive = DateTime.utc(end.year, end.month, end.day).add(const Duration(days: 1));

    final allSales = await (_db.select(
      _db.sales,
    )..orderBy([(s) => OrderingTerm.desc(s.saleDate)])).get();
    final sales = allSales
        .where(
          (s) =>
              s.storeId == storeId &&
              s.status != 'cancelled' &&
              s.status != 'returned' &&
              !s.saleDate.toUtc().isBefore(startDay) &&
              s.saleDate.toUtc().isBefore(endExclusive),
        )
        .toList();

    final saleLines = sales.isEmpty
        ? const <SaleLine>[]
        : await (_db.select(
            _db.saleLines,
          )..where((l) => l.saleId.isIn(sales.map((s) => s.id)))).get();

    final productIdSet = saleLines.map((l) => l.productId).toSet();
    final products = await (_db.select(
      _db.products,
    )..where((p) => p.id.isIn(productIdSet))).get();
    final quantityScaleByProduct = {
      for (final p in products) p.id: p.quantityScale,
    };

    final saleLineIds = saleLines.map((l) => l.id).toSet();
    final allocations = await (_db.select(
      _db.saleBatchAllocations,
    )..where((a) => a.saleLineId.isIn(saleLineIds))).get();

    final allocationsBySaleLine = <String, List<SaleBatchAllocation>>{};
    for (final allocation in allocations) {
      allocationsBySaleLine
          .putIfAbsent(allocation.saleLineId, () => [])
          .add(allocation);
    }

    final reportSales = <ProfitSaleLine>[];
    var totalRevenue = 0;
    var totalCogs = 0;
    var isEstimate = false;

    for (final sale in sales) {
      final lines = saleLines.where((l) => l.saleId == sale.id);
      var saleRevenue = 0;
      var saleCogs = 0;
      var saleIsEstimate = false;

      for (final line in lines) {
        saleRevenue += line.lineTotalMinor;

        final lineAllocations = allocationsBySaleLine[line.id] ?? const [];
        final scale = quantityScaleByProduct[line.productId] ?? 1000;
        var lineCogs = 0;

        if (lineAllocations.isEmpty) {
          final snapshotCost = line.unitCostSnapshotMinor;
          if (snapshotCost == null) {
            saleIsEstimate = true;
          } else {
            lineCogs = (line.quantityScaled * snapshotCost) ~/ scale;
          }
        } else {
          for (final allocation in lineAllocations) {
            final cost = allocation.unitCostMinor;
            if (cost == null) {
              saleIsEstimate = true;
              continue;
            }
            lineCogs += (allocation.quantityAllocatedScaled * cost) ~/ scale;
          }
        }

        saleCogs += lineCogs;
      }

      final saleGrossProfit = saleRevenue - saleCogs;
      reportSales.add(
        ProfitSaleLine(
          saleId: sale.id,
          documentNumber: sale.documentNumber,
          saleDate: sale.saleDate,
          revenue: saleRevenue,
          cogs: saleCogs,
          grossProfit: saleGrossProfit,
          isEstimate: saleIsEstimate,
        ),
      );

      totalRevenue += saleRevenue;
      totalCogs += saleCogs;
      if (saleIsEstimate) isEstimate = true;
    }

    final grossProfit = totalRevenue - totalCogs;
    final marginPercent = totalRevenue > 0
        ? (grossProfit / totalRevenue) * 100
        : null;

    // Top produits par quantité et par bénéfice
    final byProduct = <String, _TopAcc>{};
    for (final line in saleLines) {
      final acc = byProduct.putIfAbsent(
        line.productId,
        () => _TopAcc(productId: line.productId),
      );
      acc.quantityScaled += line.quantityScaled;
      acc.revenue += line.lineTotalMinor;
      // cogs pour cette ligne
      final lineAllocs = allocationsBySaleLine[line.id] ?? const [];
      final scale = quantityScaleByProduct[line.productId] ?? 1000;
      if (lineAllocs.isEmpty) {
        final snap = line.unitCostSnapshotMinor;
        if (snap != null) acc.cogs += (line.quantityScaled * snap) ~/ scale;
      } else {
        for (final a in lineAllocs) {
          if (a.unitCostMinor != null) {
            acc.cogs += (a.quantityAllocatedScaled * a.unitCostMinor!) ~/ scale;
          }
        }
      }
    }
    // Enrichir avec noms/units
    final productById = {for (final p in products) p.id: p};
    final tops = byProduct.values.map((a) {
      final p = productById[a.productId];
      return TopProductProfit(
        productId: a.productId,
        productName: p?.name ?? a.productId,
        quantityScaled: a.quantityScaled,
        quantityScale: p?.quantityScale ?? 1000,
        revenue: a.revenue,
        cogs: a.cogs,
        profit: a.revenue - a.cogs,
        unit: p?.unit ?? '',
      );
    }).toList();
    tops.sort((a, b) => b.quantityScaled.compareTo(a.quantityScaled));
    final topByQty = tops.take(5).toList();
    tops.sort((a, b) => b.profit.compareTo(a.profit));
    final topByProfit = tops.take(5).toList();

    return ProfitReport(
      start: start,
      end: end,
      revenue: totalRevenue,
      cogs: totalCogs,
      grossProfit: grossProfit,
      marginPercent: marginPercent,
      isEstimate: isEstimate,
      sales: reportSales,
      topByQuantity: topByQty,
      topByProfit: topByProfit,
      dataQuality: ReportDataQuality(
        costCoveragePercent: null,
        lastInventoryDate: null,
        negativeStocksCount: 0,
        correctionsCount: 0,
        expenseCategoriesCount: 0,
      ),
    );
  }

  // ignore: unused_element
  static String _formatMoney(int minor) => 'Ar $minor';

  Future<ReportDataQuality> _buildDataQuality(String storeId) async {
    // Couverture coûts : % lignes du magasin avec coût disponible
    final storeSales = await (_db.select(
      _db.sales,
    )..where((s) => s.storeId.equals(storeId))).get();
    final storeSaleIds = storeSales.map((s) => s.id).toSet();
    final allSaleLines = storeSaleIds.isEmpty
        ? const <SaleLine>[]
        : await (_db.select(
            _db.saleLines,
          )..where((l) => l.saleId.isIn(storeSaleIds))).get();
    final allLineIds = allSaleLines.map((l) => l.id).toSet();
    final allAllocations = allLineIds.isEmpty
        ? const <SaleBatchAllocation>[]
        : await (_db.select(
            _db.saleBatchAllocations,
          )..where((a) => a.saleLineId.isIn(allLineIds))).get();
    final allocByLine = <String, List<SaleBatchAllocation>>{};
    for (final a in allAllocations) {
      allocByLine.putIfAbsent(a.saleLineId, () => []).add(a);
    }
    double? coverage;
    if (allSaleLines.isNotEmpty) {
      var withCost = 0;
      for (final line in allSaleLines) {
        final allocs = allocByLine[line.id] ?? const [];
        if (allocs.isNotEmpty) {
          if (allocs.any((a) => a.unitCostMinor != null)) withCost++;
        } else if (line.unitCostSnapshotMinor != null) {
          withCost++;
        }
      }
      coverage = (withCost / allSaleLines.length) * 100;
    }

    // Dernier inventaire
    DateTime? lastInventory;
    try {
      final counts =
          await (_db.select(_db.inventoryCounts)
                ..where((c) => c.storeId.equals(storeId))
                ..orderBy([(c) => OrderingTerm.desc(c.countDate)]))
              .get();
      if (counts.isNotEmpty) lastInventory = counts.first.countDate;
    } catch (_) {}

    // Stocks strictement négatifs (< 0)
    var negativeCount = 0;
    try {
      final products =
          await (_db.select(_db.products)..where(
                (p) => p.storeId.equals(storeId) & p.archived.equals(false),
              ))
              .get();
      final productIds = products.map((p) => p.id).toSet();
      if (productIds.isNotEmpty) {
        final movements = await (_db.select(
          _db.stockMovements,
        )..where((m) => m.storeId.equals(storeId) & m.productId.isIn(productIds))).get();
        final byProduct = <String, int>{};
        for (final m in movements) {
          byProduct[m.productId] =
              (byProduct[m.productId] ?? 0) + m.quantitySignedScaled;
        }
        for (final entry in byProduct.entries) {
          if (entry.value < 0) negativeCount++;
        }
      }
    } catch (_) {}

    // Corrections = audit inventory_adjust du magasin
    var corrections = 0;
    try {
      final audits = await (_db.select(
        _db.auditEvents,
      )..where((a) => a.storeId.equals(storeId) & a.action.equals('inventory_adjust'))).get();
      corrections = audits.length;
    } catch (_) {}

    // Catégories dépenses
    var expenseCats = 0;
    try {
      final cats = await (_db.select(
        _db.expenseCategories,
      )..where((c) => c.storeId.equals(storeId))).get();
      expenseCats = cats.length;
    } catch (_) {}

    return ReportDataQuality(
      costCoveragePercent: coverage,
      lastInventoryDate: lastInventory,
      negativeStocksCount: negativeCount,
      correctionsCount: corrections,
      expenseCategoriesCount: expenseCats,
    );
  }
}

class _TopAcc {
  _TopAcc({required this.productId});
  final String productId;
  int quantityScaled = 0;
  int revenue = 0;
  int cogs = 0;
}
