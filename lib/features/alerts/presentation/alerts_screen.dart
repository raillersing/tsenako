import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/theme/tokens.dart';
import '../../../app/widgets/tsenako_widgets.dart';
import '../../../core/app_strings.dart';
import 'alerts_controller.dart';

/// Écran d'alertes groupées par urgence (Aujourd'hui / Cette semaine / À surveiller).
class AlertsScreen extends ConsumerStatefulWidget {
  const AlertsScreen({super.key});

  @override
  ConsumerState<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends ConsumerState<AlertsScreen> {
  @override
  void initState() {
    super.initState();
    Future(() => ref.read(alertsControllerProvider.notifier).load());
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(alertsControllerProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final count = state.alerts.length;

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.alertsTitle),
        actions: [
          if (count > 0)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: isDark ? TColors.nightWarnBg : TColors.warnBg,
                    borderRadius: BorderRadius.circular(TRadius.chip),
                  ),
                  child: Text(
                    '$count à traiter',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: isDark ? TColors.nightWarn : TColors.mangoDark,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: _body(context, state, isDark),
    );
  }

  Widget _body(BuildContext context, AlertsState state, bool isDark) {
    if (state.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (state.error != null) {
      return EmptyState(
        icon: Icons.error_outline_rounded,
        title: 'Chargement impossible',
        message: state.error!,
        actionLabel: AppStrings.retryButton,
        onAction: () => ref.read(alertsControllerProvider.notifier).load(),
      );
    }

    if (state.alerts.isEmpty) {
      return const EmptyState(
        icon: Icons.notifications_off_rounded,
        title: AppStrings.alertsEmptyTitle,
        message: AppStrings.alertsEmptySubtitle,
      );
    }

    final today = <Alert>[];
    final thisWeek = <Alert>[];
    final watch = <Alert>[];

    for (final alert in state.alerts) {
      switch (alert.type) {
        case AlertType.expiryToday:
        case AlertType.outOfStock:
          today.add(alert);
        case AlertType.expiry3d:
        case AlertType.expiry7d:
        case AlertType.lowStock:
          thisWeek.add(alert);
        case AlertType.expiry14d:
        case AlertType.expiry30d:
          watch.add(alert);
      }
    }

    Widget group(String title, List<Alert> items) {
      if (items.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: TSpace.sm, bottom: TSpace.sm),
            child: SectionHeader(title: title),
          ),
          for (final alert in items)
            _AlertCard(
              alert: alert,
              isDark: isDark,
              onAcknowledge: () async {
                await ref
                    .read(alertsControllerProvider.notifier)
                    .acknowledge(alert);
                ref.read(homeControllerProvider.notifier).load();
              },
            ),
        ],
      );
    }

    return RefreshIndicator(
      color: TColors.green700,
      onRefresh: () => ref.read(alertsControllerProvider.notifier).load(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          TSpace.screenPadding,
          TSpace.xs,
          TSpace.screenPadding,
          TSpace.lg,
        ),
        children: [
          group("Aujourd'hui", today),
          group('Cette semaine', thisWeek),
          group('À surveiller', watch),
        ],
      ),
    );
  }
}

class _AlertCard extends StatelessWidget {
  const _AlertCard({
    required this.alert,
    required this.isDark,
    required this.onAcknowledge,
  });

  final Alert alert;
  final bool isDark;
  final VoidCallback onAcknowledge;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg) = switch (alert.severity) {
      AlertSeverity.critical => (
        isDark ? TColors.nightDangerBg : TColors.dangerBg,
        isDark ? TColors.nightDanger : TColors.danger,
      ),
      AlertSeverity.warning => (
        isDark ? TColors.nightWarnBg : TColors.warnBg,
        isDark ? TColors.nightWarn : TColors.mangoDark,
      ),
      AlertSeverity.info => (
        isDark ? TColors.nightSand : TColors.sand,
        isDark ? TColors.lime : TColors.green700,
      ),
    };

    final icon = switch (alert.type) {
      AlertType.outOfStock => Icons.warning_amber_rounded,
      AlertType.lowStock => Icons.trending_down_rounded,
      AlertType.expiryToday => Icons.event_busy_rounded,
      _ => Icons.event_rounded,
    };

    final cardBg = isDark ? TColors.nightCard : TColors.paper;
    final line = isDark ? TColors.nightLine : TColors.line;
    final ink = isDark ? TColors.nightInk : TColors.ink;
    final inkSoft = isDark ? TColors.nightInkSoft : TColors.inkSoft;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: line),
        boxShadow: isDark ? null : const [TShadow.card],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: bg,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: fg, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  alert.title,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: ink,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  alert.subtitle,
                  style: TextStyle(fontSize: 13, color: inkSoft),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: BorderRadius.circular(TRadius.chip),
                      ),
                      child: Text(
                        _typeLabel(alert.type),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: fg,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: onAcknowledge,
                      style: TextButton.styleFrom(
                        foregroundColor:
                            isDark ? TColors.lime : TColors.green900,
                        backgroundColor: isDark
                            ? TColors.nightSand
                            : TColors.okBg,
                        minimumSize: const Size(44, 34),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(TRadius.chip),
                        ),
                      ),
                      child: const Text(
                        "C'est traité",
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _typeLabel(AlertType type) => switch (type) {
    AlertType.expiryToday => "Péremption aujourd'hui",
    AlertType.expiry3d => 'Péremption ≤ 3 jours',
    AlertType.expiry7d => 'Péremption ≤ 7 jours',
    AlertType.expiry14d => 'Péremption ≤ 14 jours',
    AlertType.expiry30d => 'Péremption ≤ 30 jours',
    AlertType.lowStock => 'Stock faible',
    AlertType.outOfStock => 'Rupture de stock',
  };
}
