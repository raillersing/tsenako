import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/app/providers.dart';
import 'package:tsenako/core/money.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/catalog/data/category_repository.dart';
import 'package:tsenako/features/catalog/data/product_repository.dart';
import 'package:tsenako/features/catalog/presentation/products_list_screen.dart';

void main() {
  group('ProductsListScreen', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase.inMemory();
    });

    tearDown(() async {
      await db.close();
    });

    Future<String> createStore() async {
      final id = 'store-products-ui';
      final now = TimeUtils.nowUtc();
      await db
          .into(db.stores)
          .insert(
            StoresCompanion.insert(
              id: id,
              name: 'Magasin Produits UI',
              createdAtUtc: now,
              updatedAtUtc: now,
            ),
          );
      return id;
    }

    Widget wrap(Widget child) {
      return ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(home: child),
      );
    }

    testWidgets('affiche l\'état vide quand il n\'y a pas de produits', (
      tester,
    ) async {
      await createStore();
      await tester.pumpWidget(wrap(const ProductsListScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Produits'), findsOneWidget);
      expect(find.text('Aucun produit'), findsOneWidget);
    });

    testWidgets('liste les produits actifs', (tester) async {
      final storeId = await createStore();
      final products = ProductRepository(db);
      await products.create(
        storeId: storeId,
        input: ProductInput(
          name: 'Riz 5kg',
          internalCode: 'RIZ-5',
          unit: 'sac',
          salePrice: Money.fromMinor(25000)!,
        ),
      );

      await tester.pumpWidget(wrap(const ProductsListScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Riz 5kg'), findsOneWidget);
      expect(find.text('RIZ-5 • sac'), findsOneWidget);
    });

    testWidgets('filtre par catégorie', (tester) async {
      final storeId = await createStore();
      final categories = CategoryRepository(db);
      final products = ProductRepository(db);
      final cat = (await categories.create(
        storeId: storeId,
        name: 'Boissons',
      )).value!;

      await products.create(
        storeId: storeId,
        input: ProductInput(
          name: 'Coca',
          internalCode: 'COCA',
          unit: 'bouteille',
          salePrice: Money.fromMinor(3000)!,
          categoryId: cat.id,
        ),
      );
      await products.create(
        storeId: storeId,
        input: ProductInput(
          name: 'Pain',
          internalCode: 'PAIN',
          unit: 'pièce',
          salePrice: Money.fromMinor(500)!,
        ),
      );

      await tester.pumpWidget(wrap(const ProductsListScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Coca'), findsOneWidget);
      expect(find.text('Pain'), findsOneWidget);

      await tester.tap(find.text('Boissons'));
      await tester.pumpAndSettle();

      expect(find.text('Coca'), findsOneWidget);
      expect(find.text('Pain'), findsNothing);
    });

    testWidgets('affiche le bouton de scan dans l\'AppBar', (tester) async {
      await createStore();
      await tester.pumpWidget(wrap(const ProductsListScreen()));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.qr_code_scanner), findsOneWidget);
    });

    testWidgets('recherche par nom', (tester) async {
      final storeId = await createStore();
      final products = ProductRepository(db);
      await products.create(
        storeId: storeId,
        input: ProductInput(
          name: 'Lait en poudre',
          internalCode: 'LAIT',
          unit: 'boîte',
          salePrice: Money.fromMinor(8000)!,
        ),
      );
      await products.create(
        storeId: storeId,
        input: ProductInput(
          name: 'Pain',
          internalCode: 'PAIN',
          unit: 'pièce',
          salePrice: Money.fromMinor(500)!,
        ),
      );

      await tester.pumpWidget(wrap(const ProductsListScreen()));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'lait');
      await tester.pumpAndSettle();

      expect(find.text('Lait en poudre'), findsOneWidget);
      expect(find.text('Pain'), findsNothing);
    });
  });
}
