import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/core/id_utils.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/reports/data/profit_report_repository.dart';

void main() {
  group('ProfitReportRepository', () {
    late AppDatabase db;
    late ProfitReportRepository repository;
    late String storeId;
    late String cashAccountId;
    late String productId;
    late DateTime today;

    setUp(() async {
      db = AppDatabase.inMemory();
      repository = ProfitReportRepository(db);
      storeId = IdUtils.newId();
      cashAccountId = IdUtils.newId();
      productId = IdUtils.newId();
      today = TimeUtils.todayInZone('UTC');
      final now = TimeUtils.nowUtc();

      await db
          .into(db.stores)
          .insert(
            StoresCompanion.insert(
              id: storeId,
              name: 'Magasin test',
              createdAtUtc: now,
              updatedAtUtc: now,
            ),
          );

      await db
          .into(db.cashAccounts)
          .insert(
            CashAccountsCompanion.insert(
              id: cashAccountId,
              storeId: storeId,
              name: 'Caisse',
              accountType: 'cash',
              createdAtUtc: now,
            ),
          );

      await db
          .into(db.products)
          .insert(
            ProductsCompanion.insert(
              id: productId,
              storeId: storeId,
              internalCode: 'RIZ-1KG',
              name: 'Riz 1kg',
              unit: 'kg',
              quantityScale: const Value(1000),
              salePriceMinor: 5000,
              createdAtUtc: now,
              updatedAtUtc: now,
            ),
          );
    });

    tearDown(() async {
      await db.close();
    });

    Future<void> createSale({
      required int quantityScaled,
      required int lineTotalMinor,
      int? unitCostSnapshotMinor,
      List<SaleBatchAllocation>? allocations,
    }) async {
      final now = TimeUtils.nowUtc();
      final saleId = IdUtils.newId();
      final operationId = IdUtils.newOperationId();
      final saleLineId = IdUtils.newId();

      await db
          .into(db.sales)
          .insert(
            SalesCompanion.insert(
              id: saleId,
              storeId: storeId,
              documentNumber: 'V-$saleId',
              operationId: operationId,
              totalMinor: Value(lineTotalMinor),
              netAmountMinor: Value(lineTotalMinor),
              saleDate: now,
              createdAtUtc: now,
            ),
          );

      await db
          .into(db.saleLines)
          .insert(
            SaleLinesCompanion.insert(
              id: saleLineId,
              saleId: saleId,
              productId: productId,
              productNameSnapshot: 'Riz 1kg',
              quantityScaled: quantityScaled,
              unitPriceMinor: lineTotalMinor,
              lineTotalMinor: lineTotalMinor,
              unitCostSnapshotMinor: Value(unitCostSnapshotMinor),
              createdAtUtc: now,
            ),
          );

      if (allocations != null) {
        for (final allocation in allocations) {
          await db
              .into(db.saleBatchAllocations)
              .insert(
                SaleBatchAllocationsCompanion.insert(
                  id: IdUtils.newId(),
                  saleLineId: saleLineId,
                  batchId: allocation.batchId,
                  quantityAllocatedScaled: allocation.quantityAllocatedScaled,
                  unitCostMinor: Value(allocation.unitCostMinor),
                  createdAtUtc: now,
                ),
              );
        }
      }

      await db
          .into(db.payments)
          .insert(
            PaymentsCompanion.insert(
              id: IdUtils.newId(),
              saleId: saleId,
              cashAccountId: cashAccountId,
              paymentType: 'cash',
              amountMinor: lineTotalMinor,
              paymentDate: now,
              createdAtUtc: now,
            ),
          );

      await db
          .into(db.cashLedgerEntries)
          .insert(
            CashLedgerEntriesCompanion.insert(
              id: IdUtils.newId(),
              cashAccountId: cashAccountId,
              entryType: 'sale_in',
              amountSignedMinor: lineTotalMinor,
              sourceType: 'sale',
              sourceId: saleId,
              operationId: operationId,
              entryDate: now,
              createdAtUtc: now,
            ),
          );
    }

    test('calcule la marge brute avec coût connu', () async {
      final batchId = IdUtils.newId();
      final now = TimeUtils.nowUtc();
      await db
          .into(db.stockBatches)
          .insert(
            StockBatchesCompanion.insert(
              id: batchId,
              productId: productId,
              receivedDate: now,
              createdAtUtc: now,
            ),
          );

      await createSale(
        quantityScaled: 2000,
        lineTotalMinor: 10000,
        allocations: [
          SaleBatchAllocation(
            batchId: batchId,
            quantityAllocatedScaled: 2000,
            unitCostMinor: 3500,
          ),
        ],
      );

      final result = await repository.getProfitReport(
        storeId: storeId,
        start: today,
        end: today,
      );

      expect(result.isSuccess, isTrue);
      final report = result.value!;
      expect(report.revenue, 10000);
      // COGS = 2 kg * 3500 Ar/kg = 7000 Ar.
      expect(report.cogs, 7000);
      expect(report.grossProfit, 3000);
      expect(report.marginPercent, closeTo(30.0, 0.01));
      expect(report.isEstimate, isFalse);
    });

    test('marque le rapport comme estimé si le coût manque', () async {
      await createSale(quantityScaled: 1000, lineTotalMinor: 5000);

      final result = await repository.getProfitReport(
        storeId: storeId,
        start: today,
        end: today,
      );

      expect(result.isSuccess, isTrue);
      final report = result.value!;
      expect(report.revenue, 5000);
      expect(report.cogs, 0);
      expect(report.grossProfit, 5000);
      expect(report.isEstimate, isTrue);
    });

    test('retourne des totaux à zéro sans vente', () async {
      final result = await repository.getProfitReport(
        storeId: storeId,
        start: today,
        end: today,
      );

      expect(result.isSuccess, isTrue);
      final report = result.value!;
      expect(report.revenue, 0);
      expect(report.cogs, 0);
      expect(report.grossProfit, 0);
      expect(report.marginPercent, isNull);
      expect(report.sales, isEmpty);
    });
  });
}

class SaleBatchAllocation {
  SaleBatchAllocation({
    required this.batchId,
    required this.quantityAllocatedScaled,
    required this.unitCostMinor,
  });

  final String batchId;
  final int quantityAllocatedScaled;
  final int unitCostMinor;
}
