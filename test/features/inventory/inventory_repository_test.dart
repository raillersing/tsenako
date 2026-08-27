import 'package:drift/drift.dart' hide isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/inventory/data/inventory_repository.dart';

Future<String> _createStore(AppDatabase db) async {
  final id = 'store-inventory-1';
  final now = TimeUtils.nowUtc();
  await db
      .into(db.stores)
      .insert(
        StoresCompanion.insert(
          id: id,
          name: 'Magasin Inventaire',
          createdAtUtc: now,
          updatedAtUtc: now,
        ),
      );
  return id;
}

Future<String> _createProduct(AppDatabase db, String storeId) async {
  final id = 'product-inventory-1';
  final now = TimeUtils.nowUtc();
  await db
      .into(db.products)
      .insert(
        ProductsCompanion.insert(
          id: id,
          storeId: storeId,
          internalCode: 'P001',
          name: 'Riz 1kg',
          unit: 'kg',
          quantityScale: const Value(1000),
          salePriceMinor: 5000,
          createdAtUtc: now,
          updatedAtUtc: now,
        ),
      );
  return id;
}

Future<void> _createStock(
  AppDatabase db,
  String storeId,
  String productId, {
  required int quantity,
}) async {
  final now = TimeUtils.nowUtc();
  final batchId = 'batch-inventory-1';
  await db
      .into(db.stockBatches)
      .insert(
        StockBatchesCompanion.insert(
          id: batchId,
          productId: productId,
          receivedDate: now,
          unitCostMinor: const Value(3000),
          createdAtUtc: now,
        ),
      );
  await db
      .into(db.stockMovements)
      .insert(
        StockMovementsCompanion.insert(
          id: 'move-inventory-in',
          storeId: storeId,
          productId: productId,
          batchId: Value(batchId),
          movementType: 'receipt_in',
          quantitySignedScaled: quantity,
          unitCostMinor: const Value(3000),
          operationId: 'op-inventory',
          movementDate: now,
          createdAtUtc: now,
        ),
      );
}

void main() {
  group('InventoryRepository', () {
    late AppDatabase db;
    late InventoryRepository repository;

    setUp(() {
      db = AppDatabase.inMemory();
      repository = InventoryRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('createCount crée un comptage au statut draft', () async {
      final storeId = await _createStore(db);

      final result = await repository.createCount(
        storeId: storeId,
        countDate: DateTime.now(),
      );

      expect(result.isSuccess, isTrue);
      final count = result.value!;
      expect(count.status, 'draft');
      expect(count.lines, isEmpty);
    });

    test('addLine ajoute une ligne et calcule l\'écart', () async {
      final storeId = await _createStore(db);
      final productId = await _createProduct(db, storeId);
      await _createStock(db, storeId, productId, quantity: 10000);

      final countResult = await repository.createCount(
        storeId: storeId,
        countDate: DateTime.now(),
      );
      final countId = countResult.value!.id;

      await repository.addLine(
        countId: countId,
        productId: productId,
        countedQuantityScaled: 9500,
      );

      final view = await repository.getCount(countId);
      expect(view.isSuccess, isTrue);
      final lines = view.value!.lines;
      expect(lines.length, 1);
      expect(lines.first.countedQuantityScaled, 9500);
      expect(lines.first.expectedQuantityScaled, 10000);
      expect(lines.first.differenceScaled, -500);
    });

    test('finalizeCount crée des mouvements d\'ajustement', () async {
      final storeId = await _createStore(db);
      final productId = await _createProduct(db, storeId);
      await _createStock(db, storeId, productId, quantity: 10000);

      final countResult = await repository.createCount(
        storeId: storeId,
        countDate: DateTime.now(),
      );
      final countId = countResult.value!.id;

      await repository.addLine(
        countId: countId,
        productId: productId,
        countedQuantityScaled: 9500,
      );

      final finalizeResult = await repository.finalizeCount(
        countId,
        reason: 'casse',
      );
      expect(finalizeResult.isSuccess, isTrue);

      final movements = await db.select(db.stockMovements).get();
      final adjustment = movements
          .where((m) => m.movementType == 'inventory_adjustment')
          .firstOrNull;
      expect(adjustment, isNotNull);
      expect(adjustment!.quantitySignedScaled, -500);
      expect(adjustment.productId, productId);

      final count = await repository.getCount(countId);
      expect(count.value!.status, 'finalized');
    });

    test('finalizeCount refuse de finaliser deux fois', () async {
      final storeId = await _createStore(db);
      final productId = await _createProduct(db, storeId);
      await _createStock(db, storeId, productId, quantity: 10000);

      final countResult = await repository.createCount(
        storeId: storeId,
        countDate: DateTime.now(),
      );
      final countId = countResult.value!.id;
      await repository.addLine(
        countId: countId,
        productId: productId,
        countedQuantityScaled: 9500,
      );
      await repository.finalizeCount(countId, reason: 'casse');

      final second = await repository.finalizeCount(countId, reason: 'casse');
      expect(second.isFailure, isTrue);
      expect(second.error, InventoryError.alreadyFinalized);
    });
  });
}
