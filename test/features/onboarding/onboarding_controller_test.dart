import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tsenako/app/providers.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/onboarding/data/settings_repository.dart';

void main() {
  group('OnboardingController', () {
    late AppDatabase db;
    late SettingsRepository repository;
    late ProviderContainer container;

    setUp(() {
      db = AppDatabase.inMemory();
      repository = SettingsRepository(db);
      container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          settingsRepositoryProvider.overrideWithValue(repository),
        ],
      );
    });

    tearDown(() async {
      container.dispose();
      await db.close();
    });

    test('état initial', () {
      final state = container.read(onboardingControllerProvider);
      expect(state.step, 0);
      expect(state.storeName, '');
      expect(state.completed, false);
    });

    test('setStoreName met à jour l\'état', () {
      final controller = container.read(onboardingControllerProvider.notifier);
      controller.setStoreName('Mon magasin');
      expect(
        container.read(onboardingControllerProvider).storeName,
        'Mon magasin',
      );
    });

    test('nextStep bloque si nom vide', () {
      final controller = container.read(onboardingControllerProvider.notifier);
      controller.nextStep();
      expect(container.read(onboardingControllerProvider).step, 0);
      expect(container.read(onboardingControllerProvider).error, isNotNull);
    });

    test('nextStep avance si nom rempli', () {
      final controller = container.read(onboardingControllerProvider.notifier);
      controller.setStoreName('Magasin');
      controller.nextStep();
      expect(container.read(onboardingControllerProvider).step, 1);
      expect(container.read(onboardingControllerProvider).error, isNull);
    });

    test('finish termine l\'onboarding', () async {
      final controller = container.read(onboardingControllerProvider.notifier);
      controller.setStoreName('Magasin final');
      // Avance jusqu'à la dernière étape (5).
      for (var i = 0; i < 5; i++) {
        controller.nextStep();
      }
      expect(container.read(onboardingControllerProvider).step, 5);

      await controller.finish();
      expect(container.read(onboardingControllerProvider).completed, isTrue);

      final store = await repository.getStore();
      expect(store, isNotNull);
      expect(store!.name, 'Magasin final');
    });

    test('finish bloque avec PIN trop court', () async {
      final controller = container.read(onboardingControllerProvider.notifier);
      controller.setStoreName('Magasin');
      controller.setOwnerPin('12');
      for (var i = 0; i < 5; i++) {
        controller.nextStep();
      }
      await controller.finish();
      expect(container.read(onboardingControllerProvider).completed, isFalse);
      expect(container.read(onboardingControllerProvider).error, isNotNull);
    });
  });
}
