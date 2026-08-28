import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/money.dart';
import '../../../core/result.dart';
import '../../../database/app_database.dart';
import '../data/product_repository.dart';

/// État du formulaire produit.
class ProductFormState {
  const ProductFormState({
    this.name = '',
    this.internalCode = '',
    this.unit = '',
    this.salePrice = '',
    this.costPrice = '',
    this.imageUrl,
    this.categoryId,
    this.quantityScale = 1000,
    this.trackExpiry = false,
    this.categories = const [],
    this.saving = false,
    this.error,
    this.savedProduct,
  });

  final String name;
  final String internalCode;
  final String unit;
  final String salePrice;
  final String costPrice;
  final String? imageUrl;
  final String? categoryId;
  final int quantityScale;
  final bool trackExpiry;
  final List<Category> categories;
  final bool saving;
  final String? error;
  final Product? savedProduct;

  ProductFormState copyWith({
    String? name,
    String? internalCode,
    String? unit,
    String? salePrice,
    String? costPrice,
    String? imageUrl,
    String? categoryId,
    int? quantityScale,
    bool? trackExpiry,
    List<Category>? categories,
    bool? saving,
    String? error,
    Product? savedProduct,
  }) {
    return ProductFormState(
      name: name ?? this.name,
      internalCode: internalCode ?? this.internalCode,
      unit: unit ?? this.unit,
      salePrice: salePrice ?? this.salePrice,
      costPrice: costPrice ?? this.costPrice,
      imageUrl: imageUrl ?? this.imageUrl,
      categoryId: categoryId ?? this.categoryId,
      quantityScale: quantityScale ?? this.quantityScale,
      trackExpiry: trackExpiry ?? this.trackExpiry,
      categories: categories ?? this.categories,
      saving: saving ?? this.saving,
      error: error,
      savedProduct: savedProduct ?? this.savedProduct,
    );
  }

  bool get isValid {
    return name.trim().isNotEmpty &&
        internalCode.trim().isNotEmpty &&
        unit.trim().isNotEmpty &&
        _priceMinor != null;
  }

  int? get _priceMinor {
    final cleaned = salePrice.replaceAll(' ', '').replaceAll(',', '.');
    if (cleaned.isEmpty) return null;
    final value = double.tryParse(cleaned);
    if (value == null || value < 0) return null;
    return value.round();
  }

  int? get _costMinor {
    final cleaned = costPrice.replaceAll(' ', '').replaceAll(',', '.');
    if (cleaned.isEmpty) return null;
    final value = double.tryParse(cleaned);
    if (value == null || value < 0) return null;
    return value.round();
  }

  int? get marginMinor {
    final sale = _priceMinor;
    final cost = _costMinor;
    if (sale == null || cost == null) return null;
    return sale - cost;
  }

  double? get marginPercent {
    final sale = _priceMinor;
    final m = marginMinor;
    if (sale == null || m == null || sale == 0) return null;
    return (m / sale) * 100;
  }
}

/// Controller du formulaire produit.
class ProductFormController extends StateNotifier<ProductFormState> {
  ProductFormController(this._repository, this._storeId, {this.product})
    : super(const ProductFormState()) {
    _initialize();
  }

  final ProductRepository _repository;
  final String _storeId;
  final Product? product;

  Future<void> _initialize() async {
    final categories = await _repository.listCategories(_storeId);
    if (!mounted) return;
    if (product != null) {
      final p = product!;
      state = state.copyWith(
        name: p.name,
        internalCode: p.internalCode,
        unit: p.unit,
        salePrice: p.salePriceMinor.toString(),
        costPrice: '',
        imageUrl: p.imageUrl,
        categoryId: p.categoryId,
        quantityScale: p.quantityScale,
        trackExpiry: p.trackExpiry,
        categories: categories,
      );
    } else {
      state = state.copyWith(categories: categories);
    }
  }

  void setName(String value) {
    state = state.copyWith(name: value, error: null);
  }

  void setInternalCode(String value) {
    state = state.copyWith(internalCode: value, error: null);
  }

  void setUnit(String value) {
    state = state.copyWith(unit: value, error: null);
  }

  void setSalePrice(String value) {
    state = state.copyWith(salePrice: value, error: null);
  }

  void setCostPrice(String value) {
    state = state.copyWith(costPrice: value, error: null);
  }

  void setImageUrl(String? value) {
    state = state.copyWith(imageUrl: value, error: null);
  }

  void setCategory(String? value) {
    state = state.copyWith(categoryId: value, error: null);
  }

  void setQuantityScale(int value) {
    state = state.copyWith(quantityScale: value, error: null);
  }

  void setTrackExpiry(bool value) {
    state = state.copyWith(trackExpiry: value, error: null);
  }

  Future<void> save() async {
    if (state.saving || !state.isValid) return;

    state = state.copyWith(saving: true, error: null);

    final priceMinor = state._priceMinor;
    if (priceMinor == null) {
      state = state.copyWith(saving: false, error: 'Prix invalide.');
      return;
    }

    final input = ProductInput(
      name: state.name.trim(),
      internalCode: state.internalCode.trim(),
      unit: state.unit.trim(),
      salePrice: Money.fromMinor(priceMinor)!,
      categoryId: state.categoryId,
      quantityScale: state.quantityScale,
      minStockScaled: 0,
      trackExpiry: state.trackExpiry,
      imageUrl: state.imageUrl,
    );

    final AppResult<Product, ProductError> result;
    if (product == null) {
      result = await _repository.create(storeId: _storeId, input: input);
    } else {
      result = await _repository.update(
        id: product!.id,
        storeId: _storeId,
        input: input,
      );
    }

    result.when(
      success: (p) {
        if (!mounted) return;
        state = state.copyWith(saving: false, savedProduct: p);
      },
      failure: (error) {
        if (!mounted) return;
        state = state.copyWith(saving: false, error: _errorMessage(error));
      },
    );
  }

  String _errorMessage(ProductError error) {
    switch (error) {
      case ProductError.nameTooShort:
        return 'Le nom du produit est obligatoire.';
      case ProductError.internalCodeTooShort:
        return 'Le code interne est obligatoire.';
      case ProductError.internalCodeDuplicate:
        return 'Ce code interne est déjà utilisé.';
      case ProductError.unitTooShort:
        return 'L\'unité est obligatoire.';
      case ProductError.salePriceNegative:
        return 'Le prix doit être positif.';
      case ProductError.quantityScaleInvalid:
        return 'La quantité de référence est invalide.';
      case ProductError.categoryNotFound:
        return 'La catégorie sélectionnée est invalide.';
      case ProductError.databaseError:
        return 'Erreur de base de données. Réessayez.';
      default:
        return 'Erreur lors de l\'enregistrement.';
    }
  }
}
