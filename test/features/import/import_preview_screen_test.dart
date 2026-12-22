import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/app/providers.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/import/data/excel_inventory_parser.dart';
import 'package:tsenako/features/import/presentation/import_preview_screen.dart';

void main() {
  group('ImportInventoryScreen', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase.inMemory();
    });

    tearDown(() async {
      await db.close();
    });

    Future<void> createStore() async {
      final now = TimeUtils.nowUtc();
      await db
          .into(db.stores)
          .insert(
            StoresCompanion.insert(
              id: 'store-ui',
              name: 'Magasin UI',
              createdAtUtc: now,
              updatedAtUtc: now,
            ),
          );
    }

    Widget wrap(Widget child) {
      return ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          // Le sélecteur de fichiers système n'est pas simulable en widget
          // test : on injecte le résultat de parsing via initialResult.
          currentStoreProvider.overrideWith(
            (_) => db.select(db.stores).getSingle(),
          ),
        ],
        child: MaterialApp(home: child),
      );
    }

    testWidgets('écran d\'accueil : aide au format et bouton de fichier', (
      tester,
    ) async {
      await createStore();
      await tester.pumpWidget(wrap(const ImportInventoryScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Importer un inventaire'), findsOneWidget);
      expect(find.text('Votre fichier Excel'), findsOneWidget);
      expect(find.text('Nom du produit'), findsOneWidget);
      expect(find.text('Choisir un fichier Excel'), findsOneWidget);
      // Deux colonnes marquées obligatoires.
      expect(find.text('obligatoire'), findsNWidgets(2));
    });

    testWidgets('aperçu des lignes valides et erronées, puis import', (
      tester,
    ) async {
      await createStore();
      final valid = InventoryRow(
        lineNumber: 2,
        name: 'Riz blanc',
        code: '',
        categoryName: 'Épicerie',
        unit: 'kg',
        salePriceMinor: 5000,
        costPriceMinor: 3800,
        quantity: 12.5,
        minStockScaled: 2,
        expiryDate: DateTime(2027, 3, 15),
      );
      final invalid = InventoryRow(
        lineNumber: 3,
        name: 'Ligne cassée',
        code: '',
        categoryName: null,
        unit: 'pc',
        salePriceMinor: 0,
        costPriceMinor: null,
        quantity: 0,
        minStockScaled: 0,
        expiryDate: null,
        error: 'Prix de vente invalide : « abc ».',
      );

      await tester.pumpWidget(
        wrap(
          ImportInventoryScreen(
            initialResult: InventoryParseResult(
              rows: [valid, invalid],
              sheetName: 'Inventaire',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Résumé : 1 valide, 1 à corriger.
      expect(find.textContaining('1 produits valides'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
      expect(find.byIcon(Icons.error_outline), findsOneWidget);
      expect(find.textContaining('Prix de vente invalide'), findsOneWidget);
      // Ligne valide : prix, quantité, catégorie, DLC.
      expect(find.textContaining(RegExp(r'5[\s\u202F]?000 Ar')), findsOneWidget);
      expect(find.textContaining('Épicerie'), findsOneWidget);
      expect(find.textContaining('DLC 15/03/2027'), findsOneWidget);

      // Le bouton propose d'ignorer l'erreur.
      expect(find.textContaining('ignorer 1 erreurs'), findsOneWidget);

      await tester.ensureVisible(find.textContaining('Importer 1 produits'));
      await tester.tap(find.textContaining('Importer 1 produits'));
      await tester.pumpAndSettle();

      // Bilan d'import.
      expect(find.text('Import terminé'), findsOneWidget);
      expect(find.textContaining('1 produits créés'), findsOneWidget);

      final products = await db.select(db.products).get();
      expect(products.single.name, 'Riz blanc');
      expect(products.single.salePriceMinor, 5000);
    });

    testWidgets('fichier sans données : message lisible, pas de blocage', (
      tester,
    ) async {
      await createStore();
      await tester.pumpWidget(
        wrap(
          ImportInventoryScreen(
            initialResult: const InventoryParseResult(
              rows: [],
              sheetName: 'Sheet1',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Résultat vide : on reste sur l'écran d'accueil avec l'explication
      // et le message « Aucune donnée trouvée ».
      expect(find.textContaining('Aucune donnée trouvée'), findsOneWidget);
      expect(find.text('Choisir un fichier Excel'), findsOneWidget);
    });
  });
}