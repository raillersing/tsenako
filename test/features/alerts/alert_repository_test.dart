import 'dart:convert';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/core/id_utils.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/alerts/data/alert_repository.dart';

void main() {
  group('AlertRepository', () {
    late AppDatabase db;
    late AlertRepository repository;
    late String storeId;
    late String ownerId;
    late String productId;

    setUp(() async {
      db = AppDatabase.inMemory();
      repository = AlertRepository(db);
      storeId = IdUtils.newId();
      ownerId = IdUtils.newId();
      productId = IdUtils.newId();

      final now = TimeUtils.nowUtc();
      final today = TimeUtils.todayInZone('UTC');

      await db
          .into(db.stores)
          .insert(
            StoresCompanion.insert(
              id: storeId,
              name: 'Magasin test',
              expiryThresholdsJson: Value(jsonEncode([3, 7, 14, 30])),
              createdAtUtc: now,
              updatedAtUtc: now,
            ),
          );

      await db
          .into(db.localUsers)
          .insert(
            LocalUsersCompanion.insert(
              id: ownerId,
              storeId: storeId,
              displayName: 'Propriétaire',
              role: 'owner',
              active: const Value(true),
              createdAtUtc: now,
              updatedAtUtc: now,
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
              salePriceMinor: 4500,
              minStockScaled: const Value(5000),
              trackExpiry: const Value(true),
              createdAtUtc: now,
              updatedAtUtc: now,
            ),
          );

      // Lot expirant dans 3 jours avec 10 kg disponibles.
      final batchId = IdUtils.newId();
      await db
          .into(db.stockBatches)
          .insert(
            StockBatchesCompanion.insert(
              id: batchId,
              productId: productId,
              lotNumber: const Value('LOT-A'),
              expiryDate: Value(today.add(const Duration(days: 3))),
              receivedDate: now,
              createdAtUtc: now,
            ),
          );

      await db
          .into(db.stockMovements)
          .insert(
            StockMovementsCompanion.insert(
              id: IdUtils.newId(),
              storeId: storeId,
              productId: productId,
              batchId: Value(batchId),
              movementType: 'receipt_in',
              quantitySignedScaled: 10000,
              operationId: IdUtils.newOperationId(),
              movementDate: now,
              createdAtUtc: now,
            ),
          );
    });

    tearDown(() async {
      await db.close();
    });

    test('détecte une alerte de péremption à 3 jours', () async {
      final result = await repository.getAlerts(storeId, ownerId);

      expect(result.isSuccess, isTrue);
      final alerts = result.value!;
      expect(alerts.length, 1);
      expect(alerts.first.type, AlertType.expiry3d);
      expect(alerts.first.title, 'Riz 1kg');
    });

    test('détecte une alerte de stock faible', () async {
      // Diminuer le stock à 4 kg (< seuil 5 kg).
      final batchId = (await db.select(db.stockBatches).get()).first.id;
      final now = TimeUtils.nowUtc();
      await db
          .into(db.stockMovements)
          .insert(
            StockMovementsCompanion.insert(
              id: IdUtils.newId(),
              storeId: storeId,
              productId: productId,
              batchId: Value(batchId),
              movementType: 'sale_out',
              quantitySignedScaled: -6000,
              operationId: IdUtils.newOperationId(),
              movementDate: now,
              createdAtUtc: now,
            ),
          );

      final result = await repository.getAlerts(storeId, ownerId);

      expect(result.isSuccess, isTrue);
      final alerts = result.value!;
      expect(alerts.any((a) => a.type == AlertType.lowStock), isTrue);
    });

    test('détecte une alerte de rupture de stock', () async {
      // Vider le lot.
      final batchId = (await db.select(db.stockBatches).get()).first.id;
      final now = TimeUtils.nowUtc();
      await db
          .into(db.stockMovements)
          .insert(
            StockMovementsCompanion.insert(
              id: IdUtils.newId(),
              storeId: storeId,
              productId: productId,
              batchId: Value(batchId),
              movementType: 'sale_out',
              quantitySignedScaled: -10000,
              operationId: IdUtils.newOperationId(),
              movementDate: now,
              createdAtUtc: now,
            ),
          );

      final result = await repository.getAlerts(storeId, ownerId);

      expect(result.isSuccess, isTrue);
      final alerts = result.value!;
      expect(alerts.any((a) => a.type == AlertType.outOfStock), isTrue);
    });

    test('masque une alerte acquittée', () async {
      final alertsBefore = await repository.getAlerts(storeId, ownerId);
      expect(alertsBefore.value, isNotEmpty);

      final alert = alertsBefore.value!.first;
      await repository.acknowledge(
        storeId,
        alert.type.name,
        alert.entityId,
        ownerId,
      );

      final alertsAfter = await repository.getAlerts(storeId, ownerId);
      expect(alertsAfter.value, isEmpty);
    });

    test("formate correctement l'expiration du jour même sans 'dans'", () async {
      final now = TimeUtils.nowUtc();
      final today = TimeUtils.todayInZone('UTC');
      final batchTodayId = IdUtils.newId();
      await db.into(db.stockBatches).insert(
            StockBatchesCompanion.insert(
              id: batchTodayId,
              productId: productId,
              lotNumber: const Value('LOT-TODAY'),
              expiryDate: Value(today),
              receivedDate: now,
              createdAtUtc: now,
            ),
          );
      await db.into(db.stockMovements).insert(
            StockMovementsCompanion.insert(
              id: IdUtils.newId(),
              storeId: storeId,
              productId: productId,
              batchId: Value(batchTodayId),
              movementType: 'receipt_in',
              quantitySignedScaled: 2000,
              operationId: IdUtils.newOperationId(),
              movementDate: now,
              createdAtUtc: now,
            ),
          );

      final result = await repository.getAlerts(storeId, ownerId);
      expect(result.isSuccess, isTrue);
      final todayAlert = result.value!.firstWhere(
        (a) => a.batchId == batchTodayId,
      );
      expect(todayAlert.type, AlertType.expiryToday);
      expect(todayAlert.subtitle, "LOT-TODAY — expire aujourd'hui");
    });
  });
}
