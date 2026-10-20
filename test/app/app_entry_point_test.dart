import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/app/app.dart';
import 'package:tsenako/app/providers.dart';
import 'package:tsenako/core/id_utils.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/catalog/presentation/product_form_controller.dart';
import 'package:tsenako/features/home/presentation/home_screen.dart';
import 'package:tsenako/features/onboarding/data/settings_repository.dart';
import 'package:tsenako/features/onboarding/presentation/onboarding_screen.dart';

/// Simule le démarrage réel de l'app : le magasin est résolu de manière
/// asynchrone (comme sur appareil, où la base est interrogée hors du thread
/// UI) pendant que le point d'entrée décide quel écran afficher.
///
/// Régression : si AppEntryPoint affichait AppShell avant la résolution du
/// magasin, les controllers du shell se créaient avec un storeId vide et
/// l'accueil restait bloqué sur le spinner de chargement.
void main() {
  group('AppEntryPoint', () {
    late AppDatabase db;

    setUp(() async {
      db = AppDatabase.inMemory();
      final now = TimeUtils.nowUtc();

      await db
          .into(db.stores)
          .insert(
            StoresCompanion.insert(
              id: IdUtils.newId(),
              name: 'Magasin Test',
              createdAtUtc: now,
              updatedAtUtc: now,
            ),
          );

      // Onboarding terminé, pas de code PIN : l'app doit ouvrir le shell.
      final settings = SettingsRepository(db);
      await settings.setValue('onboarding_complete', 'true');
    });

    tearDown(() async {
      await db.close();
    });

    Future<void> pumpApp(
      WidgetTester tester,
      Completer<Store?> storeCompleter,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            // Le magasin se résout APRÈS le premier frame, comme sur appareil.
            currentStoreProvider.overrideWith((_) => storeCompleter.future),
          ],
          child: const MaterialApp(home: AppEntryPoint()),
        ),
      );
      await tester.pump();
    }

    testWidgets(
      'n\'affiche le shell qu\'après la résolution du magasin, puis l\'accueil '
      'avec ses données (pas de chargement infini)',
      (tester) async {
        final storeCompleter = Completer<Store?>();
        await pumpApp(tester, storeCompleter);

        // Porte : tant que le magasin n'est pas résolu, le shell n'est pas
        // monté et l'écran d'accueil (et ses controllers) non plus.
        expect(find.byType(HomeScreen), findsNothing);
        expect(find.byType(OnboardingScreen), findsNothing);

        storeCompleter.complete(await db.select(db.stores).getSingle());
        // pumpAndSettle peut boucler (animations hors écran de l'IndexedStack)
        // : on pompe un nombre fixe de frames pour laisser le chargement finir.
        for (var i = 0; i < 30; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }

        if (find.byType(CircularProgressIndicator).evaluate().isNotEmpty) {
          fail('Accueil encore en chargement : spinner infini reproduit.');
        }
        // L'accueil affiche son résumé : plus aucun spinner.
        expect(find.text('Votre magasin'), findsOneWidget);
        expect(find.textContaining('Valeur du stock'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.text('Magasin Test'), findsNothing); // pas l'onboarding
      },
    );

    testWidgets(
      'résout le nouveau magasin après onboarding avant la première création produit',
      (tester) async {
        // Départ réel : aucune configuration et un FutureProvider qui a déjà
        // résolu null. Le magasin ne doit pas rester absent après Commencer.
        await (db.delete(db.appSettings)).go();
        await (db.delete(db.stores)).go();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [databaseProvider.overrideWithValue(db)],
            child: const MaterialApp(home: AppEntryPoint()),
          ),
        );
        await tester.pumpAndSettle();
        final container = ProviderScope.containerOf(
          tester.element(find.byType(OnboardingScreen)),
        );
        expect(container.read(currentStoreProvider).valueOrNull, isNull);
        await tester.enterText(
          find.byType(TextField).first,
          'Magasin première ouverture',
        );
        for (var step = 0; step < 5; step++) {
          await tester.tap(find.text('Continuer'));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.text('Commencer'));
        await tester.pumpAndSettle();
        final store = container.read(currentStoreProvider).valueOrNull;
        expect(store, isNotNull);
        expect(find.byType(HomeScreen), findsOneWidget);
        final provider = productFormControllerProvider((null, null));
        final subscription = container.listen<ProductFormState>(
          provider,
          (_, _) {},
        );
        addTearDown(subscription.close);
        final form = container.read(provider.notifier);
        form.setName('Premier produit');
        form.setInternalCode('FIRST-001');
        form.setUnit('pc');
        form.setSalePrice('5000');
        await form.save();
        expect(container.read(provider).error, isNull);
        expect(container.read(provider).savedProduct?.storeId, store!.id);
        expect(await db.select(db.products).get(), hasLength(1));
      },
    );
  });
}
