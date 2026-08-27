import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/app/providers.dart';
import 'package:tsenako/core/app_strings.dart';
import 'package:tsenako/core/result.dart';
import 'package:tsenako/features/inventory/presentation/inventory_controller.dart';
import 'package:tsenako/features/inventory/presentation/inventory_count_screen.dart';
import 'package:tsenako/features/inventory/presentation/inventory_screen.dart';

final _dummyDate = DateTime.utc(2024, 1, 1);

class FakeInventoryRepository implements InventoryRepository {
  final List<InventoryCountView> _counts = [];
  final Map<String, String> _productNames = {};
  final Map<String, int> _expectedByProduct = {};
  int _idSeq = 0;

  void registerProduct(String id, String name, {int expected = 0}) {
    _productNames[id] = name;
    _expectedByProduct[id] = expected;
  }

  @override
  Future<AppResult<InventoryCountView, InventoryError>> createCount({
    required String storeId,
    required DateTime countDate,
  }) async {
    _idSeq++;
    final id = 'count-$_idSeq';
    final count = InventoryCountView(
      id: id,
      storeId: storeId,
      countDate: countDate,
      status: 'draft',
      lines: const [],
    );
    _counts.add(count);
    return Success(count);
  }

  @override
  Future<AppResult<InventoryCountView, InventoryError>> getCount(
    String countId,
  ) async {
    for (final count in _counts) {
      if (count.id == countId) return Success(count);
    }
    return const Failure(InventoryError.countNotFound);
  }

  @override
  Future<AppResult<List<InventoryCountView>, InventoryError>> listCounts(
    String storeId,
  ) async {
    return Success(_counts.where((c) => c.storeId == storeId).toList());
  }

  @override
  Future<AppResult<void, InventoryError>> addLine({
    required String countId,
    required String productId,
    String? batchId,
    required int countedQuantityScaled,
  }) async {
    final index = _counts.indexWhere((c) => c.id == countId);
    if (index == -1) return const Failure(InventoryError.countNotFound);

    final count = _counts[index];
    if (count.status == 'finalized') {
      return const Failure(InventoryError.alreadyFinalized);
    }

    final expected = _expectedByProduct[productId] ?? 0;
    final name = _productNames[productId] ?? 'Produit $productId';
    final line = InventoryLineView(
      id: 'line-${count.lines.length}',
      countId: countId,
      productId: productId,
      productName: name,
      batchId: batchId,
      countedQuantityScaled: countedQuantityScaled,
      expectedQuantityScaled: expected,
      differenceScaled: countedQuantityScaled - expected,
    );

    final updatedLines = List<InventoryLineView>.from(count.lines);
    final lineIndex = updatedLines.indexWhere(
      (l) => l.productId == productId && l.batchId == batchId,
    );
    if (lineIndex == -1) {
      updatedLines.add(line);
    } else {
      updatedLines[lineIndex] = line;
    }

    _counts[index] = InventoryCountView(
      id: count.id,
      storeId: count.storeId,
      countDate: count.countDate,
      status: count.status,
      lines: updatedLines,
    );
    return const Success(null);
  }

  @override
  Future<AppResult<void, InventoryError>> finalizeCount(
    String countId, {
    String? reason,
    String? operationId,
  }) async {
    final index = _counts.indexWhere((c) => c.id == countId);
    if (index == -1) return const Failure(InventoryError.countNotFound);
    final count = _counts[index];
    if (count.status == 'finalized') {
      return const Failure(InventoryError.alreadyFinalized);
    }
    final hasNegative = count.lines.any((l) => (l.differenceScaled ?? 0) < 0);
    if (hasNegative && (reason == null || reason.trim().isEmpty)) {
      return const Failure(InventoryError.negativeReasonRequired);
    }
    _counts[index] = InventoryCountView(
      id: count.id,
      storeId: count.storeId,
      countDate: count.countDate,
      status: 'finalized',
      lines: count.lines,
    );
    return const Success(null);
  }
}

InventoryController _buildController(FakeInventoryRepository repository) {
  return InventoryController(repository, 'store-test');
}

void main() {
  group('InventoryScreen', () {
    testWidgets('affiche l\'état vide', (tester) async {
      final repository = FakeInventoryRepository();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            inventoryControllerProvider.overrideWith(
              (ref) => _buildController(repository),
            ),
          ],
          child: const MaterialApp(home: InventoryScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.inventoryTitle), findsOneWidget);
      expect(find.text(AppStrings.inventoryEmpty), findsOneWidget);
      expect(find.text(AppStrings.inventoryNewCount), findsOneWidget);
    });

    testWidgets('liste les comptages existants', (tester) async {
      final repository = FakeInventoryRepository();
      await repository.createCount(
        storeId: 'store-test',
        countDate: _dummyDate,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            inventoryControllerProvider.overrideWith(
              (ref) => _buildController(repository),
            ),
          ],
          child: const MaterialApp(home: InventoryScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Comptage du 01/01/2024'), findsOneWidget);
      expect(find.text('Brouillon'), findsOneWidget);
      expect(find.text('Finalisé'), findsNothing);
    });

    testWidgets('crée un comptage et ouvre l\'écran de saisie', (tester) async {
      final repository = FakeInventoryRepository();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            inventoryControllerProvider.overrideWith(
              (ref) => _buildController(repository),
            ),
          ],
          child: const MaterialApp(home: InventoryScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text(AppStrings.inventoryNewCount));
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.inventoryCountTitle), findsOneWidget);
    });

    testWidgets('affiche un comptage avec écart et le finalise', (
      tester,
    ) async {
      final repository = FakeInventoryRepository();
      repository.registerProduct('prod-1', 'Riz 1kg', expected: 10000);
      final countResult = await repository.createCount(
        storeId: 'store-test',
        countDate: _dummyDate,
      );
      final countId = countResult.value!.id;
      await repository.addLine(
        countId: countId,
        productId: 'prod-1',
        countedQuantityScaled: 9500,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            inventoryControllerProvider.overrideWith(
              (ref) => _buildController(repository),
            ),
          ],
          child: MaterialApp(home: InventoryCountScreen(countId: countId)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Riz 1kg'), findsOneWidget);
      expect(find.textContaining('Attendu : 10000'), findsOneWidget);
      expect(find.textContaining('Compté : 9500'), findsOneWidget);
      expect(find.text(AppStrings.inventoryFinalize), findsOneWidget);

      await tester.tap(find.text(AppStrings.inventoryFinalize));
      await tester.pumpAndSettle();

      // Dialog motif pour écart négatif
      expect(find.text(AppStrings.inventoryReasonTitle), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'casse');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Finaliser').last);
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.inventorySuccess), findsOneWidget);
      expect(find.byIcon(Icons.add), findsNothing);
    });
  });
}
