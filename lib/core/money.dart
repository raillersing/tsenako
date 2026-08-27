import 'package:intl/intl.dart';

/// Représentation d'un montant en entiers int64, unité mineure.
/// Pour MGA, l'unité est l'ariary entier (pas de sous-unité courante).
final class Money {
  const Money._(this.minor);
  final int minor;

  static Money? fromMinor(int value) {
    if (value < 0) return null;
    return Money._(value);
  }

  static Money zero() => const Money._(0);

  static Money? fromMajor({required int major, required int factor}) {
    if (major < 0 || factor <= 0) return null;
    return Money._(major * factor);
  }

  Money operator +(Money other) => Money._(minor + other.minor);
  Money operator -(Money other) => Money._(minor - other.minor);

  Money multiply(int quantity) => Money._(minor * quantity);

  String format(String currencyCode) {
    final symbol = switch (currencyCode) {
      'MGA' => 'Ar',
      'EUR' => '€',
      'USD' => '\$',
      _ => currencyCode,
    };
    return '$symbol ${NumberFormat('#,##0', 'fr').format(minor)}';
  }

  static String formatMinor(int minor) {
    return 'Ar ${NumberFormat('#,##0', 'fr').format(minor)}';
  }
}
