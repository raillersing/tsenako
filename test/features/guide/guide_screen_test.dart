import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/app/providers.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/guide/presentation/guide_screen.dart';
import 'package:tsenako/features/home/presentation/home_screen.dart';

void main() {
  group('GuideScreen', () {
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
              id: 'store-home-guide',
              name: 'Magasin',
              createdAtUtc: now,
              updatedAtUtc: now,
            ),
          );
    }

    Widget homeWrap() => ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const MaterialApp(home: HomeScreen()),
    );

    testWidgets('l\'écran d\'accueil propose le guide et l\'import Excel', (
      tester,
    ) async {
      await createStore();
      await tester.pumpWidget(homeWrap());
      await tester.pumpAndSettle();

      // Icône guide dans la barre supérieure + puce raccourci.
      expect(find.byTooltip("Guide d'utilisation"), findsOneWidget);
      expect(find.text('Importer Excel'), findsOneWidget);
      expect(find.text('Guide'), findsOneWidget);

      // L'icône guide de la barre supérieure ouvre le guide.
      await tester.tap(find.byTooltip("Guide d'utilisation"));
      await tester.pumpAndSettle();
      expect(find.textContaining('Bienvenue dans Tsenako'), findsOneWidget);
    });

    testWidgets('affiche l\'accueil du guide et ses sections', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: GuideScreen()));
      await tester.pumpAndSettle();

      // Accueil + raccourcis d'action.
      expect(find.textContaining('Bienvenue dans Tsenako'), findsOneWidget);
      expect(find.text('Importer Excel'), findsOneWidget);
      expect(find.text('Réception'), findsOneWidget);

      // Les huit sections sont présentes (titres visibles même repliées).
      expect(find.text('1. Créer vos produits'), findsOneWidget);
      expect(find.text('3. Vendre en caisse'), findsOneWidget);
      // La dernière section est hors écran : on défile jusqu'à elle.
      await tester.scrollUntilVisible(
        find.text('8. Bon à savoir'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('8. Bon à savoir'), findsOneWidget);
    });

    testWidgets('déplie une section et montre les étapes numérotées', (
      tester,
    ) async {
      await tester.pumpWidget(const MaterialApp(home: GuideScreen()));
      await tester.pumpAndSettle();

      // Repliée : les étapes ne sont pas visibles.
      expect(find.textContaining('Ouvrez l\'onglet « Ventes »'), findsNothing);

      await tester.ensureVisible(find.text('3. Vendre en caisse'));
      await tester.tap(find.text('3. Vendre en caisse'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Ouvrez l\'onglet « Ventes »'), findsOneWidget);
      expect(
        find.textContaining('de 0,05 à 1 kg par exemple'),
        findsOneWidget,
      );
 expect(find.textContaining('la monnaie à'), findsOneWidget);
    });

    testWidgets('chaque section est repliable par défaut (pas de mur de '
        'texte à l\'ouverture)', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: GuideScreen()));
      await tester.pumpAndSettle();

      // Aucune étape visible avant dépliage.
      expect(find.textContaining('Préparez un fichier .xlsx'), findsNothing);
      expect(find.textContaining('Ouvrez « Plus → Réception'), findsNothing);

      await tester.ensureVisible(find.text('2. Remplir l\'inventaire avec un fichier Excel'));
      await tester.tap(find.text('2. Remplir l\'inventaire avec un fichier Excel'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Préparez un fichier .xlsx'), findsOneWidget);
      // Les autres restent discrètes.
      expect(find.textContaining('Ouvrez « Plus → Réception'), findsNothing);
    });
  });
}