import '../../../core/result.dart';
import '../../../core/time_utils.dart';
import '../../../database/app_database.dart';

/// Résumé de disponibilité d'un lot pour un produit.
class BatchAvailability {
  BatchAvailability({
    required this.batchId,
    required this.productId,
    this.lotNumber,
    this.expiryDate,
    required this.availableScaled,
    required this.unitCostMinor,
  });

  final String batchId;
  final String productId;
  final String? lotNumber;
  final DateTime? expiryDate;
  final int availableScaled;
  final int unitCostMinor;
}

/// Erreurs métier du repository de stock.
enum StockError { databaseError }

/// Repository en lecture/écriture append-only du stock par lots.
class StockRepository {
  StockRepository(this._db);

  final AppDatabase _db;

  /// Renvoie la disponibilité FEFO d'un produit : lots triés par
  /// expiration croissante puis date de réception croissante.
  Future<AppResult<List<BatchAvailability>, StockError>> getAvailableBatches(
    String productId,
  ) async {
    try {
      final today = TimeUtils.todayInZone('UTC');
      final movements = await (_db.select(
        _db.stockMovements,
      )..where((m) => m.productId.equals(productId))).get();

      final batchIds = movements
          .where((m) => m.batchId != null)
          .map((m) => m.batchId!)
          .toSet();

      if (batchIds.isEmpty) return const Success([]);

      final batches = await (_db.select(
        _db.stockBatches,
      )..where((b) => b.id.isIn(batchIds))).get();

      final Map<String, int> remainingByBatch = {};
      for (final movement in movements) {
        final batchId = movement.batchId;
        if (batchId == null) continue;
        remainingByBatch[batchId] =
            (remainingByBatch[batchId] ?? 0) + movement.quantitySignedScaled;
      }

      final List<BatchAvailability> available = [];
      for (final batch in batches) {
        final remaining = remainingByBatch[batch.id] ?? 0;
        if (remaining <= 0) continue;
        if (batch.expiryDate != null && batch.expiryDate!.isBefore(today)) {
          continue;
        }
        available.add(
          BatchAvailability(
            batchId: batch.id,
            productId: batch.productId,
            lotNumber: batch.lotNumber,
            expiryDate: batch.expiryDate,
            availableScaled: remaining,
            unitCostMinor: batch.unitCostMinor ?? 0,
          ),
        );
      }

      final receivedByBatch = {
        for (final batch in batches) batch.id: batch.receivedDate,
      };
      available.sort((a, b) {
        final aExpiry = a.expiryDate;
        final bExpiry = b.expiryDate;
        if (aExpiry != null && bExpiry != null) {
          final cmp = aExpiry.compareTo(bExpiry);
          if (cmp != 0) return cmp;
        } else if (aExpiry != null) {
          return -1;
        } else if (bExpiry != null) {
          return 1;
        }
        final aRec = receivedByBatch[a.batchId];
        final bRec = receivedByBatch[b.batchId];
        if (aRec != null && bRec != null) {
          final recCmp = aRec.compareTo(bRec);
          if (recCmp != 0) return recCmp;
        }
        return a.batchId.compareTo(b.batchId);
      });

      return Success(available);
    } on Exception catch (_) {
      return const Failure(StockError.databaseError);
    }
  }

  /// Renvoie la quantité totale disponible d'un produit (lots non expirés).
  Future<AppResult<int, StockError>> getAvailableQuantity(
    String productId,
  ) async {
    final batchesResult = await getAvailableBatches(productId);
    return batchesResult.when(
      success: (batches) =>
          Success(batches.fold(0, (sum, b) => sum + b.availableScaled)),
      failure: (error) => Failure(error),
    );
  }

  /// Alloue une quantité d'un produit selon FEFO et retourne les allocations
  /// lot par lot. Retourne null si le stock est insuffisant.
  Future<AppResult<List<SaleBatchAllocationInput>, StockError>?> allocateFefo({
    required String productId,
    required int quantityScaled,
  }) async {
    final batchesResult = await getAvailableBatches(productId);
    return batchesResult.when(
      success: (batches) {
        int remaining = quantityScaled;
        final allocations = <SaleBatchAllocationInput>[];
        for (final batch in batches) {
          if (remaining <= 0) break;
          final take = remaining <= batch.availableScaled
              ? remaining
              : batch.availableScaled;
          allocations.add(
            SaleBatchAllocationInput(
              batchId: batch.batchId,
              quantityScaled: take,
              unitCostMinor: batch.unitCostMinor,
            ),
          );
          remaining -= take;
        }
        if (remaining > 0) return null;
        return Success(allocations);
      },
      failure: (error) => Failure(error),
    );
  }
}

/// Donnée d'entrée pour une allocation de lot dans une vente.
class SaleBatchAllocationInput {
  SaleBatchAllocationInput({
    required this.batchId,
    required this.quantityScaled,
    required this.unitCostMinor,
  });

  final String batchId;
  final int quantityScaled;
  final int unitCostMinor;
}
