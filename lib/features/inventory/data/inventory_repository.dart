import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../core/id_utils.dart';
import '../../../core/result.dart';
import '../../../core/time_utils.dart';
import '../../../database/app_database.dart';

/// Ligne de comptage d'inventaire avec écart calculé.
class InventoryLineView {
  InventoryLineView({
    required this.id,
    required this.countId,
    required this.productId,
    required this.productName,
    required this.batchId,
    this.lotNumber,
    required this.countedQuantityScaled,
    this.expectedQuantityScaled,
    this.differenceScaled,
  });

  final String id;
  final String countId;
  final String productId;
  final String productName;
  final String? batchId;
  final String? lotNumber;
  final int countedQuantityScaled;
  final int? expectedQuantityScaled;
  final int? differenceScaled;
}

/// Vue d'un comptage d'inventaire.
class InventoryCountView {
  InventoryCountView({
    required this.id,
    required this.storeId,
    required this.countDate,
    required this.status,
    required this.lines,
  });

  final String id;
  final String storeId;
  final DateTime countDate;
  final String status;
  final List<InventoryLineView> lines;
}

/// Erreurs métier du repository d'inventaire.
enum InventoryError {
  databaseError,
  countNotFound,
  productNotFound,
  alreadyFinalized,
  negativeReasonRequired,
  stockNegativeNotAllowed,
}

/// Repository d'inventaire physique : comptages et ajustements de stock.
class InventoryRepository {
  InventoryRepository(this._db);

  final AppDatabase _db;

  /// Crée un comptage d'inventaire au statut `draft`.
  Future<AppResult<InventoryCountView, InventoryError>> createCount({
    required String storeId,
    required DateTime countDate,
  }) async {
    try {
      final id = IdUtils.newId();
      final now = TimeUtils.nowUtc();
      await _db
          .into(_db.inventoryCounts)
          .insert(
            InventoryCountsCompanion.insert(
              id: id,
              storeId: storeId,
              countDate: countDate,
              status: const Value('draft'),
              operationId: IdUtils.newOperationId(),
              createdAtUtc: now,
            ),
          );
      return Success(
        InventoryCountView(
          id: id,
          storeId: storeId,
          countDate: countDate,
          status: 'draft',
          lines: const [],
        ),
      );
    } on Exception catch (_) {
      return const Failure(InventoryError.databaseError);
    }
  }

  /// Récupère un comptage avec ses lignes et les quantités attendues.
  Future<AppResult<InventoryCountView, InventoryError>> getCount(
    String countId,
  ) async {
    try {
      final count = await (_db.select(
        _db.inventoryCounts,
      )..where((c) => c.id.equals(countId))).getSingleOrNull();
      if (count == null) return const Failure(InventoryError.countNotFound);

      final lines = await (_db.select(
        _db.inventoryCountLines,
      )..where((l) => l.inventoryCountId.equals(countId))).get();

      final productIds = lines.map((l) => l.productId).toSet();
      final products = await (_db.select(
        _db.products,
      )..where((p) => p.id.isIn(productIds))).get();
      final productNames = {for (final p in products) p.id: p.name};

      final batchIds = lines
          .where((l) => l.batchId != null)
          .map((l) => l.batchId!)
          .toSet();
      final batches = batchIds.isEmpty
          ? const <StockBatche>[]
          : await (_db.select(
              _db.stockBatches,
            )..where((b) => b.id.isIn(batchIds))).get();
      final lotNumbers = {for (final b in batches) b.id: b.lotNumber};

      final expectedByBatch = await _expectedQuantities(productIds);

      final lineViews = lines.map((line) {
        final expected = line.batchId != null
            ? expectedByBatch[line.batchId]
            : expectedByBatch[line.productId];
        final difference = line.countedQuantityScaled - (expected ?? 0);
        return InventoryLineView(
          id: line.id,
          countId: line.inventoryCountId,
          productId: line.productId,
          productName: productNames[line.productId] ?? 'Produit inconnu',
          batchId: line.batchId,
          lotNumber: line.batchId != null ? lotNumbers[line.batchId] : null,
          countedQuantityScaled: line.countedQuantityScaled,
          expectedQuantityScaled: expected,
          differenceScaled: difference,
        );
      }).toList();

      return Success(
        InventoryCountView(
          id: count.id,
          storeId: count.storeId,
          countDate: count.countDate,
          status: count.status,
          lines: lineViews,
        ),
      );
    } on Exception catch (_) {
      return const Failure(InventoryError.databaseError);
    }
  }

