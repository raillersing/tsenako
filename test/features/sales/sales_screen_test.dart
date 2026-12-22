import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/app/providers.dart';
import 'package:tsenako/core/app_strings.dart';
import 'package:tsenako/core/result.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/catalog/data/product_repository.dart';
import 'package:tsenako/features/onboarding/data/settings_repository.dart';
import 'package:tsenako/features/sales/data/sale_repository.dart';
import 'package:tsenako/features/sales/domain/cart_model.dart';
import 'package:tsenako/features/sales/presentation/payment_dialog.dart';
import 'package:tsenako/features/sales/presentation/sales_screen.dart';
import 'package:tsenako/features/stock/data/stock_repository.dart';

class _FakeSaleRepository extends SaleRepository {
  _FakeSaleRepository(super.db);

  @override
  Future<AppResult<String, SaleError>> createSaleFromCart({
    required String storeId,
    required List<CartLine> lines,
    required PaymentResult payment,
    String? operationId,
  }) async {
    return const Success('sale-1');
  }
}

class _FakeSettingsRepository extends SettingsRepository {
  _FakeSettingsRepository._(super.db);

  factory _FakeSettingsRepository(AppDatabase db) =>
      _FakeSettingsRepository._(db);

  @override
  Future<List<CashAccount>> getCashAccounts() async {
    return [
      CashAccount(
        id: 'cash-1',
        storeId: 'store-1',
        name: 'Caisse principale',
        accountType: 'cash',
        openingBalanceMinor: 0,
        active: true,
        createdAtUtc: DateTime.utc(2026, 1, 1),
      ),
    ];
  }
}

class _FakeStockRepository extends StockRepository {
  _FakeStockRepository(super.db);

  @override
  Future<AppResult<int, StockError>> getAvailableQuantity(
    String productId,
  ) async {
    return const Success(1000);
  }
}

/// Repository produits avec catalogue fixe : la grille de vente ne touche
/// jamais une vraie base en test.
class _FakeProductRepository extends ProductRepository {
  _FakeProductRepository(super.db, this.products);

  final List<Product> products;

  @override
  Future<List<Product>> listActive({
    required String storeId,
    String? categoryId,
  }) async => products;

  @override
  Future<List<Product>> searchByName(String storeId, String query) async =>
      products
          .where(
            (p) => p.name.toLowerCase().contains(query.toLowerCase()),
          )
          .toList();
}

