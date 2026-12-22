import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../database/app_database.dart';
import '../data/product_repository.dart';

/// État de la liste des produits.
class ProductsListState {
  const ProductsListState({
    this.products = const [],
    this.loading = false,
    this.error,
    this.query = '',
    this.selectedCategoryId,
  });

  final List<Product> products;
  final bool loading;
  final String? error;
  final String query;
  final String? selectedCategoryId;

  static const _unset = Object();

  ProductsListState copyWith({
    List<Product>? products,
    bool? loading,
    String? error,
    String? query,
    Object? selectedCategoryId = _unset,
  }) => ProductsListState(
    products: products ?? this.products,
    loading: loading ?? this.loading,
    error: error,
    query: query ?? this.query,
    selectedCategoryId: identical(selectedCategoryId, _unset)
        ? this.selectedCategoryId
        : selectedCategoryId as String?,
  );
}

/// Controller de la liste des produits.
class ProductsListController extends StateNotifier<ProductsListState> {
  ProductsListController(this._repository, this._storeId)
    : super(const ProductsListState(loading: true)) {
    if (_storeId.isNotEmpty) {
      load();
    } else {
      state = state.copyWith(loading: false);
    }
  }

  final ProductRepository _repository;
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
      List<Product> products;
      if (state.query.trim().isNotEmpty) {
        products = await _repository.searchByName(_storeId, state.query);
      } else {
        products = await _repository.listActive(
          storeId: _storeId,
          categoryId: state.selectedCategoryId,
        );
      }
      if (_disposed) return;
      state = state.copyWith(products: products, loading: false);
    } on Exception catch (_) {
      if (_disposed) return;
      state = state.copyWith(
        loading: false,
        error: 'Impossible de charger les produits.',
      );
    }
  }

  Future<void> setQuery(String query) async {
    state = state.copyWith(query: query.trim());
    await load();
  }

  Future<void> setCategory(String? categoryId) async {
    state = state.copyWith(selectedCategoryId: categoryId);
    await load();
  }

  Future<void> archive(String id) async {
    final result = await _repository.archive(id);
    result.when(success: (_) => load(), failure: (_) {});
  }
}
