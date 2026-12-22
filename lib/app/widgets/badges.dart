import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// Badge de stock textuel + coloré (jamais la couleur seule).
class StockBadge extends StatelessWidget {
  const StockBadge({
    super.key,
    required this.quantity,
    this.threshold = 0,
    this.unitLabel,
    this.compact = false,
  });

  final int quantity;
  final int threshold;
  final String? unitLabel;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final unitSuffix =
        unitLabel != null && unitLabel!.isNotEmpty ? ' $unitLabel' : '';

    final (Color bg, Color fg, String label) = switch (quantity) {
      <= 0 => (
        isDark ? const Color(0xFF421916) : TColors.dangerBg,
        isDark ? const Color(0xFFFFB4AB) : TColors.danger,
        'Épuisé',
      ),
      _ when threshold > 0 && quantity <= threshold => (
        isDark ? const Color(0xFF3E2410) : TColors.warnBg,
        isDark ? const Color(0xFFFFC194) : TColors.mangoDark,
        'Plus que $quantity$unitSuffix',
      ),
      _ => (
        isDark ? TColors.nightSand : TColors.okBg,
        isDark ? TColors.lime : TColors.green700,
        '$quantity$unitSuffix en stock',
      ),
    };

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(TRadius.chip),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: compact ? 12 : 12.5,
          fontWeight: FontWeight.w700,
          color: fg,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// Badge de péremption FEFO : masqué si > 14 jours.
class ExpiryBadge extends StatelessWidget {
  const ExpiryBadge({super.key, required this.daysLeft});

  final int daysLeft;

  @override
  Widget build(BuildContext context) {
    if (daysLeft > 14) return const SizedBox.shrink();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final (Color bg, Color fg, String label) = daysLeft <= 0
        ? (
            isDark ? const Color(0xFF421916) : TColors.dangerBg,
            isDark ? const Color(0xFFFFB4AB) : TColors.danger,
            daysLeft < 0 ? 'Expiré' : 'Expire aujourd\'hui',
          )
        : daysLeft <= 3
            ? (
                isDark ? const Color(0xFF3E2410) : TColors.warnBg,
                isDark ? const Color(0xFFFFC194) : TColors.mangoDark,
                'Expire dans $daysLeft j',
              )
            : (
                isDark ? TColors.nightSand : TColors.sand,
                isDark ? TColors.nightInkSoft : TColors.inkSoft,
                '$daysLeft j',
              );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(TRadius.chip),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: fg,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// Trois états réels de synchronisation / autonomie de la caisse.
enum SyncBadgeState {
  /// Caisse non enrôlée sur un serveur PC : fonctionnement autonome local.
  standalone,

  /// Caisse enrôlée et aucune vente en attente d'envoi.
  synced,

  /// Caisse enrôlée avec une ou plusieurs ventes locales non transmises.
  pendingOffline,
}

/// Pastille dynamique de statut de synchronisation (remplace l'OfflinePill statique).
class SyncStatusPill extends StatelessWidget {
  const SyncStatusPill({
    super.key,
    required this.state,
    this.pendingCount = 0,
    this.compact = false,
    this.onDark = false,
  });

  final SyncBadgeState state;
  final int pendingCount;
  final bool compact;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final isDark = onDark || Theme.of(context).brightness == Brightness.dark;
    final (Color bg, Color dotColor, Color fg, IconData icon, String label) =
        switch (state) {
          SyncBadgeState.standalone => (
            isDark ? TColors.nightSand : TColors.okBg,
            TColors.green600,
            isDark ? TColors.lime : TColors.green700,
            Icons.smartphone_rounded,
            compact
                ? 'Autonome'
                : 'Autonome • sur l\'appareil',
          ),
          SyncBadgeState.synced => (
            isDark ? TColors.nightSand : TColors.okBg,
            TColors.green600,
            isDark ? TColors.lime : TColors.green700,
            Icons.sync_rounded,
            compact ? 'Synchro OK' : 'Reliée • synchro OK',
          ),
          SyncBadgeState.pendingOffline => (
            isDark ? const Color(0xFF3E2410) : TColors.warnBg,
            TColors.mango,
            isDark ? const Color(0xFFFFC194) : TColors.mangoDark,
            Icons.cloud_off_rounded,
            compact
                ? '$pendingCount en attente'
                : 'Hors ligne • $pendingCount vente${pendingCount > 1 ? 's' : ''} en attente',
          ),
        };

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 12,
        vertical: compact ? 5 : 6,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(TRadius.chip),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
