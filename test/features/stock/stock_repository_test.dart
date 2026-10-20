import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/core/id_utils.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/stock/data/stock_repository.dart';

void main() {
  group('StockRepository', () {
    late AppDatabase db;
    late StockRepository repository;
    late String storeId;
    late String productId;

    setUp(() async {
      db = AppDatabase.inMemory();
      repository = StockRepository(db);
      storeId = IdUtils.newId();
      productId = IdUtils.newId();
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
    });

    tearDown(() => db.close());

    /// Date d'expiration relative a aujourd'hui : les lots "valides" des
    /// fixtures ne doivent jamais devenir expires avec le temps reel.
    DateTime daysFromNow(int days) {
      final base = DateTime.now();
      final today = DateTime(base.year, base.month, base.day);
      return today.add(Duration(days: days));
    }

    Future<String> createBatch({
      required DateTime expiryDate,
      required int initialQuantity,
    }) async {
      final batchId = IdUtils.newId();
      final now = TimeUtils.nowUtc();
      await db
          .into(db.stockBatches)
          .insert(
            StockBatchesCompanion.insert(
              id: batchId,
              productId: productId,
              expiryDate: Value(expiryDate),
              receivedDate: DateTime(2026, 8, 20),
              createdAtUtc: now,
            ),
          );
      await db
          .into(db.stockMovements)
          .insert(
            StockMovementsCompanion.insert(
              id: IdUtils.newId(),
              storeId: storeId,
              productId: productId,
              batchId: Value(batchId),
              movementType: 'receipt_in',
              quantitySignedScaled: initialQuantity,
              operationId: IdUtils.newOperationId(),
              movementDate: DateTime(2026, 8, 20),
              createdAtUtc: now,
            ),
          );
      return batchId;
    }

    test('getAvailableQuantity retourne 0 sans mouvement', () async {
      final result = await repository.getAvailableQuantity(productId);

      expect(result.isSuccess, isTrue);
      expect(result.value, 0);
    });

    test('getAvailableQuantity calcule le stock restant', () async {
      await createBatch(expiryDate: daysFromNow(10), initialQuantity: 10);
      await createBatch(expiryDate: daysFromNow(20), initialQuantity: 5);

      final result = await repository.getAvailableQuantity(productId);

      expect(result.isSuccess, isTrue);
      expect(result.value, 15);
    });

    test('getAvailableBatches ignore les lots expirés', () async {
      await createBatch(expiryDate: daysFromNow(-5), initialQuantity: 10);
      await createBatch(expiryDate: daysFromNow(10), initialQuantity: 5);

      final result = await repository.getAvailableBatches(productId);

      expect(result.isSuccess, isTrue);
      expect(result.value!.length, 1);
      expect(result.value!.first.availableScaled, 5);
    });

    test('getAvailableBatches trie par expiration croissante (FEFO)', () async {
      final batchLater = await createBatch(
        expiryDate: daysFromNow(20),
        initialQuantity: 5,
      );
      final batchSooner = await createBatch(
        expiryDate: daysFromNow(5),
        initialQuantity: 5,
      );

      final result = await repository.getAvailableBatches(productId);

      expect(result.isSuccess, isTrue);
      expect(result.value!.length, 2);
      expect(result.value!.first.batchId, batchSooner);
      expect(result.value!.last.batchId, batchLater);
    });

    test('allocateFefo consomme plusieurs lots si nécessaire', () async {
      await createBatch(expiryDate: daysFromNow(5), initialQuantity: 3);
      await createBatch(expiryDate: daysFromNow(20), initialQuantity: 5);

      final result = await repository.allocateFefo(
        productId: productId,
        quantityScaled: 6,
      );

      expect(result, isNotNull);
      final allocations = result!.when(
        success: (value) => value,
        failure: (_) => <SaleBatchAllocationInput>[],
      );
      expect(allocations.length, 2);
      expect(allocations.fold(0, (sum, a) => sum + a.quantityScaled), 6);
    });

    test('allocateFefo retourne null si stock insuffisant', () async {
      await createBatch(expiryDate: daysFromNow(10), initialQuantity: 2);

      final result = await repository.allocateFefo(
        productId: productId,
        quantityScaled: 5,
      );

      expect(result, isNull);
    });
  });
}
