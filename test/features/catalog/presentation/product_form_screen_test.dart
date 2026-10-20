import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/app/providers.dart';
import 'package:tsenako/core/app_strings.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/catalog/data/category_repository.dart';
import 'package:tsenako/features/catalog/data/product_repository.dart';
import 'package:tsenako/features/catalog/presentation/product_form_screen.dart';

void main() {
  group('ProductFormScreen', () {
    late AppDatabase db;
    late String storeId;

    setUp(() async {
      db = AppDatabase.inMemory();
      storeId = 'store-screen';
      final now = TimeUtils.nowUtc();
      await db
          .into(db.stores)
          .insert(
            StoresCompanion.insert(
              id: storeId,
              name: 'Magasin Écran',
              createdAtUtc: now,
              updatedAtUtc: now,
            ),
          );
      await CategoryRepository(db).create(storeId: storeId, name: 'Épicerie');
    });

    tearDown(() async {
      await db.close();
    });

    Widget wrap(Widget child) => ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: child,
    );

    testWidgets('affiche les champs pour un nouveau produit', (tester) async {
      await tester.pumpWidget(
        wrap(const MaterialApp(home: ProductFormScreen())),
      );
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.productNewTitle), findsOneWidget);
      expect(find.text(AppStrings.productNameLabel), findsOneWidget);
      expect(find.text(AppStrings.productInternalCodeLabel), findsOneWidget);
      expect(find.text(AppStrings.productUnitLabel), findsOneWidget);
      expect(find.text(AppStrings.productSalePriceLabel), findsOneWidget);
    });

    testWidgets(
      'préremplit immédiatement le produit édité et conserve ses valeurs',
      (tester) async {
        final product = Product(
          id: 'edit-1',
          storeId: storeId,
          internalCode: 'EDIT-001',
          name: 'Produit existant',
          unit: 'pc',
          quantityScale: 1,
          salePriceMinor: 5000,
          minStockScaled: 0,
          trackExpiry: false,
          archived: false,
          createdAtUtc: DateTime.utc(2026),
          updatedAtUtc: DateTime.utc(2026),
        );
        await tester.pumpWidget(
          wrap(MaterialApp(home: ProductFormScreen(product: product))),
        );
        await tester.pumpAndSettle();
        final fields = tester
            .widgetList<TextField>(find.byType(TextField))
            .toList();
        expect(fields[0].controller!.text, product.name);
        expect(fields[1].controller!.text, product.internalCode);
        expect(fields[2].controller!.text, product.unit);
        expect(fields[4].controller!.text, '5000');
        await tester.enterText(find.byType(TextField).first, 'Produit corrigé');
        await tester.pumpAndSettle();
        expect(fields[0].controller!.text, 'Produit corrigé');
      },
    );

    testWidgets(
      'affiche les deux prix sur téléphone étroit avec texte agrandi',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 640));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          wrap(
            MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(1.4)),
                child: child!,
              ),
              home: const ProductFormScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text(AppStrings.productSalePriceLabel));
        await tester.pumpAndSettle();
        expect(find.text('Prix de revient (Ar)'), findsOneWidget);
        expect(find.text(AppStrings.productSalePriceLabel), findsOneWidget);
        expect(tester.takeException(), equals(null));
      },
    );

    testWidgets('crée un produit et revient à l\'écran appelant', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: FilledButton(
                    onPressed: () async {
                      final saved = await Navigator.of(context).push<bool>(
                        MaterialPageRoute(
                          builder: (_) => const ProductFormScreen(),
                        ),
                      );
                      if (saved == true && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Produit enregistré.')),
                        );
                      }
                    },
                    child: const Text('Ouvrir'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ouvrir'));
      await tester.pumpAndSettle();

      // Ordre des champs : 0 nom, 1 code, 2 unité, 3 coût, 4 prix de vente.
      await tester.enterText(find.byType(TextField).at(0), 'Riz 1kg');
      await tester.enterText(find.byType(TextField).at(1), 'RIZ-001');
      await tester.enterText(find.byType(TextField).at(2), 'kg');
      await tester.ensureVisible(find.byType(TextField).at(4));
      await tester.enterText(find.byType(TextField).at(4), '4500');
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byType(DropdownButton<String?>));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButton<String?>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Épicerie').last);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byType(FilledButton).last);
      await tester.tap(find.byType(FilledButton).last);
      await tester.pumpAndSettle();

      expect(find.text('Produit enregistré.'), findsOneWidget);
    });

    testWidgets('code-barres pré-scanné : rattaché à la création du produit', (
      tester,
    ) async {
      const scanned = '3401234567896'; // EAN-13 valide
      await tester.pumpWidget(
        wrap(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: FilledButton(
                    onPressed: () async {
                      final saved = await Navigator.of(context).push<bool>(
                        MaterialPageRoute(
                          builder: (_) =>
                              const ProductFormScreen(initialBarcode: scanned),
                        ),
                      );
                      if (saved == true && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Produit enregistré.')),
                        );
                      }
                    },
                    child: const Text('Ouvrir'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ouvrir'));
      await tester.pumpAndSettle();

      // Le code scanné apparaît déjà dans la liste des codes du formulaire.
      expect(find.textContaining(scanned), findsOneWidget);

      await tester.enterText(find.byType(TextField).at(0), 'Huile végétale');
      await tester.enterText(find.byType(TextField).at(1), 'HUI-001');
      await tester.enterText(find.byType(TextField).at(2), 'bte');
      await tester.ensureVisible(find.byType(TextField).at(4));
      await tester.enterText(find.byType(TextField).at(4), '9000');
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byType(FilledButton).last);
      await tester.tap(find.byType(FilledButton).last);
      await tester.pumpAndSettle();

      expect(find.text('Produit enregistré.'), findsOneWidget);

      // Le code est bien en base et permet de retrouver le produit.
      final rows = await db.select(db.productBarcodes).get();
      expect(rows.single.productId, isNotNull);
      expect(rows.single.normalizedCode, scanned);

      final repo = ProductRepository(db);
      final found = await repo.findByBarcode(storeId, scanned);
      expect(found, isNotNull);
      expect(found!.name, 'Huile végétale');
    });

    testWidgets('désactive le bouton si les champs obligatoires sont vides', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(const MaterialApp(home: ProductFormScreen())),
      );
      await tester.pumpAndSettle();

      // Le dernier FilledButton est l'enregistrement (le premier est la
      // sélection de photo).
      await tester.ensureVisible(find.byType(FilledButton).last);
      final button = tester.widget<FilledButton>(
        find.byType(FilledButton).last,
      );
      expect(button.onPressed, isNull);
    });
  });
}
