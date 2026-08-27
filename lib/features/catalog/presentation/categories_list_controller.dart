import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../database/app_database.dart';
import '../data/category_repository.dart';

/// État de la liste des catégories.
class CategoriesListState {
  const CategoriesListState({
    this.categories = const [],
    this.loading = false,
    this.error,
  });

  final List<Category> categories;
  final bool loading;
  final String? error;

  CategoriesListState copyWith({
    List<Category>? categories,
    bool? loading,
    String? error,
  }) => CategoriesListState(
    categories: categories ?? this.categories,
    loading: loading ?? this.loading,
    error: error,
  );
}

/// Controller de la liste des catégories.
class CategoriesListController extends StateNotifier<CategoriesListState> {
  CategoriesListController(this._repository, this._storeId)
    : super(const CategoriesListState(loading: true)) {
    if (_storeId.isNotEmpty) {
      load();
    } else {
      state = state.copyWith(loading: false);
    }
  }

  final CategoryRepository _repository;
  final String _storeId;
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> load() async {
    if (_disposed) return;
    state = state.copyWith(loading: true, error: null);
    try {
      final categories = await _repository.listActive(_storeId);
      if (_disposed) return;
      state = state.copyWith(categories: categories, loading: false);
    } on Exception catch (_) {
      if (_disposed) return;
      state = state.copyWith(
        loading: false,
        error: 'Impossible de charger les catégories.',
      );
    }
  }

  Future<void> deactivate(String id) async {
    final result = await _repository.deactivate(id);
    result.when(success: (_) => load(), failure: (_) {});
  }
}
