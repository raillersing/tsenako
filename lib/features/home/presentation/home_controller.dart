import 'package:flutter_riverpod/flutter_riverpod.dart';

export '../data/home_repository.dart';
import '../data/home_repository.dart';

/// État du tableau de bord d'accueil.
class HomeState {
  HomeState({this.summary, this.isLoading = true, this.error});

  final HomeSummary? summary;
  final bool isLoading;
  final String? error;

  HomeState copyWith({HomeSummary? summary, bool? isLoading, String? error}) {
    return HomeState(
      summary: summary ?? this.summary,
      isLoading: isLoading ?? this.isLoading,
      error: error ?? this.error,
    );
  }
}

/// Controller du tableau de bord d'accueil.
class HomeController extends StateNotifier<HomeState> {
  HomeController(this._repository, this._storeId) : super(HomeState());

  final HomeRepository _repository;
  final String _storeId;

  /// Charge le résumé de la journée.
  Future<void> load() async {
    state = state.copyWith(isLoading: true, error: null);
    final result = await _repository.getSummary(_storeId);
    result.when(
      success: (summary) {
        state = state.copyWith(summary: summary, isLoading: false);
      },
      failure: (_) {
        state = state.copyWith(
          isLoading: false,
          error: 'Erreur lors du chargement du tableau de bord.',
        );
      },
    );
  }
}
