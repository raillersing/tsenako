import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/app/providers.dart';
import 'package:tsenako/core/money.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/catalog/data/barcode_utils.dart';
import 'package:tsenako/features/catalog/data/product_repository.dart';
import 'package:tsenako/features/catalog/presentation/barcode_scanner_screen.dart';

void main() {
  group('Barcode scan logic', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase.inMemory();
    });

    tearDown(() async {
      await db.close();
    });

    Future<String> createStore() async {
      final id = 'store-scan';
      final now = TimeUtils.nowUtc();
      await db
          .into(db.stores)
          .insert(
            StoresCompanion.insert(
              id: id,
              name: 'Magasin Scan',
              createdAtUtc: now,
              updatedAtUtc: now,
            ),
          );
      return id;
    }

    test('BarcodeUtils valide un vrai EAN-13 de test', () {
      // 13 chiffres avec checksum valide généré.
      expect(BarcodeUtils.isValidStandardBarcode('5901234123457'), isTrue);
    });

    test(
      'findByBarcode retrouve un produit après ajout de code-barre',
      () async {
        final storeId = await createStore();
        final products = ProductRepository(db);
        final product = (await products.create(
          storeId: storeId,
          input: ProductInput(
            name: 'Riz',
            internalCode: 'RIZ',
            unit: 'sac',
            salePrice: Money.fromMinor(1000)!,
          ),
        )).value!;

        await products.addBarcode(
          productId: product.id,
          rawCode: '5901234123457',
        );

        final found = await products.findByBarcode(storeId, '5901234123457');
        expect(found, isNotNull);
        expect(found!.id, product.id);
      },
    );
  });

  group('BarcodeScannerScreen', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase.inMemory();
    });

    tearDown(() async {
      await db.close();
    });

    Future<String> createStore() async {
      final id = 'store-scan-ui';
      final now = TimeUtils.nowUtc();
      await db
          .into(db.stores)
          .insert(
            StoresCompanion.insert(
              id: id,
              name: 'Magasin Scan UI',
              createdAtUtc: now,
              updatedAtUtc: now,
            ),
          );
      return id;
    }

    Widget wrap(Widget child) {
      return ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(home: child),
      );
    }

    testWidgets('affiche le titre de l\'écran', (tester) async {
      await createStore();
      await tester.pumpWidget(wrap(const BarcodeScannerScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Scanner un produit'), findsOneWidget);
    });
  });
}
