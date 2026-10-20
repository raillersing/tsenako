import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/sales/domain/cart_model.dart';
import 'package:tsenako/features/sales/presentation/cart_controller.dart';

Future<Product> _createProduct(
  AppDatabase db, {
  required String id,
  required String name,
  required String internalCode,
  required int salePriceMinor,
  int quantityScale = 1000,
  bool archived = false,
}) async {
  final now = TimeUtils.nowUtc();
  await db
      .into(db.products)
      .insert(
        ProductsCompanion.insert(
          id: id,
          storeId: 'store-cart',
          internalCode: internalCode,
          name: name,
          unit: 'pc',
          salePriceMinor: salePriceMinor,
          quantityScale: Value(quantityScale),
          archived: Value(archived),
          createdAtUtc: now,
          updatedAtUtc: now,
        ),
      );
  return await (db.select(
    db.products,
  )..where((p) => p.id.equals(id))).getSingle();
}

void main() {
  group('CartController', () {
    late AppDatabase db;
    late CartController controller;

    setUp(() async {
      db = AppDatabase.inMemory();
      controller = CartController();
      await db
          .into(db.stores)
          .insert(
            StoresCompanion.insert(
              id: 'store-cart',
              name: 'Magasin Panier',
              createdAtUtc: TimeUtils.nowUtc(),
              updatedAtUtc: TimeUtils.nowUtc(),
            ),
          );
    });

    tearDown(() async {
      controller.dispose();
      await db.close();
    });

    test('ajoute un produit au panier', () async {
      final product = await _createProduct(
        db,
        id: 'p1',
        name: 'Produit A',
        internalCode: 'A001',
        salePriceMinor: 1000,
      );

      controller.addProduct(product, stockScaled: 10000);

      expect(controller.state.lines.length, 1);
      expect(controller.state.lines.first.quantityScaled, 1000);
      expect(controller.state.totalMinor, 1000);
    });

    test(
      'incrémente la quantité si le produit est déjà dans le panier',
      () async {
        final product = await _createProduct(
          db,
          id: 'p2',
          name: 'Produit B',
          internalCode: 'B001',
          salePriceMinor: 500,
        );

        controller.addProduct(product, stockScaled: 10000);
        controller.addProduct(product, stockScaled: 10000);

        expect(controller.state.lines.length, 1);
        expect(controller.state.lines.first.quantityScaled, 2000);
        expect(controller.state.totalMinor, 1000);
      },
    );

    test('ignore les produits archivés', () async {
      final product = await _createProduct(
        db,
        id: 'p3',
        name: 'Produit C',
        internalCode: 'C001',
        salePriceMinor: 1000,
        archived: true,
      );

      controller.addProduct(product);

      expect(controller.state.lines, isEmpty);
    });

    test('décrémente et supprime la ligne si quantité nulle', () async {
      final product = await _createProduct(
        db,
        id: 'p4',
        name: 'Produit D',
        internalCode: 'D001',
        salePriceMinor: 1000,
      );

      controller.addProduct(product, stockScaled: 10000);
      controller.decrementLine(0);

      expect(controller.state.lines, isEmpty);
      expect(controller.state.totalMinor, 0);
    });

    test('met à jour la quantité exacte', () async {
      final product = await _createProduct(
        db,
        id: 'p5',
        name: 'Produit E',
        internalCode: 'E001',
        salePriceMinor: 2000,
      );

      controller.addProduct(product, stockScaled: 10000);
      controller.setQuantity(0, 3000, stockScaled: 10000);

      expect(controller.state.lines.first.quantityScaled, 3000);
      expect(controller.state.totalMinor, 6000);
    });

    test('supprime une ligne', () async {
      final product = await _createProduct(
        db,
        id: 'p6',
        name: 'Produit F',
        internalCode: 'F001',
        salePriceMinor: 1000,
      );

      controller.addProduct(product, stockScaled: 10000);
      controller.removeLine(0);

      expect(controller.state.lines, isEmpty);
    });

    test('calcule le total du panier', () async {
      final p1 = await _createProduct(
        db,
        id: 'p7',
        name: 'Produit G',
        internalCode: 'G001',
        salePriceMinor: 1500,
      );
      final p2 = await _createProduct(
        db,
        id: 'p8',
        name: 'Produit H',
        internalCode: 'H001',
        salePriceMinor: 500,
        quantityScale: 1,
      );

      controller.addProduct(p1, quantityScaled: 2000, stockScaled: 10000);
      controller.addProduct(p2, quantityScaled: 3, stockScaled: 10000);

      expect(controller.state.totalMinor, 3000 + 1500);
    });

    test('vide le panier', () async {
      final product = await _createProduct(
        db,
        id: 'p9',
        name: 'Produit I',
        internalCode: 'I001',
        salePriceMinor: 1000,
      );

      controller.addProduct(product, stockScaled: 10000);
      controller.clear();

      expect(controller.state.lines, isEmpty);
    });

    test('refuse l\'ajout si stock insuffisant', () async {
      final product = await _createProduct(
        db,
        id: 'p10',
        name: 'Produit J',
        internalCode: 'J001',
        salePriceMinor: 1000,
      );

      final result = controller.addProduct(product, stockScaled: 500);

      expect(result.error, CartError.outOfStock);
      expect(controller.state.lines, isEmpty);
    });

    test('refuse l\'incrémentation si stock insuffisant', () async {
      final product = await _createProduct(
        db,
        id: 'p11',
        name: 'Produit K',
        internalCode: 'K001',
        salePriceMinor: 1000,
        quantityScale: 1,
      );

      controller.addProduct(product, quantityScaled: 1, stockScaled: 1);
      final result = controller.incrementLine(0, stockScaled: 1);

      expect(result.error, CartError.outOfStock);
      expect(controller.state.lines.first.quantityScaled, 1);
    });

    test('incrémente et décrémente par pas de 50 g un produit au kilo', () async {
      final product = await _createProduct(
        db,
        id: 'p12',
        name: 'Riz kg',
        internalCode: 'R001',
        salePriceMinor: 5000,
        quantityScale: 1000,
      );

      // Ajout pesé : 250 g.
      controller.addProduct(product, quantityScaled: 250, stockScaled: 100000);
      expect(controller.state.lines.first.quantityScaled, 250);

      // Pas de 0,05 kg = 50 unités internes.
      controller.incrementLine(0, stepScaled: 50, stockScaled: 100000);
      expect(controller.state.lines.first.quantityScaled, 300);

      controller.decrementLine(0, stepScaled: 50);
      expect(controller.state.lines.first.quantityScaled, 250);

      // Dernier pas : la ligne disparaît au lieu de devenir négative.
      controller.setQuantity(0, 50, stockScaled: 100000);
      controller.decrementLine(0, stepScaled: 50);
      expect(controller.state.lines, isEmpty);
    });
  });
}
