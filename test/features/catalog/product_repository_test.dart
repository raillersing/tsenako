import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/core/money.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/catalog/data/category_repository.dart';
import 'package:tsenako/features/catalog/data/product_repository.dart';

Future<String> _createStore(AppDatabase db) async {
  final id = 'store-products-1';
  final now = TimeUtils.nowUtc();
  await db
      .into(db.stores)
      .insert(
        StoresCompanion.insert(
          id: id,
          name: 'Magasin Produits',
          createdAtUtc: now,
          updatedAtUtc: now,
        ),
      );
  return id;
}

ProductInput _input({
  String name = 'Produit',
  String internalCode = 'P001',
  String unit = 'unité',
  int price = 1000,
  String? categoryId,
}) {
  return ProductInput(
    name: name,
    internalCode: internalCode,
    unit: unit,
    salePrice: Money.fromMinor(price)!,
    categoryId: categoryId,
  );
}

void main() {
  group('ProductRepository', () {
    late AppDatabase db;
    late ProductRepository products;
    late CategoryRepository categories;

    setUp(() {
      db = AppDatabase.inMemory();
      products = ProductRepository(db);
      categories = CategoryRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('create crée un produit avec les bonnes valeurs', () async {
      final storeId = await _createStore(db);
      final result = await products.create(
        storeId: storeId,
        input: _input(name: 'Riz 5kg', internalCode: 'RIZ-5', unit: 'sac'),
      );

      expect(result.isSuccess, isTrue);
      final product = result.value!;
      expect(product.name, 'Riz 5kg');
      expect(product.internalCode, 'RIZ-5');
      expect(product.unit, 'sac');
      expect(product.salePriceMinor, 1000);
      expect(product.quantityScale, 1000);
      expect(product.archived, isFalse);
    });

    test('create refuse un nom vide', () async {
      final storeId = await _createStore(db);
      final result = await products.create(
        storeId: storeId,
        input: _input(name: '  ', internalCode: 'X'),
      );

      expect(result.isFailure, isTrue);
      expect(result.error, ProductError.nameTooShort);
    });

    test('create refuse un internal code dupliqué', () async {
      final storeId = await _createStore(db);
      await products.create(
        storeId: storeId,
        input: _input(internalCode: 'ABC'),
      );

      final result = await products.create(
        storeId: storeId,
        input: _input(name: 'Autre', internalCode: 'ABC'),
      );

      expect(result.isFailure, isTrue);
      expect(result.error, ProductError.internalCodeDuplicate);
    });

    test('create refuse un prix de vente négatif', () async {
      final storeId = await _createStore(db);
      final result = await products.create(
        storeId: storeId,
        input: ProductInput(
          name: 'Test',
          internalCode: 'T',
          unit: 'u',
          salePrice: Money.zero(),
          minStockScaled: -1,
        ),
      );

      expect(result.isFailure, isTrue);
      expect(result.error, ProductError.minStockNegative);
    });

    test('create refuse une catégorie inexistante', () async {
      final storeId = await _createStore(db);
      final result = await products.create(
        storeId: storeId,
        input: _input(categoryId: 'inexistant'),
      );

      expect(result.isFailure, isTrue);
      expect(result.error, ProductError.categoryNotFound);
    });

    test('create accepte une catégorie existante active', () async {
      final storeId = await _createStore(db);
      final category = (await categories.create(
        storeId: storeId,
        name: 'Épicerie',
      )).value!;

      final result = await products.create(
        storeId: storeId,
        input: _input(categoryId: category.id),
      );

      expect(result.isSuccess, isTrue);
      expect(result.value!.categoryId, category.id);
    });

    test('update modifie un produit existant', () async {
      final storeId = await _createStore(db);
      final created = (await products.create(
        storeId: storeId,
        input: _input(),
      )).value!;

      final result = await products.update(
        id: created.id,
        storeId: storeId,
        input: _input(name: 'Nouveau nom', internalCode: 'NEW'),
      );

      expect(result.isSuccess, isTrue);
      expect(result.value!.name, 'Nouveau nom');
      expect(result.value!.internalCode, 'NEW');
    });

    test(
      'update refuse de dupliquer internal code d’un autre produit',
      () async {
        final storeId = await _createStore(db);
        await products.create(
          storeId: storeId,
          input: _input(internalCode: 'A'),
        );
        final b = (await products.create(
          storeId: storeId,
          input: _input(name: 'B', internalCode: 'B'),
        )).value!;

        final result = await products.update(
          id: b.id,
          storeId: storeId,
          input: _input(name: 'B bis', internalCode: 'A'),
        );

        expect(result.isFailure, isTrue);
        expect(result.error, ProductError.internalCodeDuplicate);
      },
    );

    test('archive et unarchive fonctionnent', () async {
      final storeId = await _createStore(db);
      final product = (await products.create(
        storeId: storeId,
        input: _input(),
      )).value!;

      var archiveResult = await products.archive(product.id);
      expect(archiveResult.isSuccess, isTrue);

      var active = await products.listActive(storeId: storeId);
      expect(active, isEmpty);

      archiveResult = await products.unarchive(product.id);
      expect(archiveResult.isSuccess, isTrue);

      active = await products.listActive(storeId: storeId);
      expect(active.length, 1);
    });

    test('listActive filtre par catégorie', () async {
      final storeId = await _createStore(db);
      final cat = (await categories.create(
        storeId: storeId,
        name: 'Boissons',
      )).value!;
      await products.create(
        storeId: storeId,
        input: _input(name: 'Coca', internalCode: 'COCA', categoryId: cat.id),
      );
      await products.create(
        storeId: storeId,
        input: _input(name: 'Pain', internalCode: 'PAIN'),
      );

      final all = await products.listActive(storeId: storeId);
      expect(all.length, 2);

      final filtered = await products.listActive(
        storeId: storeId,
        categoryId: cat.id,
      );
      expect(filtered.length, 1);
      expect(filtered.first.name, 'Coca');
    });

    test('searchByName recherche insensible à la casse', () async {
      final storeId = await _createStore(db);
      await products.create(
        storeId: storeId,
        input: _input(name: 'Lait en poudre'),
      );
      await products.create(
        storeId: storeId,
        input: _input(name: 'Pain', internalCode: 'PAIN'),
      );

      final results = await products.searchByName(storeId, 'LAIT');
      expect(results.length, 1);
      expect(results.first.name, 'Lait en poudre');
    });

    test('findByInternalCode retourne le produit correspondant', () async {
      final storeId = await _createStore(db);
      await products.create(
        storeId: storeId,
        input: _input(internalCode: 'SPE-01'),
      );

      final found = await products.findByInternalCode(storeId, 'SPE-01');
      expect(found, isNotNull);
      expect(found!.internalCode, 'SPE-01');

      final notFound = await products.findByInternalCode(storeId, 'XXX');
      expect(notFound, isNull);
    });

    test(
      'addBarcode ajoute un code-barre et findByBarcode le retrouve',
      () async {
        final storeId = await _createStore(db);
        final product = (await products.create(
          storeId: storeId,
          input: _input(internalCode: 'BAR'),
        )).value!;

        final result = await products.addBarcode(
          productId: product.id,
          rawCode: '1234567890123',
        );
        expect(result.isSuccess, isTrue);

        final found = await products.findByBarcode(storeId, '1234567890123');
        expect(found, isNotNull);
        expect(found!.id, product.id);

        final barcodes = await products.getBarcodes(product.id);
        expect(barcodes.length, 1);
        expect(barcodes.first.normalizedCode, '1234567890123');
      },
    );

    test('addBarcode refuse un doublon sur un autre produit', () async {
      final storeId = await _createStore(db);
      final a = (await products.create(
        storeId: storeId,
        input: _input(name: 'A', internalCode: 'A'),
      )).value!;
      await products.addBarcode(productId: a.id, rawCode: 'SAME');

      final b = (await products.create(
        storeId: storeId,
        input: _input(name: 'B', internalCode: 'B'),
      )).value!;
      final result = await products.addBarcode(
        productId: b.id,
        rawCode: 'same',
      );

      expect(result.isFailure, isTrue);
      expect(result.error, ProductError.barcodeDuplicate);
    });

    test('deactivateBarcode désactive un code-barre', () async {
      final storeId = await _createStore(db);
      final product = (await products.create(
        storeId: storeId,
        input: _input(internalCode: 'D'),
      )).value!;
      final barcode = (await products.addBarcode(
        productId: product.id,
        rawCode: 'OLD',
      )).value!;

      final result = await products.deactivateBarcode(barcode.id);
      expect(result.isSuccess, isTrue);

      final found = await products.findByBarcode(storeId, 'OLD');
      expect(found, isNull);

      final barcodes = await products.getBarcodes(product.id);
      expect(barcodes, isEmpty);
    });

    test('barcode normalisé ignore espaces et casse', () async {
      final storeId = await _createStore(db);
      final product = (await products.create(
        storeId: storeId,
        input: _input(internalCode: 'NORM'),
      )).value!;
      await products.addBarcode(productId: product.id, rawCode: ' 1 2 3 ABC ');

      final found = await products.findByBarcode(storeId, '123abc');
      expect(found, isNotNull);
      expect(found!.id, product.id);
    });
  });
}
