import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/core/id_utils.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/sales/data/sale_repository.dart';
import 'package:tsenako/features/sales/domain/cart_model.dart';
import 'package:tsenako/features/sales/presentation/payment_dialog.dart';
import 'package:tsenako/features/sync/data/register_sync_service.dart';

void main() {
  group('Lots 1, 2, 3, 5 — Vente durable, synchro idempotente, redémarrage et quotas', () {
    late Directory tempDir;
    late File dbFile;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('tsenako_sync_test_');
      dbFile = File('${tempDir.path}/register.sqlite');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    Future<({String storeId, String accountId, Product product})> seedStore(
      AppDatabase db, {
      int quotaScaled = 5000,
    }) async {
      final now = TimeUtils.nowUtc();
      final storeId = IdUtils.newId();
      final accountId = IdUtils.newId();
      final productId = IdUtils.newId();

      await db.into(db.stores).insert(
            StoresCompanion.insert(
              id: storeId,
              name: 'Magasin Fictif Sync',
              createdAtUtc: now,
              updatedAtUtc: now,
            ),
          );
      await db.into(db.cashAccounts).insert(
            CashAccountsCompanion.insert(
              id: accountId,
              storeId: storeId,
              name: 'Caisse Principale',
              accountType: 'cash',
              createdAtUtc: now,
            ),
          );
      await db.into(db.products).insert(
            ProductsCompanion.insert(
              id: productId,
              storeId: storeId,
              internalCode: 'RIZ-01',
              name: 'Riz 1kg',
              unit: 'kg',
              quantityScale: const Value(1000),
              salePriceMinor: 4500,
              createdAtUtc: now,
              updatedAtUtc: now,
            ),
          );
      await db.into(db.offlineQuotas).insert(
            OfflineQuotasCompanion.insert(
              productId: productId,
              storeId: storeId,
              allocatedScaled: Value(quotaScaled),
              consumedScaled: const Value(0),
              updatedAtUtc: now,
            ),
          );

      final product = await (db.select(db.products)
            ..where((p) => p.id.equals(productId)))
          .getSingle();
      return (storeId: storeId, accountId: accountId, product: product);
    }

    test(
      'Critère Lots 1-2 : vente hors ligne atomique -> redémarrage SQLite -> réponse serveur perdue -> renvoi idempotent -> nouveau prix sans altérer la vente passée',
      () async {
        // 1. Ouverture initiale de la caisse SQLite sur fichier réel
        var db = AppDatabase(NativeDatabase(dbFile));
        final seeded = await seedStore(db, quotaScaled: 2000);
        var sync = RegisterSyncService(
          db,
          transport: ({
            required method,
            required uri,
            required headers,
            body,
          }) async =>
              throw const SocketException('Réseau coupé'),
        );
        await sync.configureRegister(
          serverBaseUrl: 'http://127.0.0.1:3099',
          registerToken: 'tok_test_register_0123456789abcdef',
          storeId: seeded.storeId,
          canSellOnline: true,
          canSellOffline: true,
          offlineAuthExpiresAt: TimeUtils.nowUtc().add(const Duration(hours: 8)),
        );

        // 2. Enregistrement d'une vente pendant la coupure réseau
        final repo = SaleRepository(db);
        final saleResult = await repo.createDurableSale(
          storeId: seeded.storeId,
          lines: [
            CartLine(product: seeded.product, quantityScaled: 1000),
          ],
          payment: PaymentResult(
            cashAccountId: seeded.accountId,
            tenderedMinor: 5000,
          ),
          soldOffline: true,
          enforceOfflineQuota: true,
        );
        expect(saleResult.isSuccess, isTrue);
        final outcome = saleResult.value!;
        expect(outcome.queuedForSync, isTrue);

        // Tentative de synchro pendant la coupure : l'opération reste en pending
        final offlineReport = await sync.pushPendingOperations();
        expect(offlineReport.online, isFalse);
        expect((await sync.getStatus()).pendingCount, 1);

        // 3. Fermeture et REDÉMARRAGE complet de la caisse (nouveau handle SQLite)
        await db.close();
        db = AppDatabase(NativeDatabase(dbFile));

        // Serveur simulé en mémoire vérifiant idempotence et simulant 1 réponse perdue
        final committedByOpId = <String, Map<String, dynamic>>{};
        int serverCommitCount = 0;
        bool dropFirstAck = true;

        sync = RegisterSyncService(
          db,
          transport: ({
            required method,
            required uri,
            required headers,
            body,
          }) async {
            if (uri.path == '/api/registers/sync/push') {
              final req = jsonDecode(body!) as Map<String, dynamic>;
              final ops = (req['operations'] as List).cast<Map<String, dynamic>>();
              final results = <Map<String, dynamic>>[];
              for (final op in ops) {
                final opId = op['operationId'] as String;
                if (committedByOpId.containsKey(opId)) {
                  results.add({
                    'operationId': opId,
                    'status': 'acked',
                    'duplicate': true,
                    'saleId': committedByOpId[opId]!['saleId'],
                  });
                } else {
                  serverCommitCount++;
                  committedByOpId[opId] = op;
                  results.add({
                    'operationId': opId,
                    'status': 'acked',
                    'duplicate': false,
                    'saleId': op['saleId'],
                  });
                }
              }
              if (dropFirstAck) {
                dropFirstAck = false;
                throw const SocketException('Réponse serveur perdue après commit');
              }
              return SyncHttpResponse(
                statusCode: 200,
                body: jsonEncode({'results': results}),
              );
            }

            if (uri.path == '/api/registers/sync/pull') {
              // Nouveau prix validé sur le serveur (6000 Ar au lieu de 4500 Ar)
              return SyncHttpResponse(
                statusCode: 200,
                body: jsonEncode({
                  'store': {
                    'id': seeded.storeId,
                    'name': 'Magasin Fictif Sync',
                    'currencyCode': 'MGA',
                    'locale': 'fr',
                    'timezone': 'UTC',
                    'catalogVersion': 2,
                  },
                  'register': {
                    'id': 'reg-1',
                    'name': 'Caisse 1',
                    'active': true,
                    'canSellOnline': true,
                    'canSellOffline': true,
                    'offlineAuthExpiresAt': TimeUtils.nowUtc()
                        .add(const Duration(hours: 8))
                        .toIso8601String(),
                    'pendingRevocationAt': null,
                    'revokedAt': null,
                  },
                  'cashAccounts': [
                    {
                      'id': seeded.accountId,
                      'name': 'Caisse Principale',
                      'accountType': 'cash',
                      'openingBalanceMinor': 0,
                    },
                  ],
                  'products': [
                    {
                      'id': seeded.product.id,
                      'internalCode': 'RIZ-01',
                      'name': 'Riz 1kg',
                      'unit': 'kg',
                      'quantityScale': 1000,
                      'salePriceMinor': 6000,
                      'minStockScaled': 1000,
                      'trackExpiry': false,
                      'archived': false,
                      'syncVersion': 2,
                      'updatedAtUtc': TimeUtils.nowUtc().toIso8601String(),
                      'barcodes': [],
                    },
                  ],
                  'quotas': [
                    {
                      'productId': seeded.product.id,
                      'allocatedScaled': 2000,
                      'consumedOfflineScaled': 1000,
                      'remainingScaled': 1000,
                      'version': 2,
                    },
                  ],
                  'cursor': {'version': 2, 'id': '', 'hasMore': false},
                }),
              );
            }
            return const SyncHttpResponse(statusCode: 404, body: '{}');
          },
        );

        // Vérifie que l'opération survit au redémarrage avec le même operationId
        final unackedAfterRestart = await sync.listUnackedOperations();
        expect(unackedAfterRestart.length, 1);
        expect(unackedAfterRestart.first.operationId, outcome.operationId);

        // 4. Reconnexion + réponse serveur perdue après commit
        final lostAckReport = await sync.pushPendingOperations();
        expect(lostAckReport.online, isFalse);
        expect(serverCommitCount, 1);
        expect((await sync.getStatus()).pendingCount, 1);

        // 5. Renvoi automatique : même operationId -> 1 seule vente côté serveur, acquittée localement
        final retryReport = await sync.syncNow();
        expect(retryReport.online, isTrue);
        expect(retryReport.ackedCount, 1);
        expect(serverCommitCount, 1);
        expect((await sync.getStatus()).pendingCount, 0);

        // 6. Vérifie que le nouveau prix (6000 Ar) est arrivé SANS altérer la vente passée (4500 Ar)
        final updatedProduct = await (db.select(db.products)
              ..where((p) => p.id.equals(seeded.product.id)))
            .getSingle();
        expect(updatedProduct.salePriceMinor, 6000);

        final pastLine = await (db.select(db.saleLines)
              ..where((l) => l.saleId.equals(outcome.saleId)))
            .getSingle();
        expect(pastLine.unitPriceMinor, 4500);
        expect(pastLine.lineTotalMinor, 4500);

        await db.close();
      },
    );

    test(
      'Quotas hors ligne, expiration, conflit visible et contrôle de rôle sur retour',
      () async {
        final db = AppDatabase.inMemory();
        final seeded = await seedStore(db, quotaScaled: 2000);
        final sync = RegisterSyncService(
          db,
          transport: ({
            required method,
            required uri,
            required headers,
            body,
          }) async {
            final req = jsonDecode(body!) as Map<String, dynamic>;
            final op = (req['operations'] as List).first as Map<String, dynamic>;
            return SyncHttpResponse(
              statusCode: 409,
              body: jsonEncode({
                'results': [
                  {
                    'operationId': op['operationId'],
                    'status': 'conflict',
                    'error': 'operation_conflict',
                  },
                ],
              }),
            );
          },
        );
        await sync.configureRegister(
          serverBaseUrl: 'http://127.0.0.1:3099',
          registerToken: 'tok_test_quota_0123456789abcdef',
          storeId: seeded.storeId,
          canSellOffline: true,
          offlineAuthExpiresAt: TimeUtils.nowUtc().add(const Duration(hours: 2)),
        );

        final repo = SaleRepository(db);

        // Quota de 2 unités : vente de 2 passe, tentative de 1 supplémentaire -> offlineQuotaExhausted
        final okSale = await repo.createDurableSale(
          storeId: seeded.storeId,
          lines: [CartLine(product: seeded.product, quantityScaled: 2000)],
          payment: PaymentResult(cashAccountId: seeded.accountId, tenderedMinor: 9000),
          soldOffline: true,
          enforceOfflineQuota: true,
        );
        expect(okSale.isSuccess, isTrue);

        final overQuota = await repo.createDurableSale(
          storeId: seeded.storeId,
          lines: [CartLine(product: seeded.product, quantityScaled: 1000)],
          payment: PaymentResult(cashAccountId: seeded.accountId, tenderedMinor: 4500),
          soldOffline: true,
          enforceOfflineQuota: true,
        );
        expect(overQuota.isFailure, isTrue);
        expect(overQuota.error, SaleError.offlineQuotaExhausted);

        // Conflit serveur conservé visible dans l'outbox (jamais effacé silencieusement)
        final conflictReport = await sync.pushPendingOperations();
        expect(conflictReport.conflictCount, 1);
        final unacked = await sync.listUnackedOperations();
        expect(unacked.length, 1);
        expect(unacked.first.status, 'conflict');
        expect(unacked.first.lastError, 'operation_conflict');

        // Expiration de l'autorisation hors ligne bloque toute nouvelle vente hors ligne
        await sync.configureRegister(
          serverBaseUrl: 'http://127.0.0.1:3099',
          registerToken: 'tok_test_quota_0123456789abcdef',
          storeId: seeded.storeId,
          canSellOffline: true,
          offlineAuthExpiresAt: TimeUtils.nowUtc().subtract(const Duration(minutes: 5)),
        );
        final expiredSale = await repo.createDurableSale(
          storeId: seeded.storeId,
          lines: [CartLine(product: seeded.product, quantityScaled: 1000)],
          payment: PaymentResult(cashAccountId: seeded.accountId, tenderedMinor: 4500),
          soldOffline: true,
          enforceOfflineQuota: true,
        );
        expect(expiredSale.isFailure, isTrue);
        expect(expiredSale.error, SaleError.offlineAuthorizationExpired);

        // Lot 5 : un caissier sans droit ne peut pas exécuter un retour ; le gérant oui
        final cashierReturn = await repo.createReturnOrCancellation(
          storeId: seeded.storeId,
          saleId: okSale.value!.saleId,
          actorRole: 'cashier',
          reason: 'Erreur client',
          isCancel: false,
        );
        expect(cashierReturn.isFailure, isTrue);
        expect(cashierReturn.error, SaleError.forbiddenRole);

        final ownerReturn = await repo.createReturnOrCancellation(
          storeId: seeded.storeId,
          saleId: okSale.value!.saleId,
          actorRole: 'owner',
          reason: 'Retour article défectueux',
          isCancel: false,
        );
        expect(ownerReturn.isSuccess, isTrue);

        await db.close();
      },
    );
  });
}
