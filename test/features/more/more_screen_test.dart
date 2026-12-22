import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/app/providers.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/more/presentation/more_screen.dart';

void main() {
  group('MoreScreen', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase.inMemory();
    });

    tearDown(() async {
      await db.close();
    });

    Future<String> createStore() async {
      final id = 'store-more';
      final now = TimeUtils.nowUtc();
      await db
          .into(db.stores)
          .insert(
            StoresCompanion.insert(
              id: id,
              name: 'Magasin More',
              createdAtUtc: now,
              updatedAtUtc: now,
            ),
          );
      return id;
    }

    Widget wrap(Widget child) {
      return ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(home: child),
      );
    }

    testWidgets('affiche les options de thème', (tester) async {
      await createStore();
      await tester.pumpWidget(wrap(const MoreScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Plus'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Thème'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Thème'), findsOneWidget);
      expect(find.text('Système'), findsOneWidget);
    });

    testWidgets('change le thème en sombre', (tester) async {
      await createStore();
      await tester.pumpWidget(wrap(const MoreScreen()));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Système'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Système'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Sombre').last);
      await tester.pumpAndSettle();

      expect(find.text('Sombre'), findsOneWidget);
    });
  });
}
