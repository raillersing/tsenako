import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tsenako/app/app.dart';
import 'package:tsenako/app/providers.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/onboarding/presentation/onboarding_screen.dart';

void main() {
  late AppDatabase db;

  Widget wrapWithInMemoryDb(Widget child) {
    return ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: child,
    );
  }

  setUp(() {
    db = AppDatabase.inMemory();
  });

  tearDown(() async {
    await db.close();
  });

  testWidgets('Tsenako affiche le parcours de bienvenue', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: wrapWithInMemoryDb(const OnboardingScreen())),
    );
    await tester.pumpAndSettle();
    expect(find.text('Bienvenue dans Tsenako'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Nom du magasin'), findsWidgets);
  });

  testWidgets('L\'application affiche l\'écran onboarding initial', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: wrapWithInMemoryDb(const TsenakoApp())),
    );
    await tester.pumpAndSettle();
    expect(find.text('Bienvenue dans Tsenako'), findsOneWidget);
  });
}
