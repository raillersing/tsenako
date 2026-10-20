import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/import/data/excel_inventory_parser.dart';
import 'package:tsenako/features/catalog/data/product_repository.dart';
import 'package:tsenako/features/import/data/inventory_import_service.dart';

void main() {
  group('InventoryImportService', () {
    late AppDatabase db;
    late InventoryImportService service;

    setUp(() async {
      db = AppDatabase.inMemory();
      service = InventoryImportService(db);
      final now = TimeUtils.nowUtc();
      await db
          .into(db.stores)
          .insert(
            StoresCompanion.insert(
              id: 'store-import',
              name: 'Magasin Import',
              createdAtUtc: now,
              updatedAtUtc: now,
            ),
          );
    });

    tearDown(() async {
      await db.close();
    });

    InventoryRow row({
      int lineNumber = 2,
      String name = 'Riz blanc',
      String code = '',
      String? categoryName,
      String unit = 'pc',
      int salePriceMinor = 5000,
      int? costPriceMinor,
      double quantity = 0,
      int minStockScaled = 0,
      DateTime? expiryDate,
      List<String> barcodes = const [],
    }) => InventoryRow(
      lineNumber: lineNumber,
      name: name,
      code: code,
      categoryName: categoryName,
      unit: unit,
      salePriceMinor: salePriceMinor,
      costPriceMinor: costPriceMinor,
      quantity: quantity,
      minStockScaled: minStockScaled,
      expiryDate: expiryDate,
      barcodes: barcodes,
    );

    test('crée les produits, les catégories et le stock initial', () async {
      final result = await service.import(
        storeId: 'store-import',
        rows: [
          row(
            name: 'Riz blanc',
            categoryName: 'Épicerie',
            unit: 'kg',
            salePriceMinor: 5000,
            costPriceMinor: 3800,
            quantity: 12.5,
            minStockScaled: 2,
          ),
          row(
            name: 'Coca 33cl',
            categoryName: 'Épicerie',
            unit: 'bte',
            salePriceMinor: 2500,
            quantity: 24,
          ),
          row(name: 'Sachet vide', salePriceMinor: 100),
        ],
      );

      // Une seule catégorie « Épicerie » créée pour les deux produits.
      expect(result.categoriesCreated, 1);
      expect(result.productsCreated, 3);
      expect(result.stockLinesCreated, 2); // le sachet sans quantité
      expect(result.skipped, isEmpty);

      final products = await db.select(db.products).get();
      expect(products.length, 3);

      final riz = products.firstWhere((p) => p.name == 'Riz blanc');
      expect(riz.unit, 'kg');
      expect(riz.quantityScale, 1000);
      expect(riz.salePriceMinor, 5000);
      expect(riz.minStockScaled, 2);
      expect(riz.categoryId, isNotNull);

      // Stock initial : 12,5 kg = 12 500 unités internes disponibles.
      final available =
          await (db.select(
            db.stockMovements,
          )..where((m) => m.productId.equals(riz.id))).get();
      final rizScaled = available.fold<int>(
        0,
        (sum, m) => sum + m.quantitySignedScaled,
      );
      expect(rizScaled, 12500);

      // Catégorie partagée entre les deux produits étiquetés.
      final coca = products.firstWhere((p) => p.name == 'Coca 33cl');
      expect(coca.categoryId, riz.categoryId);

      // Réception initiale enregistrée avec son numéro de document.
      final receipts = await db.select(db.stockReceipts).get();
      expect(receipts.single.documentNumber, startsWith('IMPORT-'));
    });

    test('génère un code interne unique quand la colonne Code est vide', () async {
      final result = await service.import(
        storeId: 'store-import',
        rows: [
          row(name: 'Huile végétale', salePriceMinor: 9000),
          row(name: 'Haricot rouge', salePriceMinor: 3000),
        ],
      );

      expect(result.productsCreated, 2);
      final products = await db.select(db.products).get();
      final codes = products.map((p) => p.internalCode).toSet();
      expect(codes.length, 2); // tous uniques
      expect(codes, everyElement(isNot(isEmpty)));
    });

    test('ne duplique pas les produits déjà présents dans l\'app', () async {
      await service.import(
        storeId: 'store-import',
        rows: [row(name: 'Riz blanc', salePriceMinor: 5000)],
      );

      final result = await service.import(
        storeId: 'store-import',
        rows: [
          row(name: 'Riz blanc', salePriceMinor: 6000),
          row(name: 'Nouveau produit', salePriceMinor: 1000),
        ],
      );

      expect(result.productsCreated, 1); // seul le nouveau
      expect(result.skipped, hasLength(1));
      expect(result.skipped.single, contains('existe déjà'));

      final products = await db.select(db.products).get();
      expect(products.length, 2);
      expect(
        products.firstWhere((p) => p.name == 'Riz blanc').salePriceMinor,
        5000,
      );
    });

    test('saute les lignes invalides et le rapport le mentionne', () async {
      final invalid = row(name: 'Cassé', salePriceMinor: 0).withError(
        'Prix de vente invalide.',
      );

      final result = await service.import(
        storeId: 'store-import',
        rows: [invalid, row(name: 'Valide', salePriceMinor: 1000)],
      );

      expect(result.productsCreated, 1);
      expect(result.skipped.single, contains('Prix de vente invalide'));
    });

    test('importe la date de péremption : suivi DLC + lot daté', () async {
      final expiry = DateTime.now().add(const Duration(days: 200));
      final expiryDate = DateTime(expiry.year, expiry.month, expiry.day);

      final result = await service.import(
        storeId: 'store-import',
        rows: [
          row(
            name: 'Yaourt nature',
            unit: 'pc',
            salePriceMinor: 1500,
            costPriceMinor: 1000,
            quantity: 10,
            expiryDate: expiryDate,
          ),
        ],
      );

      expect(result.productsCreated, 1);
      expect(result.stockLinesCreated, 1);
      expect(result.skipped, isEmpty);

      final product = await db.select(db.products).getSingle();
      expect(product.trackExpiry, isTrue);

      final batch =
          await (db.select(
            db.stockBatches,
          )..where((b) => b.productId.equals(product.id))).getSingle();
      expect(batch.expiryDate, expiryDate);
    });

    test('produit sans DLC : suivi désactivé et lot sans date', () async {
      final result = await service.import(
        storeId: 'store-import',
        rows: [row(name: 'Riz blanc', salePriceMinor: 5000, quantity: 5)],
      );

      expect(result.skipped, isEmpty);
      final product = await db.select(db.products).getSingle();
      expect(product.trackExpiry, isFalse);
      final batch = await db.select(db.stockBatches).getSingle();
      expect(batch.expiryDate, isNull);
    });

    test('rattache le code-barres du fichier au produit créé', () async {
      final result = await service.import(
        storeId: 'store-import',
        rows: [
          row(
            name: 'Coca 33cl',
            salePriceMinor: 2500,
            barcodes: ['5449000000996'],
          ),
        ],
      );

      expect(result.skipped, isEmpty);
      final product = await db.select(db.products).getSingle();

      final rows = await db.select(db.productBarcodes).get();
      expect(rows.single.productId, product.id);
      expect(rows.single.normalizedCode, '5449000000996');

      // Le scan retrouvera le produit par ce code.
      final found = await ProductRepository(db).findByBarcode(
        'store-import',
        '5449000000996',
      );
      expect(found, isNotNull);
      expect(found!.id, product.id);
    });

    test('utilise une catégorie existante sans la recréer', () async {
      final now = TimeUtils.nowUtc();
      await db
          .into(db.categories)
          .insert(
            CategoriesCompanion.insert(
              id: 'cat-1',
              storeId: 'store-import',
              name: 'Boissons',
              active: const Value(true),
              createdAtUtc: now,
            ),
          );

      final result = await service.import(
        storeId: 'store-import',
        rows: [row(name: 'Fanta', categoryName: 'BOISSONS', salePriceMinor: 2000)],
      );

      expect(result.categoriesCreated, 0);
      final product = await db.select(db.products).getSingle();
      expect(product.categoryId, 'cat-1');
    });
  });
}