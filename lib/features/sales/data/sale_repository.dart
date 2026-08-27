import 'package:drift/drift.dart';

import '../../../core/id_utils.dart';
import '../../../core/result.dart';
import '../../../core/time_utils.dart';
import '../../../database/app_database.dart';
import '../../stock/data/stock_repository.dart';
import '../domain/cart_model.dart';
import '../presentation/payment_dialog.dart';

/// Erreurs métier du repository des ventes.
enum SaleError {
  emptyCart,
  noCashAccount,
  insufficientStock,
  databaseError,
  duplicateOperation,
}

/// Repository d'écriture unique pour les ventes, paiements et écritures de caisse.
class SaleRepository {
  SaleRepository(this._db);

  final AppDatabase _db;

  /// Crée une vente à partir du panier et d'un paiement comptant.
  /// L'opération est atomique : allocation FEFO des lots, vente, lignes,
  /// allocations, mouvements de sortie, paiement et écriture de caisse.
  /// [operationId] permet l'idempotence : si déjà présent, retourne l'id existant.
  Future<AppResult<String, SaleError>> createSaleFromCart({
    required String storeId,
    required List<CartLine> lines,
    required PaymentResult payment,
    String? operationId,
  }) async {
    if (lines.isEmpty) return const Failure(SaleError.emptyCart);

    final now = TimeUtils.nowUtc();
    final opId = operationId ?? IdUtils.newOperationId();

    // Idempotence : requête répétée avec même operationId
    final existing = await (_db.select(
      _db.sales,
    )..where((s) => s.operationId.equals(opId))).getSingleOrNull();
    if (existing != null) return Success(existing.id);

    final saleId = IdUtils.newId();
    final totalMinor = lines.fold(0, (sum, line) => sum + line.lineTotalMinor);
    final stockRepository = StockRepository(_db);

    // Pré-allocation FEFO pour vérifier le stock avant d'écrire quoi que ce soit.
    final List<SaleLineAllocation> lineAllocations = [];
    for (final line in lines) {
      final allocationResult = await stockRepository.allocateFefo(
        productId: line.product.id,
        quantityScaled: line.quantityScaled,
      );
      if (allocationResult == null) {
        return const Failure(SaleError.insufficientStock);
      }
      final allocations = allocationResult.when(
        success: (value) => value,
        failure: (_) => null,
      );
      if (allocations == null) {
        return const Failure(SaleError.databaseError);
      }
      if (allocations.isEmpty) {
        return const Failure(SaleError.insufficientStock);
      }
      lineAllocations.add(
        SaleLineAllocation(
          cartLine: line,
          batchAllocations: allocations,
          unitCostSnapshotMinor: _weightedUnitCost(allocations),
        ),
      );
    }

    try {
      await _db.transaction(() async {
        await _db
            .into(_db.sales)
            .insert(
              SalesCompanion.insert(
                id: saleId,
                storeId: storeId,
                documentNumber: _documentNumber(saleId),
                operationId: opId,
                totalMinor: Value(totalMinor),
                netAmountMinor: Value(totalMinor),
                status: const Value('final'),
                saleDate: now,
                createdAtUtc: now,
              ),
            );

        for (final lineAllocation in lineAllocations) {
          final line = lineAllocation.cartLine;
          final saleLineId = IdUtils.newId();
          await _db
              .into(_db.saleLines)
              .insert(
                SaleLinesCompanion.insert(
                  id: saleLineId,
                  saleId: saleId,
                  productId: line.product.id,
                  productNameSnapshot: line.product.name,
                  quantityScaled: line.quantityScaled,
                  unitPriceMinor: line.unitPriceMinor,
                  lineTotalMinor: line.lineTotalMinor,
                  unitCostSnapshotMinor: Value(
                    lineAllocation.unitCostSnapshotMinor,
                  ),
                  createdAtUtc: now,
                ),
              );

          for (final allocation in lineAllocation.batchAllocations) {
            await _db
                .into(_db.saleBatchAllocations)
                .insert(
                  SaleBatchAllocationsCompanion.insert(
                    id: IdUtils.newId(),
                    saleLineId: saleLineId,
                    batchId: allocation.batchId,
                    quantityAllocatedScaled: allocation.quantityScaled,
                    unitCostMinor: Value(allocation.unitCostMinor),
                    createdAtUtc: now,
                  ),
                );

            await _db
                .into(_db.stockMovements)
                .insert(
                  StockMovementsCompanion.insert(
                    id: IdUtils.newId(),
                    storeId: storeId,
                    productId: line.product.id,
                    batchId: Value(allocation.batchId),
                    movementType: 'sale_out',
                    quantitySignedScaled: -allocation.quantityScaled,
                    unitCostMinor: Value(allocation.unitCostMinor),
                    operationId: opId,
                    sourceId: Value(saleId),
                    movementDate: now,
                    createdAtUtc: now,
                  ),
                );
          }
        }

        await _db
            .into(_db.payments)
            .insert(
              PaymentsCompanion.insert(
                id: IdUtils.newId(),
                saleId: saleId,
                cashAccountId: payment.cashAccountId,
                paymentType: 'cash',
                amountMinor: totalMinor,
                paymentDate: now,
                createdAtUtc: now,
              ),
            );

        await _db
            .into(_db.cashLedgerEntries)
            .insert(
              CashLedgerEntriesCompanion.insert(
                id: IdUtils.newId(),
                cashAccountId: payment.cashAccountId,
                entryType: 'sale_in',
                amountSignedMinor: totalMinor,
                sourceType: 'sale',
                sourceId: saleId,
                operationId: opId,
                entryDate: now,
                createdAtUtc: now,
              ),
            );
      });

      return Success(saleId);
    } on Exception catch (_) {
      return const Failure(SaleError.databaseError);
    }
  }

  int _weightedUnitCost(List<SaleBatchAllocationInput> allocations) {
    if (allocations.isEmpty) return 0;
    int totalQuantity = 0;
    int totalCost = 0;
    for (final allocation in allocations) {
      totalQuantity += allocation.quantityScaled;
      totalCost += allocation.unitCostMinor * allocation.quantityScaled;
    }
    if (totalQuantity == 0) return 0;
    return totalCost ~/ totalQuantity;
  }

  String _documentNumber(String saleId) {
    final suffix = saleId.replaceAll('-', '').substring(0, 8).toUpperCase();
    return 'V-$suffix';
  }
}

/// Allocation FEFO d'une ligne de vente.
class SaleLineAllocation {
  SaleLineAllocation({
    required this.cartLine,
    required this.batchAllocations,
    required this.unitCostSnapshotMinor,
  });

  final CartLine cartLine;
  final List<SaleBatchAllocationInput> batchAllocations;
  final int unitCostSnapshotMinor;
}
