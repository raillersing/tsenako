import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/app/providers.dart';
import 'package:tsenako/core/app_strings.dart';
import 'package:tsenako/core/id_utils.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/backup/presentation/backup_screen.dart';

void main() {
  group('BackupScreen', () {
    late AppDatabase db;

    setUp(() async {
      db = AppDatabase.inMemory();
      final now = TimeUtils.nowUtc();
      await db
          .into(db.stores)
          .insert(
            StoresCompanion.insert(
              id: IdUtils.newId(),
              name: 'Magasin test',
              createdAtUtc: now,
              updatedAtUtc: now,
            ),
          );
    });

    tearDown(() async {
      await db.close();
    });

    Future<void> pumpScreen(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: const MaterialApp(home: BackupScreen()),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('affiche le titre et les actions', (tester) async {
      await pumpScreen(tester);

      expect(
        find.widgetWithText(AppBar, AppStrings.backupTitle),
        findsOneWidget,
      );
      expect(find.text(AppStrings.backupDatabaseButton), findsOneWidget);
      expect(find.text(AppStrings.backupExportCsvButton), findsOneWidget);
    });
  });
}
