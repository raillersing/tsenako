import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/app/providers.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/catalog/data/category_repository.dart';
import 'package:tsenako/features/catalog/presentation/categories_list_screen.dart';

void main() {
  group('CategoriesListScreen', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase.inMemory();
    });

    tearDown(() async {
      await db.close();
    });

    Future<String> createStore() async {
      final id = 'store-cat-ui';
      final now = TimeUtils.nowUtc();
      await db
          .into(db.stores)
          .insert(
            StoresCompanion.insert(
              id: id,
              name: 'Magasin UI',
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

    testWidgets('affiche l\'état vide quand il n\'y a pas de catégories', (
      tester,
    ) async {
      await createStore();
      await tester.pumpWidget(wrap(const CategoriesListScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Catégories'), findsOneWidget);
      expect(find.text('Aucune catégorie'), findsOneWidget);
      expect(find.text('Ajouter une catégorie'), findsOneWidget);
    });

    testWidgets('liste les catégories actives', (tester) async {
      final storeId = await createStore();
      final repository = CategoryRepository(db);
      await repository.create(storeId: storeId, name: 'Boissons');
      await repository.create(storeId: storeId, name: 'Fruits');

      await tester.pumpWidget(wrap(const CategoriesListScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Boissons'), findsOneWidget);
      expect(find.text('Fruits'), findsOneWidget);
    });

    testWidgets('ouvre le formulaire d\'ajout au tap sur FAB', (tester) async {
      await createStore();
      await tester.pumpWidget(wrap(const CategoriesListScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();

      expect(find.text('Nouvelle catégorie'), findsOneWidget);
      expect(find.text('Nom de la catégorie'), findsOneWidget);
    });

    testWidgets('crée une catégorie depuis le formulaire', (tester) async {
      await createStore();
      await tester.pumpWidget(wrap(const CategoriesListScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'Épicerie');
      await tester.tap(find.widgetWithText(FilledButton, 'Créer'));
      await tester.pumpAndSettle();

      expect(find.text('Épicerie'), findsOneWidget);
    });
  });
}
