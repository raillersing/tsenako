import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_strings.dart';
import '../data/settings_repository.dart';
import '../domain/onboarding_model.dart';

/// État du formulaire d'onboarding.
class OnboardingState {
  const OnboardingState({
    this.step = 0,
    this.storeName = '',
    this.currencyCode = 'MGA',
    this.locale = 'fr',
    this.timezone,
    this.firstDayOfWeek = 'monday',
    this.fiscalYearStart,
    this.expiryThresholds = const [3, 7, 14, 30],
    this.ownerPin,
    this.loadDemo = false,
    this.saving = false,
    this.error,
    this.completed = false,
  });

  final int step;
  final String storeName;
  final String currencyCode;
  final String locale;
  final String? timezone;
  final String firstDayOfWeek;
  final DateTime? fiscalYearStart;
  final List<int> expiryThresholds;
  final String? ownerPin;
  final bool loadDemo;
  final bool saving;
  final String? error;
  final bool completed;

  OnboardingState copyWith({
    int? step,
    String? storeName,
    String? currencyCode,
    String? locale,
    String? timezone,
    String? firstDayOfWeek,
    DateTime? fiscalYearStart,
    List<int>? expiryThresholds,
    String? ownerPin,
    bool? loadDemo,
    bool? saving,
    String? error,
    bool? completed,
  }) => OnboardingState(
    step: step ?? this.step,
    storeName: storeName ?? this.storeName,
    currencyCode: currencyCode ?? this.currencyCode,
    locale: locale ?? this.locale,
    timezone: timezone ?? this.timezone,
    firstDayOfWeek: firstDayOfWeek ?? this.firstDayOfWeek,
    fiscalYearStart: fiscalYearStart ?? this.fiscalYearStart,
    expiryThresholds: expiryThresholds ?? this.expiryThresholds,
    ownerPin: ownerPin ?? this.ownerPin,
    loadDemo: loadDemo ?? this.loadDemo,
    saving: saving ?? this.saving,
    error: error ?? this.error,
    completed: completed ?? this.completed,
  );

  List<(String, String)> get cashAccounts => const [
    ('Caisse', 'cash'),
    ('Mobile Money', 'mobile_money'),
    ('Banque', 'bank'),
    ('Autre', 'other'),
  ];
}

/// Controller de l'onboarding gérant les étapes et la persistance.
class OnboardingController extends StateNotifier<OnboardingState> {
  OnboardingController(this._repository) : super(const OnboardingState());

  final SettingsRepository _repository;

  final storeNameController = TextEditingController();
  final pinController = TextEditingController();

  void setStoreName(String value) {
    state = state.copyWith(storeName: value, error: null);
  }

  void setTimezone(String? value) {
    state = state.copyWith(timezone: value, error: null);
  }

  void setFirstDayOfWeek(String value) {
    state = state.copyWith(firstDayOfWeek: value, error: null);
  }

  void setFiscalYearStart(DateTime value) {
    state = state.copyWith(fiscalYearStart: value, error: null);
  }

  void setExpiryThresholds(List<int> value) {
    state = state.copyWith(expiryThresholds: value, error: null);
  }

  void setOwnerPin(String value) {
    state = state.copyWith(ownerPin: value.isEmpty ? null : value, error: null);
  }

  void setLoadDemo(bool value) {
    state = state.copyWith(loadDemo: value, error: null);
  }

  void nextStep() {
    if (!_canAdvance()) return;
    state = state.copyWith(step: state.step + 1, error: null);
  }

  void previousStep() {
    if (state.step > 0) {
      state = state.copyWith(step: state.step - 1, error: null);
    }
  }

  bool _canAdvance() {
    switch (state.step) {
      case 0:
        if (state.storeName.trim().isEmpty) {
          state = state.copyWith(error: AppStrings.storeNameRequired);
          return false;
        }
      case 5:
        if (state.ownerPin != null &&
            state.ownerPin!.isNotEmpty &&
            state.ownerPin!.length < 4) {
          state = state.copyWith(error: AppStrings.pinTooShort);
          return false;
        }
    }
    return true;
  }

  Future<void> finish() async {
    if (state.saving) return;
    if (!_canAdvance()) return;

    state = state.copyWith(saving: true, error: null);

    final input = OnboardingInput(
      storeName: state.storeName.trim(),
      currencyCode: state.currencyCode,
      locale: state.locale,
      timezone: state.timezone,
      firstDayOfWeek: state.firstDayOfWeek,
      fiscalYearStart: state.fiscalYearStart,
      expiryThresholds: state.expiryThresholds,
      cashAccounts: state.cashAccounts,
      ownerPin: state.ownerPin,
      loadDemo: state.loadDemo,
    );

    final result = await _repository.completeOnboarding(input);

    result.when(
      success: (_) => state = state.copyWith(saving: false, completed: true),
      failure: (error) =>
          state = state.copyWith(saving: false, error: _errorMessage(error)),
    );
  }

  String _errorMessage(SettingsError error) {
    switch (error) {
      case SettingsError.storeNameTooShort:
        return AppStrings.storeNameRequired;
      case SettingsError.pinTooShort:
        return AppStrings.pinTooShort;
      case SettingsError.invalidExpiryThresholds:
        return 'Les seuils de péremption sont invalides.';
      case SettingsError.databaseError:
        return 'Erreur de base de données. Réessayez.';
    }
  }

  @override
  void dispose() {
    storeNameController.dispose();
    pinController.dispose();
    super.dispose();
  }
}
