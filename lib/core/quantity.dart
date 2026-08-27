/// Représentation d'une quantité entière mise à l'échelle par produit.
/// Exemple : pour 1,5 kg avec `scale = 1000`, la quantité stockée est 1500.
final class Quantity {
  const Quantity._(this.scaled);
  final int scaled;

  static Quantity? fromScaled(int value) {
    if (value <= 0) return null;
    return Quantity._(value);
  }

  static Quantity? fromDisplay({required num value, required int scale}) {
    if (value <= 0 || scale <= 0) return null;
    return Quantity._((value * scale).round());
  }

  Quantity add(Quantity other) => Quantity._(scaled + other.scaled);
  Quantity subtract(Quantity other) => Quantity._(scaled - other.scaled);

  double toDisplay(int scale) => scale == 0 ? 0.0 : scaled / scale;

  String format(int scale, {int fractionDigits = 2}) {
    final display = toDisplay(scale);
    // Si l'échelle permet des entiers stricts, afficher sans décimale.
    if (scale == 1) return display.toStringAsFixed(0);
    return display.toStringAsFixed(fractionDigits);
  }
}
