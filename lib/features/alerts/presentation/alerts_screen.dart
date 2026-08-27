import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/app_strings.dart';
import 'alerts_controller.dart';

/// Écran d'alertes de stock et de péremption.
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

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.alertsTitle)),
      body: _body(context, state),
    );
  }

  Widget _body(BuildContext context, AlertsState state) {
    if (state.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (state.error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
              const SizedBox(height: 16),
              Text(state.error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () =>
                    ref.read(alertsControllerProvider.notifier).load(),
                child: const Text(AppStrings.retryButton),
              ),
            ],
          ),
        ),
      );
    }

    if (state.alerts.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.notifications_off_outlined,
                size: 56,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text(
                AppStrings.alertsEmptyTitle,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              const Text(
                AppStrings.alertsEmptySubtitle,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => ref.read(alertsControllerProvider.notifier).load(),
      child: ListView.builder(
        itemCount: state.alerts.length,
        itemBuilder: (context, index) {
          final alert = state.alerts[index];
          return _AlertCard(
            alert: alert,
            onAcknowledge: () =>
                ref.read(alertsControllerProvider.notifier).acknowledge(alert),
          );
        },
      ),
    );
  }
}

class _AlertCard extends StatelessWidget {
  const _AlertCard({required this.alert, required this.onAcknowledge});

  final Alert alert;
  final VoidCallback onAcknowledge;

  @override
  Widget build(BuildContext context) {
    final color = _color(context);
    final icon = _icon;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    alert.title,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    alert.subtitle,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _typeLabel(alert.type),
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: color, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.check_circle_outline),
              tooltip: AppStrings.alertsAcknowledge,
              onPressed: onAcknowledge,
            ),
          ],
        ),
      ),
    );
  }

  Color _color(BuildContext context) => switch (alert.severity) {
    AlertSeverity.critical => Theme.of(context).colorScheme.error,
    AlertSeverity.warning => Theme.of(context).colorScheme.tertiary,
    AlertSeverity.info => Theme.of(context).colorScheme.primary,
  };

  IconData get _icon => switch (alert.type) {
    AlertType.outOfStock => Icons.warning_amber_rounded,
    AlertType.lowStock => Icons.trending_down,
    AlertType.expiryToday => Icons.event_busy,
    _ => Icons.event,
  };

  String _typeLabel(AlertType type) => switch (type) {
    AlertType.expiryToday => 'Péremption aujourd\'hui',
    AlertType.expiry3d => 'Péremption ≤ 3 jours',
    AlertType.expiry7d => 'Péremption ≤ 7 jours',
    AlertType.expiry14d => 'Péremption ≤ 14 jours',
    AlertType.expiry30d => 'Péremption ≤ 30 jours',
    AlertType.lowStock => 'Stock faible',
    AlertType.outOfStock => 'Rupture de stock',
  };
}