  /// Liste les comptages d'un magasin du plus récent au plus ancien.
  Future<AppResult<List<InventoryCountView>, InventoryError>> listCounts(
    String storeId,
  ) async {
    try {
      final counts =
          await (_db.select(_db.inventoryCounts)
                ..where((c) => c.storeId.equals(storeId))
                ..orderBy([(c) => OrderingTerm.desc(c.countDate)]))
              .get();

      final result = <InventoryCountView>[];
      for (final count in counts) {
        final view = await getCount(count.id);
        if (view.isSuccess) {
          result.add(view.value!);
        }
      }
      return Success(result);
    } on Exception catch (_) {
      return const Failure(InventoryError.databaseError);
    }
  }

  /// Ajoute ou remplace une ligne de comptage pour un produit/lot.
  Future<AppResult<void, InventoryError>> addLine({
    required String countId,
    required String productId,
    String? batchId,
    required int countedQuantityScaled,
  }) async {
    try {
      final count = await (_db.select(
        _db.inventoryCounts,
      )..where((c) => c.id.equals(countId))).getSingleOrNull();
      if (count == null) return const Failure(InventoryError.countNotFound);
      if (count.status == 'finalized') {
        return const Failure(InventoryError.alreadyFinalized);
      }

      final product = await (_db.select(
        _db.products,
      )..where((p) => p.id.equals(productId) & p.storeId.equals(count.storeId))).getSingleOrNull();
      if (product == null) return const Failure(InventoryError.productNotFound);

      final existing =
          await (_db.select(_db.inventoryCountLines)..where(
                (l) =>
                    l.inventoryCountId.equals(countId) &
                    l.productId.equals(productId) &
                    l.batchId.equalsNullable(batchId),
              ))
              .getSingleOrNull();

      final now = TimeUtils.nowUtc();
      if (existing == null) {
        await _db
            .into(_db.inventoryCountLines)
            .insert(
              InventoryCountLinesCompanion.insert(
                id: IdUtils.newId(),
                inventoryCountId: countId,
                productId: productId,
                batchId: Value(batchId),
                countedQuantityScaled: countedQuantityScaled,
                createdAtUtc: now,
              ),
            );
      } else {
        await (_db.update(
          _db.inventoryCountLines,
        )..where((l) => l.id.equals(existing.id))).write(
          InventoryCountLinesCompanion(
            countedQuantityScaled: Value(countedQuantityScaled),
          ),
        );
      }

      return const Success(null);
    } on Exception catch (_) {
      return const Failure(InventoryError.databaseError);
    }
  }

