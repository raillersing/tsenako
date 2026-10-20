import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/onboarding/data/settings_repository.dart';

/// Cible de marge du magasin, en pourcentage du prix de vente.
/// Utilisée par la carte « Marge » de la fiche produit : la marge est
/// colorée selon la position par rapport à cette cible.
class MarginTargetController extends StateNotifier<int> {
  MarginTargetController(this._repository) : super(_defaultTarget) {
    load();
  }

  final SettingsRepository _repository;
  static const _key = 'margin_target_percent';
  static const _defaultTarget = 20;

  Future<void> load() async {
    final raw = await _repository.getValue(_key);
    final parsed = int.tryParse(raw ?? '');
    if (parsed != null) {
      state = parsed.clamp(0, 100);
    }
  }

  Future<void> setTarget(int percent) async {
    final value = percent.clamp(0, 100);
    await _repository.setValue(_key, value.toString());
    state = value;
  }
}