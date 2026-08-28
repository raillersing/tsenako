import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/app/providers.dart';
import 'package:tsenako/core/app_strings.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/catalog/data/category_repository.dart';
import 'package:tsenako/features/catalog/presentation/product_form_screen.dart';

void main() {
  group('ProductFormScreen', () {
    late AppDatabase db;
    late String storeId;

    setUp(() async {
      db = AppDatabase.inMemory();
      storeId = 'store-screen';
      final now = TimeUtils.nowUtc();
      await db
          .into(db.stores)
          .insert(
            StoresCompanion.insert(
              id: storeId,
              name: 'Magasin Écran',
              createdAtUtc: now,
              updatedAtUtc: now,
            ),
          );
      await CategoryRepository(db).create(storeId: storeId, name: 'Épicerie');
    });

    tearDown(() async {
      await db.close();
    });

    Widget wrap(Widget child) => ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: child,
    );

    testWidgets('affiche les champs pour un nouveau produit', (tester) async {
      await tester.pumpWidget(
        wrap(const MaterialApp(home: ProductFormScreen())),
      );
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.productNewTitle), findsOneWidget);
      expect(find.text(AppStrings.productNameLabel), findsOneWidget);
      expect(find.text(AppStrings.productInternalCodeLabel), findsOneWidget);
      expect(find.text(AppStrings.productUnitLabel), findsOneWidget);
      expect(find.text(AppStrings.productSalePriceLabel), findsOneWidget);
    });

    testWidgets('crée un produit et revient à l\'écran appelant', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: FilledButton(
                    onPressed: () async {
                      final saved = await Navigator.of(context).push<bool>(
                        MaterialPageRoute(
                          builder: (_) => const ProductFormScreen(),
                        ),
                      );
                      if (saved == true && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Produit enregistré.')),
                        );
                      }
                    },
                    child: const Text('Ouvrir'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ouvrir'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(1), 'Riz 1kg');
      await tester.enterText(find.byType(TextField).at(2), 'RIZ-001');
      await tester.enterText(find.byType(TextField).at(3), 'kg');
      await tester.ensureVisible(find.byType(TextField).at(5));
      await tester.enterText(find.byType(TextField).at(5), '4500');
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byType(DropdownButton<String?>));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButton<String?>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Épicerie').last);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byType(FilledButton).last);
      await tester.tap(find.byType(FilledButton).last);
      await tester.pumpAndSettle();

      expect(find.text('Produit enregistré.'), findsOneWidget);
    });

    testWidgets('désactive le bouton si les champs obligatoires sont vides', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(const MaterialApp(home: ProductFormScreen())),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byType(FilledButton).first);
      final button = tester.widget<FilledButton>(
        find.byType(FilledButton).first,
      );
      expect(button.onPressed, isNull);
    });
  });
}
