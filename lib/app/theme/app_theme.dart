import 'package:flutter/material.dart';

import 'tokens.dart';

/// Thème Material 3 « Marché moderne malgache » pour Tsenako (clair & sombre).
///
/// Offline-first : utilise la police système avec l'échelle typographique et
/// les graisses exactes du brief (aucune requête réseau Google Fonts au
/// runtime). Dette polices : ajouter les fichiers `.ttf` de Fraunces et
/// Plus Jakarta Sans dans `assets/fonts/` et les déclarer dans `pubspec.yaml`
/// dès qu'ils sont disponibles hors ligne.
abstract final class AppTheme {
  static ThemeData lightTheme() {
    const scheme = ColorScheme(
      brightness: Brightness.light,
      primary: TColors.green900,
      onPrimary: Colors.white,
      primaryContainer: TColors.lime,
      onPrimaryContainer: TColors.green900,
      secondary: TColors.mango,
      onSecondary: Colors.white,
      secondaryContainer: TColors.warnBg,
      onSecondaryContainer: TColors.mangoDark,
      tertiary: TColors.lime,
      onTertiary: TColors.green900,
      error: TColors.danger,
      onError: Colors.white,
      errorContainer: TColors.dangerBg,
      onErrorContainer: TColors.danger,
      surface: TColors.cream,
      onSurface: TColors.ink,
      onSurfaceVariant: TColors.inkSoft,
      surfaceContainerLowest: TColors.paper,
      surfaceContainerLow: TColors.paper,
      surfaceContainer: TColors.sand,
      surfaceContainerHigh: TColors.sand,
      outline: TColors.line,
      outlineVariant: TColors.line,
    );
    return _buildTheme(scheme, isLight: true);
  }

