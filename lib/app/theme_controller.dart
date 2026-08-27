import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/onboarding/data/settings_repository.dart';

/// Préférence de thème persistante.
enum AppThemeMode {
  system,
  light,
  dark;

  ThemeMode get flutterMode {
    return switch (this) {
      AppThemeMode.system => ThemeMode.system,
      AppThemeMode.light => ThemeMode.light,
      AppThemeMode.dark => ThemeMode.dark,
    };
  }
}

/// État de la préférence de thème.
class ThemePreferenceState {
  const ThemePreferenceState({
    this.mode = AppThemeMode.system,
    this.loading = false,
  });

  final AppThemeMode mode;
  final bool loading;

  ThemePreferenceState copyWith({AppThemeMode? mode, bool? loading}) {
    return ThemePreferenceState(
      mode: mode ?? this.mode,
      loading: loading ?? this.loading,
    );
  }
}

/// Controller de la préférence de thème.
/// La valeur est persistée dans `AppSettings` sous la clé `theme_mode`.
class ThemePreferenceController extends StateNotifier<ThemePreferenceState> {
  ThemePreferenceController(this._repository)
    : super(const ThemePreferenceState(loading: true)) {
    load();
  }

  final SettingsRepository _repository;
  static const _key = 'theme_mode';

  Future<void> load() async {
    state = state.copyWith(loading: true);
    final raw = await _repository.getValue(_key);
    final mode = _parse(raw);
    state = ThemePreferenceState(mode: mode, loading: false);
  }

  Future<void> setMode(AppThemeMode mode) async {
    await _repository.setValue(_key, mode.name);
    state = state.copyWith(mode: mode);
  }

  AppThemeMode _parse(String? value) {
    return AppThemeMode.values.firstWhere(
      (m) => m.name == value,
      orElse: () => AppThemeMode.system,
    );
  }
}
