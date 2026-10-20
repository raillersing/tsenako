import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/app/providers.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/catalog/presentation/category_form_screen.dart';

void main() {
  group('CategoryFormScreen', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase.inMemory();
    });

    tearDown(() async {
      await db.close();
    });

    Future<void> createStore() async {
      final now = TimeUtils.nowUtc();
      await db
          .into(db.stores)
          .insert(
            StoresCompanion.insert(
              id: 'store-color-ui',
              name: 'Magasin Couleurs',
              createdAtUtc: now,
              updatedAtUtc: now,
            ),
          );
    }

    Widget wrap(Widget child) {
      return ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          // currentStoreProvider est autoDispose : sans auditeur il se
          // recrée en AsyncLoading au moment du tap. On l'épingle sur le
          // magasin du test, comme le fait AppEntryPoint en production.
          currentStoreProvider.overrideWith(
            (_) => db.select(db.stores).getSingle(),
          ),
        ],
        child: MaterialApp(home: child),
      );
    }

    testWidgets(
      'propose une palette de pastilles au lieu d\'un champ hexadécimal',
      (tester) async {
        await createStore();
        await tester.pumpWidget(wrap(const CategoryFormScreen()));
        await tester.pumpAndSettle();

        // Aucun champ hex sur l'écran.
        expect(find.textContaining('Hex'), findsNothing);
        expect(find.text('#FF0000'), findsNothing);
        // Douze pastilles nommées, sélectionnables au doigt.
        expect(find.bySemanticsLabel('Couleur rouge'), findsOneWidget);
        expect(find.bySemanticsLabel('Couleur vert'), findsOneWidget);
        expect(find.bySemanticsLabel('Couleur bleu'), findsOneWidget);
        expect(
          find.bySemanticsLabel('Couleur turquoise'),
          findsOneWidget,
        );
      },
    );

    testWidgets('sélectionne une pastille et crée la catégorie avec sa couleur', (
      tester,
    ) async {
      await createStore();
      await tester.pumpWidget(wrap(const CategoryFormScreen()));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Nom de la catégorie'),
        'Boissons',
      );
      await tester.tap(find.bySemanticsLabel('Couleur turquoise'));
      await tester.pumpAndSettle();

      // La pastille sélectionnée porte la coche.
      expect(find.byIcon(Icons.check), findsOneWidget);

      await tester.ensureVisible(find.text('Créer'));
      await tester.tap(find.text('Créer'));
      await tester.pumpAndSettle();

      final stored =
          await (db.select(db.categories)
                ..where((c) => c.name.equals('Boissons')))
              .getSingle();
      expect(stored.colorHex, '#14B8A6');
    });

    testWidgets('sélectionne à nouveau une pastille pour vider la couleur', (
      tester,
    ) async {
      await createStore();
      await tester.pumpWidget(wrap(const CategoryFormScreen()));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Nom de la catégorie'),
        'Fruits',
      );
      await tester.tap(find.bySemanticsLabel('Couleur rouge'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.check), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Couleur rouge'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.check), findsNothing);

      await tester.ensureVisible(find.text('Créer'));
      await tester.tap(find.text('Créer'));
      await tester.pumpAndSettle();

      final stored =
          await (db.select(db.categories)
                ..where((c) => c.name.equals('Fruits')))
              .getSingle();
      expect(stored.colorHex, isNull);
    });
  });
}