  static ThemeData darkTheme() {
    const scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: TColors.lime,
      onPrimary: TColors.green900,
      primaryContainer: TColors.green700,
      onPrimaryContainer: TColors.lime,
      secondary: TColors.mango,
      onSecondary: Colors.white,
      secondaryContainer: Color(0xFF3E2410),
      onSecondaryContainer: Color(0xFFFFC194),
      tertiary: TColors.lime,
      onTertiary: TColors.green900,
      error: Color(0xFFFF6B5E),
      onError: TColors.nightBg,
      errorContainer: Color(0xFF421916),
      onErrorContainer: Color(0xFFFFB4AB),
      surface: TColors.nightBg,
      onSurface: TColors.nightInk,
      onSurfaceVariant: TColors.nightInkSoft,
      surfaceContainerLowest: TColors.nightBg,
      surfaceContainerLow: TColors.nightCard,
      surfaceContainer: TColors.nightCard,
      surfaceContainerHigh: TColors.nightSand,
      outline: TColors.nightLine,
      outlineVariant: TColors.nightLine,
    );
    return _buildTheme(scheme, isLight: false);
  }

  static ThemeData _buildTheme(ColorScheme scheme, {required bool isLight}) {
    final bg = isLight ? TColors.cream : TColors.nightBg;
    final cardColor = isLight ? TColors.paper : TColors.nightCard;
    final ink = isLight ? TColors.ink : TColors.nightInk;
    final inkSoft = isLight ? TColors.inkSoft : TColors.nightInkSoft;
    final line = isLight ? TColors.line : TColors.nightLine;
    final sand = isLight ? TColors.sand : TColors.nightSand;

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: scheme.brightness,
    );

    final bodyFont = TFonts.body != null
        ? base.textTheme.apply(fontFamily: TFonts.body)
        : base.textTheme;
    const displayStyle = TextStyle(fontFamily: TFonts.display);

    final textTheme = bodyFont.copyWith(
      displayLarge: displayStyle.copyWith(
        fontSize: 40,
        fontWeight: FontWeight.w800,
        height: 1.15,
        color: ink,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      displayMedium: displayStyle.copyWith(
        fontSize: 32,
        fontWeight: FontWeight.w800,
        height: 1.15,
        color: ink,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      headlineMedium: displayStyle.copyWith(
        fontSize: 28,
        fontWeight: FontWeight.w800,
        height: 1.15,
        letterSpacing: -0.5,
        color: ink,
      ),
      headlineSmall: displayStyle.copyWith(
        fontSize: 24,
        fontWeight: FontWeight.w800,
        height: 1.15,
        letterSpacing: -0.4,
        color: ink,
      ),
      titleLarge: bodyFont.titleLarge?.copyWith(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        height: 1.2,
        color: ink,
      ),
      titleMedium: bodyFont.titleMedium?.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        height: 1.3,
        color: ink,
      ),
      bodyLarge: bodyFont.bodyLarge?.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w500,
        height: 1.4,
        color: ink,
      ),
      bodyMedium: bodyFont.bodyMedium?.copyWith(
        fontSize: 15,
        fontWeight: FontWeight.w500,
        height: 1.4,
        color: ink,
      ),
      labelLarge: bodyFont.labelLarge?.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: ink,
      ),
      labelMedium: bodyFont.labelMedium?.copyWith(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.4,
        color: inkSoft,
      ),
      labelSmall: bodyFont.labelSmall?.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.4,
        color: inkSoft,
      ),
      bodySmall: bodyFont.bodySmall?.copyWith(
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
        height: 1.35,
        color: inkSoft,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: scheme.brightness,
      scaffoldBackgroundColor: bg,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: displayStyle.copyWith(
          fontSize: 24,
          fontWeight: FontWeight.w800,
          color: ink,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: cardColor,
        height: 72,
        elevation: 0,
        indicatorColor: TColors.lime.withValues(alpha: isLight ? 0.45 : 0.25),
        indicatorShape: const StadiumBorder(),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(
              color: isLight ? TColors.green900 : TColors.lime,
              size: 24,
            );
          }
          return IconThemeData(color: inkSoft, size: 24);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return textTheme.labelSmall?.copyWith(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            color: selected
                ? (isLight ? TColors.green900 : TColors.lime)
                : inkSoft,
          );
        }),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 56),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(TRadius.button),
          ),
          textStyle: textTheme.labelLarge?.copyWith(
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          side: BorderSide(color: line),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(TRadius.button),
          ),
          textStyle: textTheme.labelLarge?.copyWith(
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: isLight ? TColors.mangoDark : TColors.mango,
          textStyle: textTheme.labelLarge?.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: cardColor,
        contentPadding: const EdgeInsets.all(TSpace.md),
        prefixIconColor: inkSoft,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(TRadius.input),
          borderSide: BorderSide(color: line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(TRadius.input),
          borderSide: BorderSide(color: line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(TRadius.input),
          borderSide: BorderSide(
            color: isLight ? TColors.green700 : TColors.lime,
            width: 2,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(TRadius.input),
          borderSide: const BorderSide(color: TColors.danger, width: 1.5),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: sand,
        selectedColor: isLight ? TColors.green900 : TColors.lime,
        secondarySelectedColor: isLight ? TColors.green900 : TColors.lime,
        checkmarkColor: isLight ? Colors.white : TColors.green900,
        side: BorderSide.none,
        shape: const StadiumBorder(),
        labelStyle: WidgetStateTextStyle.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return textTheme.labelMedium!.copyWith(
            color: selected
                ? (isLight ? Colors.white : TColors.green900)
                : ink,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
          );
        }),
        secondaryLabelStyle: textTheme.labelMedium?.copyWith(
          color: isLight ? Colors.white : TColors.green900,
          fontWeight: FontWeight.w700,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      cardTheme: CardThemeData(
        color: cardColor,
        elevation: 0,
        shadowColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(TRadius.card),
          side: BorderSide(color: line),
        ),
        margin: EdgeInsets.zero,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: bg,
        modalBackgroundColor: bg,
        showDragHandle: true,
        dragHandleColor: line,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(TRadius.sheet),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: cardColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(TRadius.card),
        ),
        titleTextStyle: textTheme.titleLarge,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isLight ? TColors.green900 : TColors.lime,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: isLight ? Colors.white : TColors.green900,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(TRadius.input),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: TColors.mango,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(TRadius.button),
        ),
      ),
      dividerTheme: DividerThemeData(color: line, space: 1, thickness: 1),
    );
  }
}
