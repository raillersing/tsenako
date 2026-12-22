import 'package:drift/drift.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/app/providers.dart';
import 'package:tsenako/core/app_strings.dart';
import 'package:tsenako/core/id_utils.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/home/presentation/home_screen.dart';

void main() {
  group('HomeScreen', () {
    late AppDatabase db;
    late String storeId;
    late String productId;

    setUp(() async {
      db = AppDatabase.inMemory();
      storeId = IdUtils.newId();
      productId = IdUtils.newId();

      final now = TimeUtils.nowUtc();

      await db
          .into(db.stores)
          .insert(
            StoresCompanion.insert(
              id: storeId,
              name: 'Magasin Dashboard',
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
              salePriceMinor: 5000,
              createdAtUtc: now,
              updatedAtUtc: now,
            ),
          );

      await db
          .into(db.stockBatches)
          .insert(
            StockBatchesCompanion.insert(
              id: 'batch-home',
              productId: productId,
              receivedDate: now,
              unitCostMinor: const Value(3000),
              createdAtUtc: now,
            ),
          );

      await db
          .into(db.stockMovements)
          .insert(
            StockMovementsCompanion.insert(
              id: 'move-home',
              storeId: storeId,
              productId: productId,
              batchId: const Value('batch-home'),
              movementType: 'receipt_in',
              quantitySignedScaled: 10000,
              unitCostMinor: const Value(3000),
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
          child: const MaterialApp(home: HomeScreen()),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('affiche le titre et les KPIs', (tester) async {
      await pumpScreen(tester);

      expect(find.text(AppStrings.homeLabel), findsOneWidget);
      // bento v4: CA ink + bento grid remplace les 4 cards
      expect(find.textContaining('Chiffre'), findsOneWidget);
      expect(find.textContaining('Valeur du stock'), findsOneWidget);
      expect(find.text('Magasin Dashboard'), findsOneWidget);
    });

    testWidgets('affiche la valeur du stock', (tester) async {
      await pumpScreen(tester);

      expect(find.textContaining(RegExp(r'30\s?000')), findsOneWidget);
    });

    testWidgets('affiche les raccourcis', (tester) async {
      await pumpScreen(tester);

      // bento wraps en ActionChip (Vente, Stock, Alertes, Produits)
      expect(find.text('Vente'), findsOneWidget);
      expect(find.textContaining('Stock'), findsOneWidget);
      expect(find.text('Alertes'), findsWidgets);
      expect(find.text('Produits'), findsOneWidget);
      expect(find.text('Scanner'), findsOneWidget);
    });

    testWidgets('reste lisible sur un téléphone étroit avec texte agrandi', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.4)),
              child: child!,
            ),
            home: const HomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Valeur du stock'), findsOneWidget);
      expect(tester.takeException(), equals(null));
    });
  });
}
