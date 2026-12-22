import 'dart:convert';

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
  offlineQuotaExhausted,
  offlineNotAuthorized,
  offlineAuthorizationExpired,
  forbiddenRole,
  saleNotFound,
  exceedsSoldQuantity,
  reasonRequired,
  databaseError,
  duplicateOperation,
}

/// Résultat détaillé d'une vente durable (écriture locale + file de synchro).
class DurableSaleOutcome {
  const DurableSaleOutcome({
    required this.saleId,
    required this.operationId,
    required this.documentNumber,
    required this.soldOffline,
    required this.queuedForSync,
  });

  final String saleId;
  final String operationId;
  final String documentNumber;
  final bool soldOffline;
  final bool queuedForSync;
}

/// Repository d'écriture unique pour les ventes, retours, paiements et écritures de caisse.
class SaleRepository {
  SaleRepository(this._db);

  final AppDatabase _db;

  /// Crée une vente à partir du panier et d'un paiement comptant.
  /// L'opération est atomique : allocation FEFO des lots, vente, lignes,
  /// allocations, mouvements de sortie, paiement, écriture de caisse,
  /// débit éventuel du quota hors ligne et entrée en file durable `sync_outbox`.
  /// [operationId] permet l'idempotence : si déjà présent, retourne l'id existant.
  Future<AppResult<String, SaleError>> createSaleFromCart({
    required String storeId,
    required List<CartLine> lines,
    required PaymentResult payment,
    String? operationId,
  }) async {
    final res = await createDurableSale(
      storeId: storeId,
      lines: lines,
      payment: payment,
      operationId: operationId,
    );
    return res.when(
      success: (outcome) => Success(outcome.saleId),
      failure: (err) => Failure(err),
    );
  }

