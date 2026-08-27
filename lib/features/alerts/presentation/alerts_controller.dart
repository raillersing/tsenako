import 'package:flutter_riverpod/flutter_riverpod.dart';

export '../data/alert_repository.dart';
import '../data/alert_repository.dart';
import '../../../platform/notifications/notification_service.dart';
import '../../onboarding/data/settings_repository.dart';

/// État de l'écran d'alertes.
class AlertsState {
  AlertsState({this.alerts = const [], this.isLoading = true, this.error});

  final List<Alert> alerts;
  final bool isLoading;
  final String? error;

  AlertsState copyWith({List<Alert>? alerts, bool? isLoading, String? error}) {
    return AlertsState(
      alerts: alerts ?? this.alerts,
      isLoading: isLoading ?? this.isLoading,
      error: error ?? this.error,
    );
  }
}

/// Controller de l'écran d'alertes.
class AlertsController extends StateNotifier<AlertsState> {
  AlertsController(this._repository, this._settingsRepository, this._storeId)
    : super(AlertsState());

  final AlertRepository _repository;
  final SettingsRepository _settingsRepository;
  final String _storeId;

  /// Charge les alertes actives du magasin.
  Future<void> load() async {
    state = state.copyWith(isLoading: true, error: null);
    final owner = await _settingsRepository.getOwner();
    final userId = owner?.id ?? '';
    final result = await _repository.getAlerts(_storeId, userId);
    result.when(
      success: (alerts) {
        state = state.copyWith(alerts: alerts, isLoading: false);
        // Notifications locales planifiées (P2) — non bloquant
        final expiringCount = alerts
            .where(
              (a) =>
                  a.type == AlertType.expiryToday ||
                  a.type == AlertType.expiry3d ||
                  a.type == AlertType.expiry7d ||
                  a.type == AlertType.expiry14d ||
                  a.type == AlertType.expiry30d,
            )
            .length;
        final stockCount = alerts
            .where(
              (a) =>
                  a.type == AlertType.lowStock ||
                  a.type == AlertType.outOfStock,
            )
            .length;
        // ignore: discarded_futures
        NotificationService.instance.scheduleDailySummary(
          expiringCount: expiringCount,
          stockCount: stockCount,
        );
      },
      failure: (_) {
        state = state.copyWith(
          isLoading: false,
          error: 'Erreur lors du chargement des alertes.',
        );
      },
    );
  }

  /// Acquitte une alerte et recharge la liste.
  Future<void> acknowledge(Alert alert) async {
    final owner = await _settingsRepository.getOwner();
    final userId = owner?.id ?? '';
    final result = await _repository.acknowledge(
      _storeId,
      alert.type.name,
      alert.entityId,
      userId,
    );
    result.when(
      success: (_) => load(),
      failure: (_) {
        state = state.copyWith(error: 'Erreur lors de l\'acquittement.');
      },
    );
  }
}
