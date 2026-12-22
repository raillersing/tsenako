import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_strings.dart';
import '../../onboarding/data/settings_repository.dart';

/// État du pavé numérique de connexion.
class PinLoginState {
  const PinLoginState({
    this.enteredPin = '',
    this.verifying = false,
    this.error,
    this.success = false,
  });

  final String enteredPin;
  final bool verifying;
  final String? error;
  final bool success;

  PinLoginState copyWith({
    String? enteredPin,
    bool? verifying,
    String? error,
    bool? success,
  }) => PinLoginState(
    enteredPin: enteredPin ?? this.enteredPin,
    verifying: verifying ?? this.verifying,
    error: error,
    success: success ?? this.success,
  );

  bool get canSubmit => enteredPin.length >= 4;
}

/// Controller de l'écran de connexion par PIN.
class PinLoginController extends StateNotifier<PinLoginState> {
  PinLoginController(this._repository) : super(const PinLoginState());

  final SettingsRepository _repository;

  static const int _maxLength = 12;
  static const int _maxAttempts = 5;
  static const Duration _lockDuration = Duration(seconds: 30);

  int _failedAttempts = 0;
  DateTime? _lockedUntil;

  void appendDigit(String digit) {
    assert(digit.length == 1 && '0123456789'.contains(digit));
    if (state.verifying || state.success) return;
    if (state.enteredPin.length >= _maxLength) return;

    state = state.copyWith(
      enteredPin: '${state.enteredPin}$digit',
      error: null,
    );
  }

  void deleteLast() {
    if (state.verifying || state.success || state.enteredPin.isEmpty) return;
    state = state.copyWith(
      enteredPin: state.enteredPin.substring(0, state.enteredPin.length - 1),
      error: null,
    );
  }

  void clear() {
    if (state.verifying || state.success) return;
    state = state.copyWith(enteredPin: '', error: null);
  }

  Future<void> submit() async {
    if (state.verifying || state.success || !state.canSubmit) return;

    final now = DateTime.now();
    if (_lockedUntil != null && now.isBefore(_lockedUntil!)) {
      final remaining = _lockedUntil!.difference(now).inSeconds + 1;
      state = PinLoginState(
        verifying: false,
        error: 'Trop de tentatives. Réessaie dans ${remaining}s.',
        enteredPin: '',
      );
      return;
    }

    state = state.copyWith(verifying: true, error: null);

    final valid = await _repository.verifyPin(state.enteredPin);

    if (valid) {
      _failedAttempts = 0;
      _lockedUntil = null;
      state = const PinLoginState(success: true, enteredPin: '');
    } else {
      _failedAttempts++;
      if (_failedAttempts >= _maxAttempts) {
        _lockedUntil = DateTime.now().add(_lockDuration);
        _failedAttempts = 0;
        state = const PinLoginState(
          verifying: false,
          error: 'Trop de tentatives. Verrouillé 30s.',
          enteredPin: '',
        );
      } else {
        state = const PinLoginState(
          verifying: false,
          error: AppStrings.pinIncorrect,
          enteredPin: '',
        );
      }
    }
  }
}