void main() {
  Product sampleProduct({
    String id = 'p1',
    int salePriceMinor = 5000,
    int quantityScale = 1,
    bool archived = false,
    String unit = 'unité',
  }) {
    return Product(
      id: id,
      storeId: 'store-1',
      internalCode: 'CODE-$id',
      name: 'Produit $id',
      unit: unit,
      quantityScale: quantityScale,
      salePriceMinor: salePriceMinor,
      minStockScaled: 0,
      trackExpiry: false,
      archived: archived,
      createdAtUtc: DateTime.utc(2026, 1, 1),
      updatedAtUtc: DateTime.utc(2026, 1, 1),
    );
  }

  Store sampleStore() {
    return Store(
      id: 'store-1',
      name: 'Magasin test',
      currencyCode: 'MGA',
      locale: 'fr',
      timezone: 'UTC',
      firstDayOfWeek: 'monday',
      fiscalYearStart: DateTime.utc(2026, 1, 1),
      expiryThresholdsJson: '[3,7,14,30]',
      createdAtUtc: DateTime.utc(2026, 1, 1),
      updatedAtUtc: DateTime.utc(2026, 1, 1),
    );
  }

  Future<void> pumpSalesScreen(
    WidgetTester tester, {
    required AppDatabase db,
    required List<Product> products,
  }) async {
    final settingsFake = _FakeSettingsRepository(db);
    final saleFake = _FakeSaleRepository(db);
    final stockFake = _FakeStockRepository(db);
    final productRepoFake = _FakeProductRepository(db, products);
    addTearDown(() => settingsFake.close());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          settingsRepositoryProvider.overrideWith((ref) => settingsFake),
          saleRepositoryProvider.overrideWith((ref) => saleFake),
          stockRepositoryProvider.overrideWith((ref) => stockFake),
          productRepositoryProvider.overrideWith((ref) => productRepoFake),
          currentStoreProvider.overrideWith((ref) => Future.value(sampleStore())),
        ],
        child: const MaterialApp(home: SalesScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Ajoute « Produit p1 » au panier en tapant sa carte dans la grille.
  Future<void> addToCartFromGrid(WidgetTester tester) async {
    await tester.tap(find.text('Produit p1'));
    await tester.pumpAndSettle();
  }

  /// Ouvre la feuille d'édition du panier depuis la barre de total.
  Future<void> openCartSheet(WidgetTester tester) async {
    await tester.tap(find.textContaining('article'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'SalesScreen affiche la grille produits et ajoute au panier depuis une carte',
    (tester) async {
      final db = AppDatabase.inMemory();
      await pumpSalesScreen(
        tester,
        db: db,
        products: [sampleProduct()],
      );

      expect(find.text(AppStrings.sellScreenTitle), findsOneWidget);
      expect(find.byIcon(Icons.qr_code_scanner), findsOneWidget);
      // Panier vide : pas de barre de total ni de bouton de paiement.
      expect(find.text(AppStrings.cartPayButton), findsNothing);

      await addToCartFromGrid(tester);

      expect(find.textContaining('article'), findsOneWidget);
      expect(find.text(AppStrings.cartPayButton), findsOneWidget);
      expect(find.text('1 article'), findsOneWidget);
    },
  );

  testWidgets(
    'SalesScreen ouvre la feuille panier et incrémente puis décrémente une ligne',
    (tester) async {
      final db = AppDatabase.inMemory();
      await pumpSalesScreen(tester, db: db, products: [sampleProduct()]);

      await addToCartFromGrid(tester);
      expect(find.text('1 article'), findsOneWidget);

      await openCartSheet(tester);

      // « Produit p1 » apparaît dans la grille ET dans la ligne de panier.
      expect(find.text('Produit p1'), findsNWidgets(2));
      // La quantité apparaît dans le badge de la carte ET le stepper de la ligne.
      expect(find.text('1'), findsNWidgets(2));

      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      expect(find.text('2'), findsNWidgets(2));

      await tester.tap(find.byIcon(Icons.remove));
      await tester.pumpAndSettle();
      expect(find.text('1'), findsNWidgets(2));
    },
  );

  testWidgets(
    'SalesScreen supprime une ligne depuis la feuille panier',
    (tester) async {
      final db = AppDatabase.inMemory();
      await pumpSalesScreen(tester, db: db, products: [sampleProduct()]);

      await addToCartFromGrid(tester);
      await openCartSheet(tester);
      expect(find.text('Produit p1'), findsNWidgets(2));

      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pumpAndSettle();

      // La feuille se referme automatiquement et le panier redevient vide.
      expect(find.text('Produit p1'), findsOneWidget); // toujours dans la grille
      expect(find.text(AppStrings.cartPayButton), findsNothing);
    },
  );

  testWidgets(
    'SalesScreen ouvre le dialogue de paiement et confirme',
    (tester) async {
      final db = AppDatabase.inMemory();
      await pumpSalesScreen(tester, db: db, products: [sampleProduct()]);

      await addToCartFromGrid(tester);

      await tester.tap(find.text(AppStrings.cartPayButton));
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.paymentTitle), findsOneWidget);
      expect(find.text(AppStrings.paymentTotalLabel), findsOneWidget);

      await tester.enterText(
        find.byWidgetPredicate(
          (widget) =>
              widget is TextField &&
              widget.decoration?.labelText ==
                  AppStrings.paymentAmountTenderedLabel,
        ),
        '5000',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text(AppStrings.paymentConfirmButton));
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.paymentSuccess), findsOneWidget);
      expect(find.text(AppStrings.cartPayButton), findsNothing);
    },
  );

  testWidgets(
    'SalesScreen pèse un produit au kilo : 250 g saisis via la feuille',
    (tester) async {
      final db = AppDatabase.inMemory();
      await pumpSalesScreen(
        tester,
        db: db,
        products: [
          sampleProduct(
            id: 'kg1',
            unit: 'kg',
            quantityScale: 1000,
            salePriceMinor: 5000,
          ),
        ],
      );

      // Un produit au poids n'ajoute pas 1 kg d'office : la feuille de
      // pesée s'ouvre d'abord.
      await tester.tap(find.text('Produit kg1'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Quantité vendue en kg'), findsOneWidget);
      expect(find.textContaining('Disponible : 1 kg'), findsOneWidget);
      expect(find.text('50 g'), findsOneWidget);
      expect(find.text('1 kg'), findsOneWidget);

      await tester.tap(find.text('250 g'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Total :'), findsOneWidget);
      expect(find.textContaining(RegExp('1.?250 Ar')), findsOneWidget);

      await tester.tap(find.text('Ajouter au panier'));
      await tester.pumpAndSettle();

      expect(find.text('1 article'), findsOneWidget);
      // Badge de la carte : 0.25 au panier.
      expect(find.text('0.25'), findsOneWidget);
    },
  );

  testWidgets(
    'SalesScreen refuse un poids supérieur au stock disponible',
    (tester) async {
      final db = AppDatabase.inMemory();
      await pumpSalesScreen(
        tester,
        db: db,
        products: [
          sampleProduct(
            id: 'kg2',
            unit: 'kg',
            quantityScale: 1000,
            salePriceMinor: 5000,
          ),
        ],
      );

      await tester.tap(find.text('Produit kg2'));
      await tester.pumpAndSettle();

      // Stock factice : 1000 unités internes = 1 kg. 2 kg doivent être refusés.
      await tester.enterText(
        find.widgetWithText(TextField, 'Quantité en kg'),
        '2',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ajouter au panier'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Stock insuffisant'), findsOneWidget);
      // La feuille reste ouverte, le panier est toujours vide.
      expect(find.text('Ajouter au panier'), findsOneWidget);
      expect(find.textContaining('article'), findsNothing);
    },
  );
}