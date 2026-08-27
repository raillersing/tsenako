import 'dart:convert';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/app/providers.dart';
import 'package:tsenako/core/app_strings.dart';
import 'package:tsenako/core/id_utils.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/alerts/presentation/alerts_screen.dart';

void main() {
  group('AlertsScreen', () {
    late AppDatabase db;
    late String storeId;
    late String ownerId;
    late String productId;

    setUp(() async {
      db = AppDatabase.inMemory();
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

    Future<void> pumpScreen(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: const MaterialApp(home: AlertsScreen()),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('affiche le titre et une alerte de péremption', (tester) async {
      await pumpScreen(tester);

      expect(find.text(AppStrings.alertsTitle), findsOneWidget);
      expect(find.text('Riz 1kg'), findsOneWidget);
      expect(find.text('Péremption ≤ 3 jours'), findsOneWidget);
    });

    testWidgets('affiche l\'état vide quand il n\'y a pas d\'alerte', (
      tester,
    ) async {
      await db
          .into(db.alertAcknowledgements)
          .insert(
            AlertAcknowledgementsCompanion.insert(
              id: 'expiry3d_batch',
              storeId: storeId,
              alertType: 'expiry3d',
              entityId: (await db.select(db.stockBatches).get()).first.id,
              userId: ownerId,
              acknowledgedAtUtc: TimeUtils.nowUtc(),
            ),
          );

      await pumpScreen(tester);

      expect(find.text(AppStrings.alertsEmptyTitle), findsOneWidget);
    });
  });
}
