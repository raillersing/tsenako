import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/core/id_utils.dart';
import 'package:tsenako/core/money.dart';
import 'package:tsenako/core/quantity.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/receiving/data/stock_receipt_repository.dart';
import 'package:tsenako/features/receiving/domain/receiving_model.dart';
import 'package:tsenako/features/sales/data/sale_repository.dart';
import 'package:tsenako/features/sales/domain/cart_model.dart';
import 'package:tsenako/features/sales/presentation/payment_dialog.dart';

void main() {
  group('SaleRepository', () {
    late AppDatabase db;
    late SaleRepository repository;
    late StockReceiptRepository stockReceiptRepository;
    late String storeId;
    late String accountId;
    late Product product;

    setUp(() async {
      db = AppDatabase.inMemory();
      repository = SaleRepository(db);
      stockReceiptRepository = StockReceiptRepository(db);
      storeId = IdUtils.newId();
      accountId = IdUtils.newId();
      final productId = IdUtils.newId();
      final now = TimeUtils.nowUtc();

      await db
          .into(db.stores)
          .insert(
            StoresCompanion.insert(
              id: storeId,
              name: 'Magasin test',
              createdAtUtc: now,
              updatedAtUtc: now,
            ),
          );

      await db
          .into(db.cashAccounts)
          .insert(
            CashAccountsCompanion.insert(
              id: accountId,
              storeId: storeId,
              name: 'Caisse',
              accountType: 'cash',
              createdAtUtc: now,
            ),
          );

      await db
          .into(db.products)
          .insert(
            ProductsCompanion.insert(
              id: productId,
              storeId: storeId,
              internalCode: 'P001',
              name: 'Produit test',
              unit: 'pc',
              salePriceMinor: 2500,
              createdAtUtc: now,
              updatedAtUtc: now,
            ),
          );

      product = await (db.select(
        db.products,
      )..where((p) => p.id.equals(productId))).getSingle();
    });

    tearDown(() => db.close());

    Future<void> receiveStock(int quantityScaled) async {
      final result = await stockReceiptRepository.createReceipt(
        ReceivingInput(
          storeId: storeId,
          documentNumber: 'REC-001',
          lines: [
            ReceivingLineInput(
              product: product,
              quantity: Quantity.fromScaled(quantityScaled)!,
              unitCost: Money.fromMinor(1500)!,
            ),
          ],
          receiptDate: DateTime(2026, 8, 26),
        ),
      );
      expect(result.isSuccess, isTrue);
    }

    test(
      'SaleRepository crée une vente, alloue les lots FEFO, '
      'enregistre les mouvements de sortie, le paiement et l\'écriture caisse',
      () async {
        await receiveStock(10 * product.quantityScale);

        final payment = PaymentResult(
          cashAccountId: accountId,
          tenderedMinor: 5000,
        );
        final cart = [
          CartLine(product: product, quantityScaled: product.quantityScale),
          CartLine(product: product, quantityScaled: product.quantityScale * 2),
        ];

        final result = await repository.createSaleFromCart(
          storeId: storeId,
          lines: cart,
          payment: payment,
        );

        expect(result.isSuccess, isTrue);
        final saleId = result.value;
        expect(saleId, isA<String>());

        final sale = await (db.select(
          db.sales,
        )..where((s) => s.id.equals(saleId!))).getSingle();
        expect(sale.storeId, storeId);
        expect(sale.totalMinor, 7500);
        expect(sale.netAmountMinor, 7500);

        final lines = await (db.select(
          db.saleLines,
        )..where((l) => l.saleId.equals(saleId!))).get();
        expect(lines.length, 2);
        expect(lines.fold(0, (sum, l) => sum + l.lineTotalMinor), 7500);
        expect(lines.first.unitCostSnapshotMinor, 1500);

        final allocations = await (db.select(db.saleBatchAllocations)).get();
        expect(allocations.length, 2);
        expect(
          allocations.fold(0, (sum, a) => sum + a.quantityAllocatedScaled),
          3 * product.quantityScale,
        );

        final movements =
            await (db.select(db.stockMovements)..where(
                  (m) =>
                      m.sourceId.equals(saleId!) &
                      m.movementType.equals('sale_out'),
                ))
                .get();
        expect(movements.length, 2);
        expect(
          movements.fold(0, (sum, m) => sum + m.quantitySignedScaled),
          -3 * product.quantityScale,
        );

        final payments = await (db.select(
          db.payments,
        )..where((p) => p.saleId.equals(saleId!))).get();
        expect(payments.length, 1);
        expect(payments.first.amountMinor, 7500);
        expect(payments.first.cashAccountId, accountId);

        final entries =
            await (db.select(db.cashLedgerEntries)..where(
                  (e) =>
                      e.sourceId.equals(saleId!) & e.sourceType.equals('sale'),
                ))
                .get();
        expect(entries.length, 1);
        expect(entries.first.amountSignedMinor, 7500);
        expect(entries.first.cashAccountId, accountId);
      },
    );

    test('SaleRepository refuse un panier vide', () async {
      final payment = PaymentResult(cashAccountId: accountId, tenderedMinor: 0);

      final result = await repository.createSaleFromCart(
        storeId: storeId,
        lines: const [],
        payment: payment,
      );

      expect(result.isFailure, isTrue);
      expect(result.error, SaleError.emptyCart);
    });

    test('SaleRepository refuse une vente sans stock suffisant', () async {
      await receiveStock(1 * product.quantityScale);

      final payment = PaymentResult(
        cashAccountId: accountId,
        tenderedMinor: 10000,
      );
      final cart = [
        CartLine(product: product, quantityScaled: product.quantityScale * 2),
      ];

      final result = await repository.createSaleFromCart(
        storeId: storeId,
        lines: cart,
        payment: payment,
      );

      expect(result.isFailure, isTrue);
      expect(result.error, SaleError.insufficientStock);
    });

    test('SaleRepository alloue les lots par ordre FEFO', () async {
      final now = TimeUtils.nowUtc();
      final batchA = IdUtils.newId();
      final batchB = IdUtils.newId();
      // Dates d'expiration relatives a aujourd'hui : la logique FEFO filtre
      // les lots expires, la fixture "proche" doit donc rester valide.
      DateTime daysFromNow(int days) {
        final base = DateTime.now();
        final today = DateTime(base.year, base.month, base.day);
        return today.add(Duration(days: days));
      }

      await db
          .into(db.stockBatches)
          .insert(
            StockBatchesCompanion.insert(
              id: batchA,
              productId: product.id,
              expiryDate: Value(daysFromNow(20)),
              receivedDate: DateTime(2026, 8, 20),
              createdAtUtc: now,
            ),
          );
      await db
          .into(db.stockBatches)
          .insert(
            StockBatchesCompanion.insert(
              id: batchB,
              productId: product.id,
              expiryDate: Value(daysFromNow(5)),
              receivedDate: DateTime(2026, 8, 15),
              createdAtUtc: now,
            ),
          );

      final op = IdUtils.newOperationId();
      await db
          .into(db.stockMovements)
          .insert(
            StockMovementsCompanion.insert(
              id: IdUtils.newId(),
              storeId: storeId,
              productId: product.id,
              batchId: Value(batchA),
              movementType: 'receipt_in',
              quantitySignedScaled: 5 * product.quantityScale,
              operationId: op,
              movementDate: DateTime(2026, 8, 20),
              createdAtUtc: now,
            ),
          );
      await db
          .into(db.stockMovements)
          .insert(
            StockMovementsCompanion.insert(
              id: IdUtils.newId(),
              storeId: storeId,
              productId: product.id,
              batchId: Value(batchB),
              movementType: 'receipt_in',
              quantitySignedScaled: 5 * product.quantityScale,
              operationId: op,
              movementDate: DateTime(2026, 8, 15),
              createdAtUtc: now,
            ),
          );

      final payment = PaymentResult(
        cashAccountId: accountId,
        tenderedMinor: 5000,
      );
      final cart = [
        CartLine(product: product, quantityScaled: product.quantityScale * 3),
      ];

      final result = await repository.createSaleFromCart(
        storeId: storeId,
        lines: cart,
        payment: payment,
      );

      expect(result.isSuccess, isTrue);
      final saleId = result.value!;

      final saleLines = await (db.select(
        db.saleLines,
      )..where((l) => l.saleId.equals(saleId))).get();
      expect(saleLines.length, 1);

      final allocations = await (db.select(
        db.saleBatchAllocations,
      )..where((a) => a.saleLineId.equals(saleLines.first.id))).get();
      expect(allocations.length, 1);
      expect(
        allocations.first.batchId,
        batchB,
        reason: 'FEFO doit allouer le lot expirant le plus tôt',
      );
      expect(
        allocations.first.quantityAllocatedScaled,
        3 * product.quantityScale,
      );
    });
  });
}
