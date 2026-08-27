import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/app/providers.dart';
import 'package:tsenako/core/app_strings.dart';
import 'package:tsenako/core/result.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/onboarding/data/settings_repository.dart';
import 'package:tsenako/features/sales/data/sale_repository.dart';
import 'package:tsenako/features/sales/domain/cart_model.dart';
import 'package:tsenako/features/sales/presentation/cart_controller.dart';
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

  Widget pumpWithCart(
    WidgetTester tester,
    CartController controller,
    _FakeSettingsRepository settingsFake,
    _FakeSaleRepository saleFake,
    _FakeStockRepository stockFake,
  ) {
    addTearDown(() => settingsFake.close());
    return ProviderScope(
      overrides: [
        cartControllerProvider.overrideWith((ref) => controller),
        settingsRepositoryProvider.overrideWith((ref) => settingsFake),
        saleRepositoryProvider.overrideWith((ref) => saleFake),
        stockRepositoryProvider.overrideWith((ref) => stockFake),
        currentStoreProvider.overrideWith((ref) => Future.value(sampleStore())),
      ],
      child: const MaterialApp(home: SalesScreen()),
    );
  }

  testWidgets('SalesScreen affiche le panier vide', (tester) async {
    final db = AppDatabase.inMemory();
    await tester.pumpWidget(
      pumpWithCart(
        tester,
        CartController()..clear(),
        _FakeSettingsRepository(db),
        _FakeSaleRepository(db),
        _FakeStockRepository(db),
      ),
    );

    expect(find.text(AppStrings.sellScreenTitle), findsOneWidget);
    expect(find.text(AppStrings.cartEmptyTitle), findsOneWidget);
    expect(find.text(AppStrings.cartAddProduct), findsOneWidget);
    expect(find.byIcon(Icons.qr_code_scanner), findsOneWidget);
  });

  testWidgets('SalesScreen affiche les lignes du panier et le total', (
    tester,
  ) async {
    final db = AppDatabase.inMemory();
    final settingsFake = _FakeSettingsRepository(db);
    final saleFake = _FakeSaleRepository(db);
    final stockFake = _FakeStockRepository(db);
    final controller = CartController()
      ..addProduct(sampleProduct(), stockScaled: 1000);
    await tester.pumpWidget(
      pumpWithCart(tester, controller, settingsFake, saleFake, stockFake),
    );
    await tester.pumpAndSettle();

    expect(find.text('Produit p1'), findsOneWidget);
    expect(find.text(AppStrings.cartTotalLabel), findsOneWidget);
    expect(find.text(AppStrings.cartPayButton), findsOneWidget);
    expect(find.textContaining('Ar'), findsWidgets);
  });

  testWidgets('SalesScreen incrémente la quantité depuis l\'UI', (
    tester,
  ) async {
    final db = AppDatabase.inMemory();
    final settingsFake = _FakeSettingsRepository(db);
    final saleFake = _FakeSaleRepository(db);
    final stockFake = _FakeStockRepository(db);
    final controller = CartController()
      ..addProduct(sampleProduct(), quantityScaled: 1, stockScaled: 1000);
    await tester.pumpWidget(
      pumpWithCart(tester, controller, settingsFake, saleFake, stockFake),
    );
    await tester.pumpAndSettle();

    expect(find.text('1'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.add_circle_outline));
    await tester.pumpAndSettle();

    expect(find.text('2'), findsOneWidget);
  });

  testWidgets('SalesScreen décrémente la quantité depuis l\'UI', (
    tester,
  ) async {
    final db = AppDatabase.inMemory();
    final settingsFake = _FakeSettingsRepository(db);
    final saleFake = _FakeSaleRepository(db);
    final stockFake = _FakeStockRepository(db);
    final controller = CartController()
      ..addProduct(sampleProduct(), quantityScaled: 2, stockScaled: 1000);
    await tester.pumpWidget(
      pumpWithCart(tester, controller, settingsFake, saleFake, stockFake),
    );
    await tester.pumpAndSettle();

    expect(find.text('2'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.remove_circle_outline));
    await tester.pumpAndSettle();

    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('SalesScreen supprime une ligne depuis l\'UI', (tester) async {
    final db = AppDatabase.inMemory();
    final settingsFake = _FakeSettingsRepository(db);
    final saleFake = _FakeSaleRepository(db);
    final stockFake = _FakeStockRepository(db);
    final controller = CartController()
      ..addProduct(sampleProduct(), stockScaled: 1000);
    await tester.pumpWidget(
      pumpWithCart(tester, controller, settingsFake, saleFake, stockFake),
    );
    await tester.pumpAndSettle();

    expect(find.text('Produit p1'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();

    expect(find.text('Produit p1'), findsNothing);
    expect(find.text(AppStrings.cartEmptyTitle), findsOneWidget);
  });

  testWidgets('SalesScreen ouvre le dialogue de paiement et confirme', (
    tester,
  ) async {
    final db = AppDatabase.inMemory();
    final settingsFake = _FakeSettingsRepository(db);
    final saleFake = _FakeSaleRepository(db);
    final stockFake = _FakeStockRepository(db);
    final controller = CartController()
      ..addProduct(sampleProduct(), stockScaled: 1000);
    await tester.pumpWidget(
      pumpWithCart(tester, controller, settingsFake, saleFake, stockFake),
    );
    await tester.pumpAndSettle();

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
    expect(find.text(AppStrings.cartEmptyTitle), findsOneWidget);
  });
}
