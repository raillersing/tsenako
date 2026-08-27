import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/app/providers.dart';
import 'package:tsenako/core/app_strings.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/onboarding/data/settings_repository.dart';
import 'package:tsenako/features/onboarding/domain/onboarding_model.dart';
import 'package:tsenako/features/pin_login/presentation/pin_login_screen.dart';

void main() {
  group('PinLoginScreen', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase.inMemory();
    });

    tearDown(() async {
      await db.close();
    });

    Future<void> completeOnboarding({String? pin}) async {
      final repository = SettingsRepository(db);
      final result = await repository.completeOnboarding(
        OnboardingInput(storeName: 'Magasin', ownerPin: pin, loadDemo: false),
      );
      expect(result.isSuccess, isTrue);
    }

    Widget wrap(Widget child) => ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: child,
    );

    testWidgets('affiche le titre et le pavé numérique', (tester) async {
      await completeOnboarding(pin: '1234');
      await tester.pumpWidget(wrap(const MaterialApp(home: PinLoginScreen())));
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.pinLoginTitle), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      expect(find.text('9'), findsOneWidget);
      expect(find.text(AppStrings.pinValidate), findsOneWidget);
    });

    testWidgets('valide un PIN correct et navigue vers AppShell', (
      tester,
    ) async {
      await completeOnboarding(pin: '1234');
      await tester.pumpWidget(wrap(const MaterialApp(home: PinLoginScreen())));
      await tester.pumpAndSettle();

      for (final digit in ['1', '2', '3', '4']) {
        await tester.tap(find.text(digit));
        await tester.pump();
      }
      await tester.tap(find.text(AppStrings.pinValidate));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text(AppStrings.homeLabel).first, findsOneWidget);
    });

    testWidgets('affiche une erreur pour un PIN incorrect', (tester) async {
      await completeOnboarding(pin: '1234');
      await tester.pumpWidget(wrap(const MaterialApp(home: PinLoginScreen())));
      await tester.pumpAndSettle();

      for (final digit in ['9', '9', '9', '9']) {
        await tester.tap(find.text(digit));
        await tester.pump();
      }
      await tester.tap(find.text(AppStrings.pinValidate));
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.pinIncorrect), findsOneWidget);
    });

    testWidgets('le bouton valider est désactivé avec moins de 4 chiffres', (
      tester,
    ) async {
      await completeOnboarding(pin: '1234');
      await tester.pumpWidget(wrap(const MaterialApp(home: PinLoginScreen())));
      await tester.pumpAndSettle();

      await tester.tap(find.text('1'));
      await tester.pump();

      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, AppStrings.pinValidate).first,
      );
      expect(button.onPressed, isNull);
    });

    testWidgets('le bouton retour efface le dernier chiffre', (tester) async {
      await completeOnboarding(pin: '1234');
      await tester.pumpWidget(wrap(const MaterialApp(home: PinLoginScreen())));
      await tester.pumpAndSettle();

      await tester.tap(find.text('1'));
      await tester.tap(find.text('2'));
      await tester.pump();

      await tester.tap(find.byIcon(Icons.backspace_outlined));
      await tester.pump();

      // Avec un seul chiffre restant, le bouton valider reste désactivé.
      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, AppStrings.pinValidate).first,
      );
      expect(button.onPressed, isNull);
    });
  });
}
