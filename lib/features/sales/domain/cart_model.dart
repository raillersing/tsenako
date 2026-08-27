import '../../../database/app_database.dart';

/// Ligne du panier de vente.
class CartLine {
  CartLine({required this.product, required this.quantityScaled, this.barcode});

  final Product product;
  int quantityScaled;
  final String? barcode;

  int get unitPriceMinor => product.salePriceMinor;

  int get lineTotalMinor {
    return unitPriceMinor * quantityScaled ~/ product.quantityScale;
  }

  CartLine copyWith({int? quantityScaled}) {
    return CartLine(
      product: product,
      quantityScaled: quantityScaled ?? this.quantityScaled,
      barcode: barcode,
    );
  }
}

/// État du panier de vente.
class CartState {
  const CartState({this.lines = const []});

  final List<CartLine> lines;

  bool get isEmpty => lines.isEmpty;

  int get itemCount => lines.length;

  int get totalMinor {
    return lines.fold(0, (sum, line) => sum + line.lineTotalMinor);
  }

  int get totalQuantityScaled {
    return lines.fold(0, (sum, line) => sum + line.quantityScaled);
  }

  CartState copyWith({List<CartLine>? lines}) {
    return CartState(lines: lines ?? this.lines);
  }
}

/// Erreurs métier du panier.
enum CartError {
  productArchived,
  quantityInvalid,
  duplicateBarcode,
  outOfStock,
}

/// Résultat d'une tentative d'ajout dans le panier.
class CartAddResult {
  const CartAddResult({this.error});

  final CartError? error;

  bool get isSuccess => error == null;
}
