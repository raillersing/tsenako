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

      expect(find.text('Réception'), findsOneWidget);
      expect(find.text('Aucune ligne'), findsOneWidget);
      expect(find.text('N° doc'), findsOneWidget);
      expect(find.text('Date'), findsOneWidget);
      expect(find.textContaining('Valider la réception'), findsOneWidget);
    });

    testWidgets('garde la validation visible sur un écran étroit', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await createStoreAndProduct();
      await tester.pumpWidget(wrap(const ReceivingScreen()));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Valider la réception').hitTestable(),
        findsOneWidget,
      );
      expect(tester.takeException(), equals(null));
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
      expect(find.textContaining('Qté'), findsOneWidget);
      expect(find.text('Coût (Ar)'), findsOneWidget);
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

      await tester.tap(find.textContaining('Valider la réception'));
      await tester.pumpAndSettle();

      expect(find.text('Réception enregistrée.'), findsOneWidget);
      expect(find.text('Aucune ligne'), findsOneWidget);
    });
  });
}