  /// Version enrichie retournant l'identifiant d'opération et l'état de file durable.
  Future<AppResult<DurableSaleOutcome, SaleError>> createDurableSale({
    required String storeId,
    required List<CartLine> lines,
    required PaymentResult payment,
    String? operationId,
    bool soldOffline = false,
    bool enforceOfflineQuota = false,
  }) async {
    if (lines.isEmpty) return const Failure(SaleError.emptyCart);

    final now = TimeUtils.nowUtc();
    // L'identifiant d'opération est généré AVANT l'enregistrement et conservé pour tous les renvois.
    final opId = operationId ?? IdUtils.newOperationId();

    // Idempotence : requête répétée avec le même operationId
    final existing = await (_db.select(
      _db.sales,
    )..where((s) => s.operationId.equals(opId))).getSingleOrNull();
    if (existing != null) {
      return Success(
        DurableSaleOutcome(
          saleId: existing.id,
          operationId: opId,
          documentNumber: existing.documentNumber,
          soldOffline: soldOffline,
          queuedForSync: true,
        ),
      );
    }

    // Vérification des droits hors ligne et des quotas réservés lorsque la caisse vend hors ligne.
    final bool applyQuota = soldOffline || enforceOfflineQuota;
    if (applyQuota) {
      final authError = await _checkOfflineAuthorization(now);
      if (authError != null) return Failure(authError);

      final Map<String, int> qtyByProduct = {};
      for (final line in lines) {
        qtyByProduct[line.product.id] =
            (qtyByProduct[line.product.id] ?? 0) + line.quantityScaled;
      }

      for (final entry in qtyByProduct.entries) {
        final quota = await (_db.select(
          _db.offlineQuotas,
        )..where((q) => q.productId.equals(entry.key))).getSingleOrNull();
        final remaining = quota == null
            ? 0
            : (quota.allocatedScaled - quota.consumedScaled);
        if (remaining < entry.value) {
          return const Failure(SaleError.offlineQuotaExhausted);
        }
      }
    }

    final saleId = IdUtils.newId();
    final documentNumber = _documentNumber(saleId);
    final totalMinor = lines.fold(0, (sum, line) => sum + line.lineTotalMinor);
    final stockRepository = StockRepository(_db);

    // Pré-allocation FEFO pour vérifier le stock local (hors quotas purs sans lots locaux).
    final List<SaleLineAllocation> lineAllocations = [];
    for (final line in lines) {
      final allocationResult = await stockRepository.allocateFefo(
        productId: line.product.id,
        quantityScaled: line.quantityScaled,
      );
      if (allocationResult == null) {
        if (applyQuota) {
          // En mode caisse liée avec quota distribué par le serveur sans lots locaux détaillés,
          // le quota réservé fait autorité localement et le serveur alloue les lots FEFO à la synchro.
          lineAllocations.add(
            SaleLineAllocation(
              cartLine: line,
              batchAllocations: const [],
              unitCostSnapshotMinor: 0,
            ),
          );
          continue;
        }
        return const Failure(SaleError.insufficientStock);
      }
      final allocations = allocationResult.when(
        success: (value) => value,
        failure: (_) => null,
      );
      if (allocations == null) {
        return const Failure(SaleError.databaseError);
      }
      if (allocations.isEmpty && !applyQuota) {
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

    final outboxPayload = jsonEncode({
      'operationId': opId,
      'saleId': saleId,
      'documentNumber': documentNumber,
      'saleDate': now.toIso8601String(),
      'soldOffline': soldOffline,
      'cashAccountId': payment.cashAccountId,
      'paymentType': 'cash',
      'amountMinor': totalMinor,
      'lines': lines
          .map(
            (l) => {
              'productId': l.product.id,
              'productNameSnapshot': l.product.name,
              'quantityScaled': l.quantityScaled,
              'unitPriceMinor': l.unitPriceMinor,
              'lineTotalMinor': l.lineTotalMinor,
              'discountMinor': 0,
            },
          )
          .toList(),
    });

    try {
      await _db.transaction(() async {
        // Re-vérifie le quota dans la transaction atomique SQLite pour éviter toute course locale.
        if (applyQuota) {
          final Map<String, int> qtyByProduct = {};
          for (final line in lines) {
            qtyByProduct[line.product.id] =
                (qtyByProduct[line.product.id] ?? 0) + line.quantityScaled;
          }
          for (final entry in qtyByProduct.entries) {
            final quota = await (_db.select(
              _db.offlineQuotas,
            )..where((q) => q.productId.equals(entry.key))).getSingleOrNull();
            final remaining = quota == null
                ? 0
                : (quota.allocatedScaled - quota.consumedScaled);
            if (quota == null || remaining < entry.value) {
              throw _QuotaExhaustedException();
            }
            await (_db.update(
              _db.offlineQuotas,
            )..where((q) => q.productId.equals(entry.key))).write(
              OfflineQuotasCompanion(
                consumedScaled: Value(quota.consumedScaled + entry.value),
                updatedAtUtc: Value(now),
              ),
            );
          }
        }

        await _db
            .into(_db.sales)
            .insert(
              SalesCompanion.insert(
                id: saleId,
                storeId: storeId,
                documentNumber: documentNumber,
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

          if (lineAllocation.batchAllocations.isEmpty) {
            await _db
                .into(_db.stockMovements)
                .insert(
                  StockMovementsCompanion.insert(
                    id: IdUtils.newId(),
                    storeId: storeId,
                    productId: line.product.id,
                    batchId: const Value(null),
                    movementType: 'sale_out',
                    quantitySignedScaled: -line.quantityScaled,
                    unitCostMinor: const Value(null),
                    operationId: opId,
                    sourceId: Value(saleId),
                    movementDate: now,
                    createdAtUtc: now,
                  ),
                );
          } else {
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

        // File durable de synchronisation écrite dans la MÊME transaction SQLite.
        await _db
            .into(_db.syncOutbox)
            .insert(
              SyncOutboxCompanion.insert(
                id: IdUtils.newId(),
                operationId: opId,
                storeId: storeId,
                entityType: 'sale',
                entityId: saleId,
                payloadJson: outboxPayload,
                status: const Value('pending'),
                attempts: const Value(0),
                createdAtUtc: now,
                updatedAtUtc: now,
              ),
            );
      });

      return Success(
        DurableSaleOutcome(
          saleId: saleId,
          operationId: opId,
          documentNumber: documentNumber,
          soldOffline: soldOffline,
          queuedForSync: true,
        ),
      );
    } on _QuotaExhaustedException {
      return const Failure(SaleError.offlineQuotaExhausted);
    } on Exception catch (_) {
      return const Failure(SaleError.databaseError);
    }
  }

  /// Retour ou annulation d'une vente locale (réservé au rôle `owner`).
  /// Préserve la vente d'origine et crée des mouvements compensatoires idempotents.
  Future<AppResult<String, SaleError>> createReturnOrCancellation({
    required String storeId,
    required String saleId,
    required String actorRole,
    required String reason,
    required bool isCancel,
    String? actorUserId,
    String? operationId,
  }) async {
    if (actorRole != 'owner') return const Failure(SaleError.forbiddenRole);
    if (reason.trim().isEmpty) return const Failure(SaleError.reasonRequired);

    final opId = operationId ?? IdUtils.newOperationId();
    final now = TimeUtils.nowUtc();

    final existingAudit = await (_db.select(
      _db.auditEvents,
    )..where((e) => e.operationId.equals(opId))).getSingleOrNull();
    if (existingAudit != null) {
      return Success(existingAudit.entityId ?? saleId);
    }

    final sale = await (_db.select(
      _db.sales,
    )..where((s) => s.id.equals(saleId) & s.storeId.equals(storeId))).getSingleOrNull();
    if (sale == null) return const Failure(SaleError.saleNotFound);
    if (sale.status == 'cancelled' || sale.status == 'returned') {
      return const Failure(SaleError.exceedsSoldQuantity);
    }

    final saleLines = await (_db.select(
      _db.saleLines,
    )..where((l) => l.saleId.equals(saleId))).get();
    final salePayments = await (_db.select(
      _db.payments,
    )..where((p) => p.saleId.equals(saleId))).get();
    if (salePayments.isEmpty) return const Failure(SaleError.noCashAccount);

    try {
      await _db.transaction(() async {
        for (final line in saleLines) {
          final allocs = await (_db.select(
            _db.saleBatchAllocations,
          )..where((a) => a.saleLineId.equals(line.id))).get();
          if (allocs.isEmpty) {
            await _db
                .into(_db.stockMovements)
                .insert(
                  StockMovementsCompanion.insert(
                    id: IdUtils.newId(),
                    storeId: storeId,
                    productId: line.productId,
                    batchId: const Value(null),
                    movementType: isCancel ? 'cancel_in' : 'return_in',
                    quantitySignedScaled: line.quantityScaled,
                    unitCostMinor: Value(line.unitCostSnapshotMinor),
                    operationId: opId,
                    sourceId: Value(saleId),
                    movementDate: now,
                    createdAtUtc: now,
                  ),
                );
          } else {
            for (final alloc in allocs) {
              await _db
                  .into(_db.stockMovements)
                  .insert(
                    StockMovementsCompanion.insert(
                      id: IdUtils.newId(),
                      storeId: storeId,
                      productId: line.productId,
                      batchId: Value(alloc.batchId),
                      movementType: isCancel ? 'cancel_in' : 'return_in',
                      quantitySignedScaled: alloc.quantityAllocatedScaled,
                      unitCostMinor: Value(alloc.unitCostMinor),
                      operationId: opId,
                      sourceId: Value(saleId),
                      movementDate: now,
                      createdAtUtc: now,
                    ),
                  );
            }
          }
        }

        final cashAccountId = salePayments.first.cashAccountId;
        await _db
            .into(_db.payments)
            .insert(
              PaymentsCompanion.insert(
                id: IdUtils.newId(),
                saleId: saleId,
                cashAccountId: cashAccountId,
                paymentType: isCancel ? 'cancel_refund' : 'return_refund',
                amountMinor: -sale.netAmountMinor,
                paymentDate: now,
                createdAtUtc: now,
              ),
            );

        await _db
            .into(_db.cashLedgerEntries)
            .insert(
              CashLedgerEntriesCompanion.insert(
                id: IdUtils.newId(),
                cashAccountId: cashAccountId,
                entryType: isCancel ? 'sale_cancel_out' : 'sale_return_out',
                amountSignedMinor: -sale.netAmountMinor,
                sourceType: 'sale_return',
                sourceId: saleId,
                operationId: opId,
                entryDate: now,
                createdAtUtc: now,
              ),
            );

        await (_db.update(
          _db.sales,
        )..where((s) => s.id.equals(saleId))).write(
          SalesCompanion(status: Value(isCancel ? 'cancelled' : 'returned')),
        );

        await _db
            .into(_db.auditEvents)
            .insert(
              AuditEventsCompanion.insert(
                id: IdUtils.newId(),
                storeId: storeId,
                userId: Value(actorUserId),
                operationId: opId,
                action: isCancel ? 'sale_cancelled' : 'sale_returned',
                entityType: 'sale',
                entityId: Value(saleId),
                reason: Value(reason.trim()),
                createdAtUtc: now,
              ),
            );
      });
      return Success(saleId);
    } on Exception catch (_) {
      return const Failure(SaleError.databaseError);
    }
  }

  Future<SaleError?> _checkOfflineAuthorization(DateTime now) async {
    final settings = await (_db.select(_db.appSettings)..where(
          (s) => s.key.isIn(const [
            'register_can_sell_offline',
            'register_offline_expires_at',
            'register_pending_revocation',
            'register_revoked',
          ]),
        ))
        .get();
    final map = {for (final row in settings) row.key: row.value};
    if (map['register_revoked'] == 'true' ||
        map['register_pending_revocation'] == 'true') {
      return SaleError.offlineNotAuthorized;
    }
    if (map.containsKey('register_can_sell_offline') &&
        map['register_can_sell_offline'] != 'true') {
      return SaleError.offlineNotAuthorized;
    }
    final expiresRaw = map['register_offline_expires_at'];
    if (expiresRaw != null && expiresRaw.isNotEmpty) {
      final expiresAt = DateTime.tryParse(expiresRaw);
      if (expiresAt != null && !expiresAt.isAfter(now)) {
        return SaleError.offlineAuthorizationExpired;
      }
    }
    return null;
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

class _QuotaExhaustedException implements Exception {}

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
