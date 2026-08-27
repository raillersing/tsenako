import 'package:drift/drift.dart' hide isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/onboarding/data/settings_repository.dart';
import 'package:tsenako/features/onboarding/domain/onboarding_model.dart';

void main() {
  group('SettingsRepository PIN verification', () {
    late AppDatabase db;
    late SettingsRepository repository;

    setUp(() {
      db = AppDatabase.inMemory();
      repository = SettingsRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    Future<void> completeOnboarding({String? pin}) async {
      final result = await repository.completeOnboarding(
        OnboardingInput(
          storeName: 'Magasin PIN',
          ownerPin: pin,
          loadDemo: false,
        ),
      );
      expect(result.isSuccess, isTrue);
    }

    test('hasPin returns false when no PIN was set', () async {
      await completeOnboarding();

      expect(await repository.hasPin(), isFalse);
    });

    test('hasPin returns true when a PIN was set', () async {
      await completeOnboarding(pin: '1234');

      expect(await repository.hasPin(), isTrue);
    });

    test('verifyPin returns true for the correct PIN', () async {
      await completeOnboarding(pin: '5678');

      expect(await repository.verifyPin('5678'), isTrue);
    });

    test('verifyPin returns false for an incorrect PIN', () async {
      await completeOnboarding(pin: '5678');

      expect(await repository.verifyPin('0000'), isFalse);
    });

    test('verifyPin returns false when no PIN was set', () async {
      await completeOnboarding();

      expect(await repository.verifyPin('1234'), isFalse);
    });

    test('verifyPin returns false for a malformed hash', () async {
      await completeOnboarding(pin: '1234');
      final owner = await repository.getOwner();
      expect(owner, isNotNull);

      await db
          .update(db.localUsers)
          .write(LocalUsersCompanion(pinHash: const Value('invalid-hash')));

      expect(await repository.verifyPin('1234'), isFalse);
    });
  });
}