  /// Finalise le comptage et crée les mouvements d'ajustement.
  /// [reason] est obligatoire si au moins un écart est négatif (casse/vol/péremption).
  /// [operationId] optionnel pour idempotence.
  Future<AppResult<void, InventoryError>> finalizeCount(
    String countId, {
    String? reason,
    String? operationId,
  }) async {
    try {
      final countResult = await getCount(countId);
      if (countResult.isFailure) {
        return Failure(countResult.error!);
      }
      final count = countResult.value!;
      if (count.status == 'finalized') {
        return const Failure(InventoryError.alreadyFinalized);
      }

      final opId = operationId ?? IdUtils.newOperationId();
      if (operationId != null) {
        final existingAudit = await (_db.select(
          _db.auditEvents,
        )..where((a) => a.operationId.equals(opId))).getSingleOrNull();
        if (existingAudit != null) return const Success(null);
      }

      final hasNegative = count.lines.any((l) => (l.differenceScaled ?? 0) < 0);
      if (hasNegative && (reason == null || reason.trim().isEmpty)) {
        return const Failure(InventoryError.negativeReasonRequired);
      }

      // Vérifie qu'aucun ajustement ne rendrait le stock négatif (sans dérogation propriétaire)
      for (final line in count.lines) {
        final diff = line.differenceScaled ?? 0;
        if (diff < 0) {
          final expected = line.expectedQuantityScaled ?? 0;
          final counted = line.countedQuantityScaled;
          if (counted < 0) {
            return const Failure(InventoryError.stockNegativeNotAllowed);
          }
          // counted >=0 donc ok, mais on garde le check pour extensibilité
          if (expected + diff < 0) {
            return const Failure(InventoryError.stockNegativeNotAllowed);
          }
        }
      }

      final now = TimeUtils.nowUtc();

      await _db.transaction(() async {
        // Re-check status inside transaction to prevent concurrent double finalization.
        final liveCount = await (_db.select(
          _db.inventoryCounts,
        )..where((c) => c.id.equals(countId))).getSingleOrNull();
        if (liveCount == null) throw InventoryError.countNotFound;
        if (liveCount.status == 'finalized') throw InventoryError.alreadyFinalized;

        for (final line in count.lines) {
          final difference = line.differenceScaled ?? 0;
          if (difference == 0) continue;

          await _db
              .into(_db.stockMovements)
              .insert(
                StockMovementsCompanion.insert(
                  id: IdUtils.newId(),
                  storeId: count.storeId,
                  productId: line.productId,
                  batchId: Value(line.batchId),
                  movementType: 'inventory_adjustment',
                  quantitySignedScaled: difference,
                  operationId: opId,
                  sourceId: Value(countId),
                  movementDate: now,
                  createdAtUtc: now,
                ),
              );

          await _db
              .into(_db.auditEvents)
              .insert(
                AuditEventsCompanion.insert(
                  id: IdUtils.newId(),
                  storeId: count.storeId,
                  operationId: opId,
                  action: 'inventory_adjust',
                  entityType: 'inventory_count_line',
                  entityId: Value(line.id),
                  reason: Value(
                    reason?.trim().isEmpty == true ? null : reason?.trim(),
                  ),
                  detailsJson: Value(
                    jsonEncode({
                      'count_id': countId,
                      'product_id': line.productId,
                      'difference': difference,
                      'reason': reason,
                    }),
                  ),
                  createdAtUtc: now,
                ),
              );
        }

        await (_db.update(_db.inventoryCounts)
              ..where((c) => c.id.equals(countId)))
            .write(InventoryCountsCompanion(status: const Value('finalized')));
      });

      return const Success(null);
    } on InventoryError catch (e) {
      return Failure(e);
    } on Exception catch (_) {
      return const Failure(InventoryError.databaseError);
    }
  }

  Future<Map<String, int>> _expectedQuantities(Set<String> productIds) async {
    final result = <String, int>{};
    if (productIds.isEmpty) return result;

    final movements = await (_db.select(
      _db.stockMovements,
    )..where((m) => m.productId.isIn(productIds))).get();

    final productTotals = <String, int>{};
    final batchTotals = <String, int>{};

    for (final movement in movements) {
      productTotals[movement.productId] =
          (productTotals[movement.productId] ?? 0) +
          movement.quantitySignedScaled;
      final batchId = movement.batchId;
      if (batchId != null) {
        batchTotals[batchId] =
            (batchTotals[batchId] ?? 0) + movement.quantitySignedScaled;
      }
    }

    result.addAll(productTotals);
    result.addAll(batchTotals);
    return result;
  }
}
