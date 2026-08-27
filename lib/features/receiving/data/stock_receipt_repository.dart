import 'package:drift/drift.dart';

import '../../../core/id_utils.dart';
import '../../../core/result.dart';
import '../../../core/time_utils.dart';
import '../../../database/app_database.dart';
import '../domain/receiving_model.dart';

/// Erreurs métier du repository des réceptions de stock.
enum StockReceiptError {
  emptyReceipt,
  productNotFound,
  quantityInvalid,
  expiryRequired,
  expiryInvalid,
  documentNumberEmpty,
  duplicateOperation,
  databaseError,
}

/// Repository d'écriture unique pour les réceptions de stock.
/// Une réception crée atomiquement :
/// - un enregistrement `stock_receipts`
/// - ses `stock_receipt_lines`
/// - les `stock_batches` correspondants
/// - les `stock_movements` d'entrée.
class StockReceiptRepository {
  StockReceiptRepository(this._db);

  final AppDatabase _db;

  /// Enregistre une réception et ses mouvements de stock associés.
  /// [operationId] optionnel pour idempotence.
  Future<AppResult<String, StockReceiptError>> createReceipt(
    ReceivingInput input, {
    String? operationId,
  }) async {
    if (input.lines.isEmpty) {
      return const Failure(StockReceiptError.emptyReceipt);
    }

    final documentNumber = input.documentNumber?.trim();
    if (documentNumber == null || documentNumber.isEmpty) {
      return const Failure(StockReceiptError.documentNumberEmpty);
    }

    final opId = operationId ?? IdUtils.newOperationId();
    final existing = await (_db.select(
      _db.stockReceipts,
    )..where((r) => r.operationId.equals(opId))).getSingleOrNull();
    if (existing != null) return Success(existing.id);

    final validation = await _validate(input);
    if (validation != null) return Failure(validation);

    final now = TimeUtils.nowUtc();
    final receiptId = IdUtils.newId();

    try {
      await _db.transaction(() async {
        await _db
            .into(_db.stockReceipts)
            .insert(
              StockReceiptsCompanion.insert(
                id: receiptId,
                storeId: input.storeId,
                supplierId: Value(input.supplierId),
                documentNumber: documentNumber,
                operationId: opId,
                receiptDate: input.receiptDate,
                createdAtUtc: now,
              ),
            );

        for (final line in input.lines) {
          final batchId = IdUtils.newId();
          await _db
              .into(_db.stockBatches)
              .insert(
                StockBatchesCompanion.insert(
                  id: batchId,
                  productId: line.product.id,
                  lotNumber: Value(line.lotNumber?.trim()),
                  expiryDate: Value(line.expiryDate),
                  receivedDate: input.receiptDate,
                  unitCostMinor: Value(line.unitCost.minor),
                  supplierId: Value(input.supplierId),
                  createdAtUtc: now,
                ),
              );

          final receiptLineId = IdUtils.newId();
          await _db
              .into(_db.stockReceiptLines)
              .insert(
                StockReceiptLinesCompanion.insert(
                  id: receiptLineId,
                  receiptId: receiptId,
                  productId: line.product.id,
                  batchId: batchId,
                  quantityReceivedScaled: line.quantityScaled,
                  unitCostMinor: Value(line.unitCost.minor),
                  createdAtUtc: now,
                ),
              );

          await _db
              .into(_db.stockMovements)
              .insert(
                StockMovementsCompanion.insert(
                  id: IdUtils.newId(),
                  storeId: input.storeId,
                  productId: line.product.id,
                  batchId: Value(batchId),
                  movementType: 'receipt_in',
                  quantitySignedScaled: line.quantityScaled,
                  unitCostMinor: Value(line.unitCost.minor),
                  operationId: opId,
                  sourceId: Value(receiptId),
                  movementDate: input.receiptDate,
                  createdAtUtc: now,
                ),
              );
        }
      });

      return Success(receiptId);
    } on Exception catch (_) {
      return const Failure(StockReceiptError.databaseError);
    }
  }

  Future<StockReceiptError?> _validate(ReceivingInput input) async {
    for (final line in input.lines) {
      final product =
          await (_db.select(_db.products)..where(
                (p) =>
                    p.id.equals(line.product.id) &
                    p.storeId.equals(input.storeId) &
                    p.archived.equals(false),
              ))
              .getSingleOrNull();
      if (product == null) {
        return StockReceiptError.productNotFound;
      }

      if (line.quantityScaled <= 0) {
        return StockReceiptError.quantityInvalid;
      }

      if (product.trackExpiry) {
        if (line.expiryDate == null) {
          return StockReceiptError.expiryRequired;
        }
        final today = TimeUtils.todayInZone('UTC');
        final expiry = DateTime(
          line.expiryDate!.year,
          line.expiryDate!.month,
          line.expiryDate!.day,
        );
        if (expiry.isBefore(today)) {
          return StockReceiptError.expiryInvalid;
        }
      }
    }

    return null;
  }
}
