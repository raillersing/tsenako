import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/app/theme_controller.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/onboarding/data/settings_repository.dart';

void main() {
  group('ThemePreferenceController', () {
    late AppDatabase db;
    late SettingsRepository repository;

    setUp(() {
      db = AppDatabase.inMemory();
      repository = SettingsRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('charge le mode système par défaut', () async {
      final controller = ThemePreferenceController(repository);
      await Future.delayed(Duration.zero);
      expect(controller.state.mode, AppThemeMode.system);
      expect(controller.state.mode.flutterMode, ThemeMode.system);
    });

    test('persiste et lit le mode sombre', () async {
      final controller = ThemePreferenceController(repository);
      await Future.delayed(Duration.zero);

      await controller.setMode(AppThemeMode.dark);
      expect(controller.state.mode, AppThemeMode.dark);

      final reloaded = ThemePreferenceController(repository);
      await Future.delayed(Duration.zero);
      expect(reloaded.state.mode, AppThemeMode.dark);
      expect(reloaded.state.mode.flutterMode, ThemeMode.dark);
    });

    test('persiste et lit le mode clair', () async {
      final controller = ThemePreferenceController(repository);
      await Future.delayed(Duration.zero);

      await controller.setMode(AppThemeMode.light);

      final reloaded = ThemePreferenceController(repository);
      await Future.delayed(Duration.zero);
      expect(reloaded.state.mode, AppThemeMode.light);
    });
  });
}
