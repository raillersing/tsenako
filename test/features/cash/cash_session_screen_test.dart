import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/app/providers.dart';
import 'package:tsenako/core/app_strings.dart';
import 'package:tsenako/core/id_utils.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/cash/data/cash_session_repository.dart';
import 'package:tsenako/features/cash/presentation/cash_session_screen.dart';
import 'package:tsenako/features/onboarding/data/settings_repository.dart';

void main() {
  group('CashSessionScreen', () {
    late AppDatabase db;
    late SettingsRepository settingsRepo;
    late CashSessionRepository sessionRepo;
    late CashAccount account;

    setUp(() async {
      db = AppDatabase.inMemory();
      settingsRepo = SettingsRepository(db);
      sessionRepo = CashSessionRepository(db);

      final storeId = IdUtils.newId();
      final accountId = IdUtils.newId();
      final now = TimeUtils.nowUtc();
      await db
          .into(db.stores)
          .insert(
            StoresCompanion.insert(
              id: storeId,
              name: 'Magasin test',
              createdAtUtc: now,
              updatedAtUtc: now,
            ),
          );
      await db
          .into(db.cashAccounts)
          .insert(
            CashAccountsCompanion.insert(
              id: accountId,
              storeId: storeId,
              name: 'Caisse',
              accountType: 'cash',
              createdAtUtc: now,
            ),
          );
      account = (await db.select(db.cashAccounts).get()).first;
    });

    tearDown(() async {
      await db.close();
    });

    Future<void> pumpScreen(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsRepositoryProvider.overrideWithValue(settingsRepo),
            cashSessionRepositoryProvider.overrideWithValue(sessionRepo),
          ],
          child: const MaterialApp(home: CashSessionScreen()),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('affiche le compte et permet d\'ouvrir une session', (
      tester,
    ) async {
      await pumpScreen(tester);

      expect(find.text('Caisse'), findsOneWidget);
      expect(find.text(AppStrings.cashSessionOpen), findsOneWidget);

      await tester.tap(find.text(AppStrings.cashSessionOpen));
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.cashSessionOpened), findsOneWidget);
      expect(find.text(AppStrings.cashSessionOpen), findsNothing);
    });

    testWidgets('affiche une session déjà ouverte', (tester) async {
      await sessionRepo.openSession(cashAccountId: account.id);
      await pumpScreen(tester);

      expect(find.text(AppStrings.cashSessionOpened), findsOneWidget);
      expect(find.text(AppStrings.cashSessionOpen), findsNothing);
    });

    testWidgets('permet de clôturer une session ouverte', (tester) async {
      await sessionRepo.openSession(cashAccountId: account.id);
      await pumpScreen(tester);

      await tester.tap(find.text(AppStrings.cashSessionClose));
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.cashSessionCloseTitle), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, '0');
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(
            FilledButton,
            AppStrings.cashSessionClose,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.cashSessionOpen), findsOneWidget);
      expect(find.text(AppStrings.cashSessionOpened), findsNothing);
    });
  });
}
