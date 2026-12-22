import 'dart:io';

import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'money_text.dart';

/// Calcule un monogramme de 1 à 2 lettres majuscules à partir du nom produit.
String productMonogram(String name) {
  final words = name
      .trim()
      .split(RegExp(r'[\s\-_/]+'))
      .where((w) => w.isNotEmpty)
      .toList();
  final alphaWords = words
      .where((w) => RegExp(r'^[A-Za-zÀ-ÿ]').hasMatch(w))
      .toList();
  final source = alphaWords.isNotEmpty ? alphaWords : words;
  if (source.isEmpty) return 'P';
  if (source.length >= 2) {
    return '${source[0][0]}${source[1][0]}'.toUpperCase();
  }
  final word = source[0];
  return (word.length >= 2 ? word.substring(0, 2) : word).toUpperCase();
}

/// Tuile produit de la grille Vendre.
/// - Sans photo : monogramme vert profond (`green900`) sur fond `sand`, même
///   taille et même radius que la zone photo (jamais d'icône grise).
/// - Prix en `ink` graisse 800 (jamais `#FF7A1A` en petit texte sur fond clair).
/// - Si épuisé : opacité 0.45, non tappable, badge « Épuisé ».
class ProductTile extends StatefulWidget {
  const ProductTile({
    super.key,
    required this.name,
    required this.priceMinor,
    required this.stockLabel,
    required this.isOutOfStock,
    this.imagePath,
    this.cartQuantity = 0,
    this.cartQuantityLabel,
    this.isLowStock = false,
    this.isWeightUnit = false,
    this.onTap,
    this.onLongPress,
  });

  final String name;
  final int priceMinor;
  final String stockLabel;
  final bool isOutOfStock;
  final String? imagePath;
  final int cartQuantity;

  /// Libellé optionnel pour le badge panier (ex. `0.25` pour un produit au poids).
  final String? cartQuantityLabel;
  final bool isLowStock;
  final bool isWeightUnit;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  State<ProductTile> createState() => _ProductTileState();
}

class _ProductTileState extends State<ProductTile> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (widget.isOutOfStock || _pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final disableAnim = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final cardColor = isDark ? TColors.nightCard : TColors.paper;
    final line = isDark ? TColors.nightLine : TColors.line;
    final ink = isDark ? TColors.nightInk : TColors.ink;
    final inkSoft = isDark ? TColors.nightInkSoft : TColors.inkSoft;
    final badgeLabel = widget.cartQuantityLabel ?? '${widget.cartQuantity}';
    final hasCartQty =
        widget.cartQuantity > 0 || (widget.cartQuantityLabel?.isNotEmpty ?? false);

    final tile = AnimatedScale(
      scale: (_pressed && !disableAnim) ? 0.97 : 1.0,
      duration: Duration(milliseconds: disableAnim ? 0 : 120),
      curve: Curves.easeOutCubic,
      child: Opacity(
        opacity: widget.isOutOfStock ? 0.45 : 1.0,
        child: Container(
          constraints: const BoxConstraints(minHeight: 72),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(TRadius.card),
            border: Border.all(
              color: hasCartQty
                  ? (isDark ? TColors.lime : TColors.green900)
                  : line,
              width: hasCartQty ? 1.8 : 1,
            ),
            boxShadow: isDark ? null : const [TShadow.card],
          ),
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Zone photo / monogramme compacte (réduite d'~1/3 pour 8 produits visibles).
              Stack(
                children: [
                  _ProductMedia(
                    name: widget.name,
                    imagePath: widget.imagePath,
                    isDark: isDark,
                  ),
                  if (hasCartQty)
                    Positioned(
                      top: 4,
                      right: 4,
                      child: AnimatedScale(
                        scale: 1.0,
                        duration: Duration(milliseconds: disableAnim ? 0 : 180),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: isDark ? TColors.lime : TColors.green900,
                            borderRadius: BorderRadius.circular(TRadius.chip),
                          ),
                          child: Text(
                            badgeLabel,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: isDark ? TColors.green900 : Colors.white,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ),
                    )
                  else if (!widget.isOutOfStock)
                    Positioned(
                      bottom: 4,
                      right: 4,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: const BoxDecoration(
                          color: TColors.lime,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          widget.isWeightUnit
                              ? Icons.scale_rounded
                              : Icons.add_rounded,
                          size: 14,
                          color: TColors.green900,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 5),
              // Nom du produit (2 lignes max, compact).
              Text(
                widget.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  height: 1.15,
                  color: ink,
                ),
              ),
              const Spacer(),
              const SizedBox(height: 2),
              // Prix STRICTEMENT en ink 800 (jamais mango pur sur fond clair).
              MoneyText(
                widget.priceMinor,
                size: 15.5,
                color: ink,
                fontWeight: FontWeight.w800,
              ),
              const SizedBox(height: 1),
              Text(
                widget.isOutOfStock ? 'Épuisé' : widget.stockLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: (widget.isOutOfStock || widget.isLowStock)
                      ? FontWeight.w700
                      : FontWeight.w500,
                  color: widget.isOutOfStock
                      ? (isDark ? TColors.nightDanger : TColors.danger)
                      : widget.isLowStock
                          ? (isDark ? TColors.nightWarn : TColors.mangoDark)
                          : inkSoft,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (widget.isOutOfStock) {
      return Semantics(
        button: false,
        enabled: false,
        label: '${widget.name}, épuisé',
        child: tile,
      );
    }

    return Semantics(
      button: true,
      label:
          '${widget.name}, ${formatMoneyAr(widget.priceMinor)}, ${widget.stockLabel}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _setPressed(true),
        onTapUp: (_) => _setPressed(false),
        onTapCancel: () => _setPressed(false),
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        child: tile,
      ),
    );
  }
}

class _ProductMedia extends StatelessWidget {
  const _ProductMedia({
    required this.name,
    required this.imagePath,
    required this.isDark,
  });

  final String name;
  final String? imagePath;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final path = imagePath;
    final hasFile = path != null && path.isNotEmpty && File(path).existsSync();

    return Container(
      height: 50,
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDark ? TColors.nightSand : TColors.sand,
        borderRadius: BorderRadius.circular(14),
      ),
      clipBehavior: Clip.antiAlias,
      child: hasFile
          ? Image.file(
              File(path),
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => _Monogram(
                name: name,
                isDark: isDark,
              ),
            )
          : _Monogram(name: name, isDark: isDark),
    );
  }
}

class _Monogram extends StatelessWidget {
  const _Monogram({required this.name, required this.isDark});

  final String name;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        productMonogram(name),
        style: TextStyle(
          fontFamily: TFonts.display,
          fontSize: 22,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
          color: isDark ? TColors.lime : TColors.green900,
        ),
      ),
    );
  }
}
