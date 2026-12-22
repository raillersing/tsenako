import 'package:flutter/material.dart';

/// Tsenako — Design tokens « Marché moderne malgache ».
abstract final class TColors {
  // Marque
  static const green900 = Color(0xFF0B3D2E);
  static const green700 = Color(0xFF116149);
  static const green600 = Color(0xFF16A34A);
  static const lime = Color(0xFFB7E26B);
  static const mango = Color(0xFFFF7A1A);
  static const mangoDark = Color(0xFFD95D06);

  // Neutres chauds
  static const cream = Color(0xFFFFF8EC);
  static const paper = Color(0xFFFFFFFF);
  static const sand = Color(0xFFF3E9D2);
  static const ink = Color(0xFF14201A);
  static const inkSoft = Color(0xFF5A6B60);
  static const line = Color(0xFFE7DCC4);

  // Sémantique
  static const danger = Color(0xFFD92D20);
  static const dangerBg = Color(0xFFFDECEA);
  static const warnBg = Color(0xFFFFF1E0);
  static const okBg = Color(0xFFE6F4EA);

  // Mode nuit
  static const nightBg = Color(0xFF0A1F18);
  static const nightCard = Color(0xFF123128);
  static const nightInk = Color(0xFFF2EFE4);
  static const nightInkSoft = Color(0xFFA9B9B0);
  static const nightLine = Color(0xFF1F4A3C);
  static const nightSand = Color(0xFF193E33);
  static const nightDangerBg = Color(0xFF421916);
  static const nightDanger = Color(0xFFFFB4AB);
  static const nightWarnBg = Color(0xFF3E2410);
  static const nightWarn = Color(0xFFFFC194);
}

/// Palette de couleurs proposée pour les catégories du catalogue.
const Map<String, Color> kCategoryPalette = {
  '#EF4444': Color(0xFFEF4444),
  '#F97316': Color(0xFFF97316),
  '#EAB308': Color(0xFFEAB308),
  '#84CC16': Color(0xFF84CC16),
  '#16A34A': Color(0xFF16A34A),
  '#14B8A6': Color(0xFF14B8A6),
  '#0EA5E9': Color(0xFF0EA5E9),
  '#3B82F6': Color(0xFF3B82F6),
  '#8B5CF6': Color(0xFF8B5CF6),
  '#EC4899': Color(0xFFEC4899),
  '#8D6E63': Color(0xFF8D6E63),
  '#64748B': Color(0xFF64748B),
};

abstract final class TRadius {
  static const card = 24.0;
  static const hero = 28.0;
  static const button = 18.0;
  static const input = 16.0;
  static const chip = 999.0;
  static const sheet = 28.0;
}

abstract final class TSpace {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
  static const screenPadding = 20.0;
}

abstract final class TShadow {
  static const card = BoxShadow(
    color: Color(0x140B3D2E),
    blurRadius: 24,
    offset: Offset(0, 8),
  );
  static const floating = BoxShadow(
    color: Color(0x330B3D2E),
    blurRadius: 24,
    offset: Offset(0, 10),
  );
}

/// Familles de polices préparées pour un passage immédiat en polices locales.
/// Dès que les fichiers `.ttf` sont ajoutés dans `assets/fonts/` et déclarés
/// dans `pubspec.yaml` sous les noms `'Fraunces'` et `'PlusJakartaSans'`,
/// remplacez simplement `null` par ces noms — aucune autre modification requise.
abstract final class TFonts {
  static const String? display = null; // -> 'Fraunces'
  static const String? body = null; // -> 'PlusJakartaSans'
}
