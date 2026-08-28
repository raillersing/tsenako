import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Thème Material 3 personnalisé de Tsenako — v4 editorial bento.
/// Vert profond comme couleur principale, ambre pour avertissement,
/// rouge réservé à l'erreur/destruction. Typo Fraunces 900 / Space Grotesk / IBM Plex.
/// Supporte les modes clair et sombre.
abstract class AppTheme {
  static const _seedColor = Color(0xFF0B6B4D);
  static const _bgColor = Color(0xFFFCFCF9);

  static ThemeData lightTheme() {
    final scheme = ColorScheme.fromSeed(
      seedColor: _seedColor,
      brightness: Brightness.light,
    );
    return _buildTheme(scheme, Brightness.light);
  }

  static ThemeData darkTheme() {
    final scheme = ColorScheme.fromSeed(
      seedColor: _seedColor,
      brightness: Brightness.dark,
    );
    return _buildTheme(scheme, Brightness.dark);
  }

  static ThemeData _buildTheme(ColorScheme scheme, Brightness brightness) {
    final isLight = brightness == Brightness.light;
    final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: brightness);
    final fraunces = GoogleFonts.frauncesTextTheme(base.textTheme);
    final spaceGrotesk = GoogleFonts.spaceGroteskTextTheme(base.textTheme);
    final ibmPlex = GoogleFonts.ibmPlexSansTextTheme(base.textTheme);
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: brightness,
      scaffoldBackgroundColor: isLight ? _bgColor : scheme.surface,
      textTheme: base.textTheme.copyWith(
        displayLarge: fraunces.displayLarge?.copyWith(fontWeight: FontWeight.w900, letterSpacing: -1.2),
        displayMedium: fraunces.displayMedium?.copyWith(fontWeight: FontWeight.w900),
        headlineSmall: fraunces.headlineSmall?.copyWith(fontWeight: FontWeight.w900, letterSpacing: -0.8),
        titleLarge: spaceGrotesk.titleLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.8),
        titleSmall: spaceGrotesk.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        labelSmall: GoogleFonts.ibmPlexMono(textStyle: base.textTheme.labelSmall?.copyWith(letterSpacing: 1.2, fontWeight: FontWeight.w500)),
        bodyMedium: ibmPlex.bodyMedium,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: (isLight ? _bgColor : scheme.surface).withValues(alpha: 0.92),
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: scheme.outlineVariant)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: scheme.primary, width: 1.5)),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: scheme.surface,
        selectedItemColor: scheme.primary,
        unselectedItemColor: scheme.onSurfaceVariant,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface,
        indicatorColor: scheme.primaryContainer,
        elevation: 0,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6))),
        shadowColor: Colors.black.withValues(alpha: 0.06),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      dividerTheme: const DividerThemeData(color: Color(0xFFEAE8E0)),
      chipTheme: ChipThemeData(
        backgroundColor: scheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999), side: const BorderSide(color: Color(0xFFEAE8E0))),
      ),
    );
  }
}
