import 'package:flutter_riverpod/flutter_riverpod.dart';

export '../data/home_repository.dart';
import '../data/home_repository.dart';

/// État du tableau de bord d'accueil.
class HomeState {
  HomeState({this.summary, this.isLoading = true, this.error, this.isRefreshing = false});

  final HomeSummary? summary;
  final bool isLoading;
  final String? error;

  /// Un rechargement est en cours alors que des données sont déjà affichées.
  final bool isRefreshing;

  HomeState copyWith({
    HomeSummary? summary,
    bool? isLoading,
    String? error,
    bool? isRefreshing,
  }) {
    final hasSummary = summary != null || this.summary != null;
    return HomeState(
      summary: summary ?? this.summary,
      // Un résumé affiché reste affiché : on ne repasse jamais en écran
      // plein de chargement, même pendant un rechargement.
      isLoading: (isLoading ?? this.isLoading) && !hasSummary,
      error: error ?? this.error,
      isRefreshing: isRefreshing ?? this.isRefreshing,
    );
  }
}

/// Controller du tableau de bord d'accueil.
class HomeController extends StateNotifier<HomeState> {
  HomeController(this._repository, this._storeId) : super(HomeState());

  final HomeRepository _repository;
  final String _storeId;

  /// Charge le résumé de la journée. Si un résumé est déjà affiché, le
  /// rechargement est silencieux : l'écran garde ses données (stale-while-
  /// revalidate) au lieu de repasser par l'écran de chargement.
  Future<void> load() async {
    if (state.summary != null) {
      state = state.copyWith(isLoading: false, error: null, isRefreshing: true);
      final result = await _repository.getSummary(_storeId);
      result.when(
        success: (summary) {
          if (!mounted) return;
          state = HomeState(summary: summary, isLoading: false);
        },
        // En cas d'échec on garde l'ancien résumé affiché.
        failure: (_) {},
      );
      return;
    }

    state = state.copyWith(isLoading: true, error: null);
    final result = await _repository.getSummary(_storeId);
    result.when(
      success: (summary) {
        if (!mounted) return;
        state = HomeState(summary: summary, isLoading: false);
      },
      failure: (_) {
        if (!mounted) return;
        state = state.copyWith(
          isLoading: false,
          error: 'Erreur lors du chargement du tableau de bord.',
        );
      },
    );
  }
}
