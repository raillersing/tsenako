import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/onboarding/data/settings_repository.dart';
import 'package:tsenako/features/onboarding/domain/onboarding_model.dart';
import 'package:tsenako/features/pin_login/presentation/pin_login_controller.dart';

void main() {
  group('PinLoginController', () {
    late AppDatabase db;
    late SettingsRepository repository;
    late PinLoginController controller;

    setUp(() async {
      db = AppDatabase.inMemory();
      repository = SettingsRepository(db);
      await repository.completeOnboarding(
        OnboardingInput(
          storeName: 'Magasin',
          ownerPin: '1234',
          loadDemo: false,
        ),
      );
      controller = PinLoginController(repository);
    });

    tearDown(() async {
      controller.dispose();
      await db.close();
    });

    test('appends digits up to max length', () {
      controller.appendDigit('1');
      controller.appendDigit('2');
      expect(controller.state.enteredPin, '12');
    });

    test('deleteLast removes last digit', () {
      controller
        ..appendDigit('1')
        ..appendDigit('2')
        ..deleteLast();
      expect(controller.state.enteredPin, '1');
    });

    test('clear resets entered pin', () {
      controller
        ..appendDigit('1')
        ..appendDigit('2')
        ..clear();
      expect(controller.state.enteredPin, isEmpty);
    });

    test('canSubmit is false with short PIN', () {
      controller.appendDigit('1');
      expect(controller.state.canSubmit, isFalse);
    });

    test('canSubmit is true with four digits', () {
      for (var i = 0; i < 4; i++) {
        controller.appendDigit('1');
      }
      expect(controller.state.canSubmit, isTrue);
    });

    test('submit with correct PIN sets success', () async {
      controller
        ..appendDigit('1')
        ..appendDigit('2')
        ..appendDigit('3')
        ..appendDigit('4');

      await controller.submit();

      expect(controller.state.success, isTrue);
      expect(controller.state.error, isNull);
    });

    test('submit with incorrect PIN shows error and clears input', () async {
      controller
        ..appendDigit('9')
        ..appendDigit('9')
        ..appendDigit('9')
        ..appendDigit('9');

      await controller.submit();

      expect(controller.state.success, isFalse);
      expect(controller.state.error, isNotNull);
      expect(controller.state.enteredPin, isEmpty);
    });
  });
}
