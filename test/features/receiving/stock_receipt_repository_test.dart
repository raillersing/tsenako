import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/core/id_utils.dart';
import 'package:tsenako/core/money.dart';
import 'package:tsenako/core/quantity.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/receiving/data/stock_receipt_repository.dart';
import 'package:tsenako/features/receiving/domain/receiving_model.dart';

void main() {
  group('StockReceiptRepository', () {
    late AppDatabase db;
    late StockReceiptRepository repository;
    late String storeId;
    late Product product;

    setUp(() async {
      db = AppDatabase.inMemory();
      repository = StockReceiptRepository(db);
      storeId = IdUtils.newId();

      final now = TimeUtils.nowUtc();
      final categoryId = IdUtils.newId();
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
          .into(db.categories)
          .insert(
            CategoriesCompanion.insert(
              id: categoryId,
              storeId: storeId,
              name: 'Test',
              createdAtUtc: now,
            ),
          );
      final productId = IdUtils.newId();
      await db
          .into(db.products)
          .insert(
            ProductsCompanion.insert(
              id: productId,
              storeId: storeId,
              categoryId: Value(categoryId),
              internalCode: 'RIZ-1KG',
              name: 'Riz 1kg',
              unit: 'kg',
              quantityScale: const Value(1000),
              salePriceMinor: 4500,
              trackExpiry: const Value(false),
              createdAtUtc: now,
              updatedAtUtc: now,
            ),
          );
      product = (await db.select(db.products).get()).first;
    });

    tearDown(() async {
      await db.close();
    });

    ReceivingInput buildInput({
      String? documentNumber,
      List<ReceivingLineInput>? lines,
      DateTime? receiptDate,
    }) {
      return ReceivingInput(
        storeId: storeId,
        documentNumber: documentNumber ?? 'REC-001',
        lines: lines ?? [],
        receiptDate: receiptDate ?? DateTime(2026, 8, 26),
      );
    }

    test('createReceipt refuse une réception vide', () async {
      final result = await repository.createReceipt(buildInput());

      expect(result.isFailure, isTrue);
      expect(result.error, StockReceiptError.emptyReceipt);
    });

    test('createReceipt refuse un numéro de document vide', () async {
      final result = await repository.createReceipt(
        buildInput(
          documentNumber: '',
          lines: [
            ReceivingLineInput(
              product: product,
              quantity: Quantity.fromScaled(1000)!,
              unitCost: Money.fromMinor(3500)!,
            ),
          ],
        ),
      );

      expect(result.isFailure, isTrue);
      expect(result.error, StockReceiptError.documentNumberEmpty);
    });

    test('createReceipt crée le receipt, lots et mouvements', () async {
      final result = await repository.createReceipt(
        buildInput(
          lines: [
            ReceivingLineInput(
              product: product,
              quantity: Quantity.fromScaled(5000)!,
              unitCost: Money.fromMinor(3500)!,
              lotNumber: 'LOT-A',
            ),
          ],
        ),
      );

      expect(result.isSuccess, isTrue);
      final receiptId = result.value!;

      final receipt = await (db.select(
        db.stockReceipts,
      )..where((r) => r.id.equals(receiptId))).getSingle();
      expect(receipt.documentNumber, 'REC-001');

      final lines = await (db.select(
        db.stockReceiptLines,
      )..where((l) => l.receiptId.equals(receiptId))).get();
      expect(lines.length, 1);
      expect(lines.first.quantityReceivedScaled, 5000);

      final batches = await (db.select(
        db.stockBatches,
      )..where((b) => b.productId.equals(product.id))).get();
      expect(batches.length, 1);
      expect(batches.first.lotNumber, 'LOT-A');

      final movements = await (db.select(
        db.stockMovements,
      )..where((m) => m.sourceId.equals(receiptId))).get();
      expect(movements.length, 1);
      expect(movements.first.movementType, 'receipt_in');
      expect(movements.first.quantitySignedScaled, 5000);
    });

    test(
      'createReceipt exige une expiration si trackExpiry est true',
      () async {
        final productId = IdUtils.newId();
        final now = TimeUtils.nowUtc();
        await db
            .into(db.products)
            .insert(
              ProductsCompanion.insert(
                id: productId,
                storeId: storeId,
                internalCode: 'LAIT',
                name: 'Lait',
                unit: 'L',
                quantityScale: const Value(1000),
                salePriceMinor: 2500,
                trackExpiry: const Value(true),
                createdAtUtc: now,
                updatedAtUtc: now,
              ),
            );
        final tracked = await (db.select(
          db.products,
        )..where((p) => p.id.equals(productId))).getSingle();

        final result = await repository.createReceipt(
          buildInput(
            lines: [
              ReceivingLineInput(
                product: tracked,
                quantity: Quantity.fromScaled(2000)!,
                unitCost: Money.fromMinor(1500)!,
              ),
            ],
          ),
        );

        expect(result.isFailure, isTrue);
        expect(result.error, StockReceiptError.expiryRequired);
      },
    );

    test('createReceipt refuse une date de péremption passée', () async {
      final productId = IdUtils.newId();
      final now = TimeUtils.nowUtc();
      await db
          .into(db.products)
          .insert(
            ProductsCompanion.insert(
              id: productId,
              storeId: storeId,
              internalCode: 'LAIT',
              name: 'Lait',
              unit: 'L',
              quantityScale: const Value(1000),
              salePriceMinor: 2500,
              trackExpiry: const Value(true),
              createdAtUtc: now,
              updatedAtUtc: now,
            ),
          );
      final tracked = await (db.select(
        db.products,
      )..where((p) => p.id.equals(productId))).getSingle();

      final result = await repository.createReceipt(
        buildInput(
          lines: [
            ReceivingLineInput(
              product: tracked,
              quantity: Quantity.fromScaled(2000)!,
              unitCost: Money.fromMinor(1500)!,
              expiryDate: DateTime(2020, 1, 1),
            ),
          ],
        ),
      );

      expect(result.isFailure, isTrue);
      expect(result.error, StockReceiptError.expiryInvalid);
    });
  });
}
