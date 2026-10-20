import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../database/app_database.dart';
import '../domain/cart_model.dart';

/// Controller du panier de vente.
/// Le panier est tenu en mémoire ; la persistance intervient lors de la clôture.
class CartController extends StateNotifier<CartState> {
  CartController() : super(const CartState());

  /// Ajoute un produit au panier. Si le produit est déjà présent,
  /// la quantité est incrémentée de [quantityScaled].
  /// [stockScaled] indique le stock actuellement disponible ; si la quantité
  /// totale dépasse le stock, l'ajout est refusé.
  CartAddResult addProduct(
    Product product, {
    int quantityScaled = 0,
    String? barcode,
    int stockScaled = 0,
  }) {
    assert(quantityScaled >= 0);
    if (product.archived) {
      return const CartAddResult(error: CartError.productArchived);
    }

    final existingIndex = state.lines.indexWhere(
      (line) => line.product.id == product.id,
    );

    if (existingIndex == -1) {
      if (quantityScaled == 0) {
        quantityScaled = product.quantityScale;
      }
      if (quantityScaled > stockScaled) {
        return const CartAddResult(error: CartError.outOfStock);
      }
      final newLines = List<CartLine>.from(state.lines)
        ..add(
          CartLine(
            product: product,
            quantityScaled: quantityScaled,
            barcode: barcode,
          ),
        );
      state = state.copyWith(lines: newLines);
      return const CartAddResult();
    } else {
      final delta = quantityScaled == 0
          ? product.quantityScale
          : quantityScaled;
      final newQuantity = state.lines[existingIndex].quantityScaled + delta;
      if (newQuantity > stockScaled) {
        return const CartAddResult(error: CartError.outOfStock);
      }
      _updateQuantity(existingIndex, newQuantity);
      return const CartAddResult();
    }
  }

  /// Incrémente la quantité d'une ligne d'une unité de référence produit
  /// (ou de [stepScaled] unités internes pour les produits au poids/volume).
  /// [stockScaled] est le stock actuellement disponible pour ce produit.
  CartAddResult incrementLine(
    int index, {
    int? stepScaled,
    int stockScaled = 0,
  }) {
    if (!_validIndex(index)) return const CartAddResult();
    final line = state.lines[index];
    final step = stepScaled ?? line.product.quantityScale;
    final newQuantity = line.quantityScaled + step;
    if (newQuantity > stockScaled) {
      return const CartAddResult(error: CartError.outOfStock);
    }
    _updateQuantity(index, newQuantity);
    return const CartAddResult();
  }

  /// Décrémente la quantité d'une ligne d'une unité de référence produit
  /// (ou de [stepScaled] unités internes pour les produits au poids/volume).
  /// Supprime la ligne si la quantité devient nulle ou négative.
  void decrementLine(int index, {int? stepScaled}) {
    if (!_validIndex(index)) return;
    final line = state.lines[index];
    final step = stepScaled ?? line.product.quantityScale;
    final newQuantity = line.quantityScaled - step;
    if (newQuantity <= 0) {
      removeLine(index);
    } else {
      _updateQuantity(index, newQuantity);
    }
  }

  /// Met à jour la quantité exacte d'une ligne.
  /// [stockScaled] est le stock actuellement disponible pour ce produit.
  CartAddResult setQuantity(
    int index,
    int quantityScaled, {
    int stockScaled = 0,
  }) {
    if (!_validIndex(index)) return const CartAddResult();
    if (quantityScaled <= 0) {
      removeLine(index);
      return const CartAddResult();
    }
    if (quantityScaled > stockScaled) {
      return const CartAddResult(error: CartError.outOfStock);
    }
    _updateQuantity(index, quantityScaled);
    return const CartAddResult();
  }

  /// Supprime une ligne du panier.
  void removeLine(int index) {
    if (!_validIndex(index)) return;
    final newLines = List<CartLine>.from(state.lines)..removeAt(index);
    state = state.copyWith(lines: newLines);
  }

  /// Vide le panier.
  void clear() {
    state = const CartState();
  }

  bool _validIndex(int index) => index >= 0 && index < state.lines.length;

  void _updateQuantity(int index, int quantityScaled) {
    final newLines = List<CartLine>.from(state.lines);
    newLines[index] = state.lines[index].copyWith(
      quantityScaled: quantityScaled,
    );
    state = state.copyWith(lines: newLines);
  }
}
