import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/app/providers.dart';
import 'package:tsenako/core/app_strings.dart';
import 'package:tsenako/core/id_utils.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/reports/presentation/profit_report_screen.dart';

void main() {
  group('ProfitReportScreen', () {
    late AppDatabase db;
    late String storeId;

    setUp(() async {
      db = AppDatabase.inMemory();
      storeId = IdUtils.newId();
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
    });

    tearDown(() async {
      await db.close();
    });

    Future<void> pumpScreen(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: const MaterialApp(home: ProfitReportScreen()),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('affiche le titre et l\'état vide', (tester) async {
      await pumpScreen(tester);

      expect(
        find.widgetWithText(AppBar, AppStrings.profitReportTitle),
        findsOneWidget,
      );
      // Tabs 4 onglets bento
      expect(find.text('Journalier'), findsOneWidget);
      expect(find.text('Hebdo'), findsOneWidget);
      expect(find.text('Mensuel'), findsOneWidget);
      expect(find.text('Annuel'), findsOneWidget);
    });

    testWidgets('affiche le bouton d\'export PDF', (tester) async {
      await pumpScreen(tester);

      expect(find.byIcon(Icons.picture_as_pdf), findsOneWidget);
    });
  });
}
