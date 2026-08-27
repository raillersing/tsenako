/// Validations et parsing pour les codes-barres.
///
/// Supporte EAN-8, EAN-13, UPC-A, UPC-E.
/// Les codes GS1 (GTIN-14 / SSCC / etc.) sont nettoyés et validés comme GTIN.
abstract class BarcodeUtils {
  /// Normalise un code lu : garde chiffres et lettres, retire espaces.
  static String normalize(String raw) {
    return raw.replaceAll(RegExp(r'\s+'), '').trim();
  }

  /// Calcule le checksum EAN/UPC/GTIN (modulo 10 avec poids alternés).
  static bool isValidCheckDigit(String code) {
    final digits = code.split('').map(int.tryParse).toList();
    if (digits.length < 8 || digits.any((d) => d == null)) return false;

    var sum = 0;
    // Pour EAN-13 : positions impaires (1-indexed) * 1, paires * 3.
    // Pour EAN-8 / UPC-A : même algorithme en partant de la fin.
    for (var i = 0; i < digits.length - 1; i++) {
      final weight = ((digits.length - 1 - i) % 2 == 0) ? 1 : 3;
      sum += digits[i]! * weight;
    }
    final checkDigit = (10 - (sum % 10)) % 10;
    return digits.last == checkDigit;
  }

  /// Détecte le type de code-barre standard.
  static BarcodeType classify(String raw) {
    final code = normalize(raw);
    if (code.isEmpty) return BarcodeType.unknown;
    if (RegExp(r'^\d+$').hasMatch(code)) {
      return switch (code.length) {
        8 => BarcodeType.ean8,
        12 => BarcodeType.upcA,
        13 => BarcodeType.ean13,
        14 => BarcodeType.gtin14,
        _ => BarcodeType.numeric,
      };
    }
    if (code.startsWith('(') && code.contains(')')) {
      return BarcodeType.gs1;
    }
    if (code.length >= 18 && RegExp(r'^\d+$').hasMatch(code)) {
      return BarcodeType.sscc;
    }
    return BarcodeType.unknown;
  }

  /// Extrait le GTIN d'un message GS1 simple de type (01)12345678901234.
  /// Retourne null si aucun AI 01 détecté.
  static String? extractGs1Gtin(String raw) {
    final normalized = raw.replaceAll(' ', '');
    final match = RegExp(r'\(01\)(\d+)').firstMatch(normalized);
    if (match == null) return null;
    final gtin = match.group(1)!;
    if (gtin.length != 14 || !isValidCheckDigit(gtin)) return null;
    return gtin;
  }

  /// Vérifie si un code est un code-barre standard valide.
  static bool isValidStandardBarcode(String raw) {
    final code = normalize(raw);
    final type = classify(code);
    return switch (type) {
      BarcodeType.ean8 ||
      BarcodeType.ean13 ||
      BarcodeType.upcA ||
      BarcodeType.gtin14 => isValidCheckDigit(code),
      _ => false,
    };
  }
}

enum BarcodeType { unknown, numeric, ean8, ean13, upcA, gtin14, sscc, gs1 }
