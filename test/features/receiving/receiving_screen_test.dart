import 'package:drift/drift.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/app/providers.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/receiving/presentation/receiving_controller.dart';
import 'package:tsenako/features/receiving/presentation/receiving_screen.dart';

void main() {
  group('ReceivingScreen', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase.inMemory();
    });

    tearDown(() async {
      await db.close();
    });

    Future<Product> createStoreAndProduct({bool trackExpiry = false}) async {
      final now = TimeUtils.nowUtc();
      const storeId = 'store-receiving';
      await db
          .into(db.stores)
          .insert(
            StoresCompanion.insert(
              id: storeId,
              name: 'Magasin Réception',
              createdAtUtc: now,
              updatedAtUtc: now,
            ),
          );
      const productId = 'prod-receiving';
      await db
          .into(db.products)
          .insert(
            ProductsCompanion.insert(
              id: productId,
              storeId: storeId,
              internalCode: 'P001',
              name: 'Produit A',
              unit: 'unité',
              salePriceMinor: 10000,
              trackExpiry: Value(trackExpiry),
              createdAtUtc: now,
              updatedAtUtc: now,
            ),
          );
      return (db.select(
        db.products,
      )..where((p) => p.id.equals(productId))).getSingle();
    }

    Widget wrap(Widget child, {ReceivingController? controller}) {
      final overrides = <Override>[databaseProvider.overrideWithValue(db)];
      if (controller != null) {
        overrides.add(
          receivingControllerProvider.overrideWith((ref) => controller),
        );
      }
      return ProviderScope(
        overrides: overrides,
        child: MaterialApp(home: child),
      );
    }

    testWidgets('affiche l\'état vide et les champs principaux', (
      tester,
    ) async {
      await createStoreAndProduct();
      await tester.pumpWidget(wrap(const ReceivingScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Réception de stock'), findsOneWidget);
      expect(find.text('Aucune ligne. Ajoutez un produit.'), findsOneWidget);
      expect(find.text('Numéro de document'), findsOneWidget);
      expect(find.text('Date de réception'), findsOneWidget);
      expect(find.text('Valider la réception'), findsOneWidget);
    });

    testWidgets('ajoute un produit depuis le sélecteur de produits', (
      tester,
    ) async {
      final product = await createStoreAndProduct();
      await tester.pumpWidget(wrap(const ReceivingScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();

      expect(find.text('Produits'), findsOneWidget);

      await tester.tap(find.text(product.name));
      await tester.pumpAndSettle();

      expect(find.text(product.name), findsOneWidget);
      expect(find.text('Quantité'), findsOneWidget);
      expect(find.text('Coût unitaire (Ar)'), findsOneWidget);
    });

    testWidgets('valide une réception et réinitialise le brouillon', (
      tester,
    ) async {
      final product = await createStoreAndProduct();
      final controller = ReceivingController();
      controller
        ..setReceiptDate(DateTime(2026, 8, 26))
        ..setDocumentNumber('DOC-001')
        ..addProduct(product)
        ..setUnitCost(0, 50000);

      await tester.pumpWidget(
        wrap(const ReceivingScreen(), controller: controller),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Valider la réception'));
      await tester.pumpAndSettle();

      expect(find.text('Réception enregistrée.'), findsOneWidget);
      expect(find.text('Aucune ligne. Ajoutez un produit.'), findsOneWidget);
    });
  });
}
