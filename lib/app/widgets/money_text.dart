import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// Espace fine insécable utilisée comme séparateur de milliers (ex. `284 500 Ar`).
const String _thinSpace = '\u202F';

/// Formate un montant entier en ariary : `284 500 Ar` (sans décimales).
/// Gère les montants négatifs : `-1 500 Ar`.
String formatMoneyAr(int amountMinor, {bool showCurrency = true}) {
  final isNegative = amountMinor < 0;
  final digits = amountMinor.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) {
      buffer.write(_thinSpace);
    }
    buffer.write(digits[i]);
  }
  final prefix = isNegative ? '-' : '';
  final suffix = showCurrency ? ' Ar' : '';
  return '$prefix$buffer$suffix';
}

/// Widget unique d'affichage de montant : `284 500 Ar`, chiffres tabulaires.
class MoneyText extends StatelessWidget {
  const MoneyText(
    this.amount, {
    super.key,
    this.size = 16,
    this.color,
    this.fontWeight = FontWeight.w800,
    this.showCurrency = true,
    this.textAlign,
    this.maxLines = 1,
    this.useDisplayFont = false,
  });

  final int amount;
  final double size;
  final Color? color;
  final FontWeight fontWeight;
  final bool showCurrency;
  final TextAlign? textAlign;
  final int maxLines;
  final bool useDisplayFont;

  @override
  Widget build(BuildContext context) {
    final effectiveColor = amount < 0
        ? TColors.danger
        : (color ?? Theme.of(context).colorScheme.onSurface);

    return Text(
      formatMoneyAr(amount, showCurrency: showCurrency),
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      textAlign: textAlign,
      style: TextStyle(
        fontFamily: useDisplayFont ? TFonts.display : TFonts.body,
        fontSize: size,
        fontWeight: fontWeight,
        height: 1.15,
        color: effectiveColor,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}
