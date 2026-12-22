import 'dart:convert';

import '../../../core/result.dart';
import '../../../core/time_utils.dart';
import '../../../database/app_database.dart';

/// Niveau de sévérité d'une alerte.
enum AlertSeverity { critical, warning, info }

/// Types d'alertes de stock et de péremption.
enum AlertType {
  expiryToday,
  expiry3d,
  expiry7d,
  expiry14d,
  expiry30d,
  lowStock,
  outOfStock,
}

/// Alert métier affichée dans l'écran d'alertes.
class Alert {
  Alert({
    required this.type,
    required this.severity,
    required this.title,
    required this.subtitle,
    required this.entityId,
    this.productId,
    this.batchId,
    this.expiryDate,
    this.availableQuantity,
  });

  final AlertType type;
  final AlertSeverity severity;
  final String title;
  final String subtitle;
  final String entityId;
  final String? productId;
  final String? batchId;
  final DateTime? expiryDate;
  final int? availableQuantity;
}

/// Erreurs métier du repository d'alertes.
enum AlertError { databaseError }

/// Repository en lecture/écriture des alertes de stock et de péremption.
///
/// Les alertes sont calculées à la volée à partir des lots, mouvements et
/// seuils configurés ; les acquittements sont persistés dans
/// [AlertAcknowledgements].
class AlertRepository {
  AlertRepository(this._db);

  final AppDatabase _db;

  /// Renvoie les alertes actives du magasin pour l'utilisateur donné.
  Future<AppResult<List<Alert>, AlertError>> getAlerts(
    String storeId,
    String userId,
  ) async {
    try {
      final store = await (_db.select(
        _db.stores,
      )..where((s) => s.id.equals(storeId))).getSingleOrNull();
      if (store == null) return const Success([]);

      final timezone = store.timezone;
      final today = TimeUtils.todayInZone(timezone);
      final thresholds = _parseThresholds(store.expiryThresholdsJson);
      final maxThreshold = thresholds.isEmpty
          ? 30
          : thresholds.reduce((a, b) => a > b ? a : b);

      final acknowledged = await _acknowledgedKeys(storeId, userId);

      final products = await (_db.select(
        _db.products,
      )..where((p) => p.storeId.equals(storeId))).get();

      final activeProducts = products.where((p) => !p.archived).toList();

      final batches = await (_db.select(
        _db.stockBatches,
      )..where((b) => b.productId.isIn(activeProducts.map((p) => p.id)))).get();

      final movements = await (_db.select(
        _db.stockMovements,
      )..where((m) => m.storeId.equals(storeId))).get();

      final remainingByBatch = <String, int>{};
      for (final movement in movements) {
        final batchId = movement.batchId;
        if (batchId == null) continue;
        remainingByBatch[batchId] =
            (remainingByBatch[batchId] ?? 0) + movement.quantitySignedScaled;
      }

      final alerts = <Alert>[];

      // Péremption : une alerte par lot ayant encore du stock et proche de l'expiration.
      for (final batch in batches) {
        final expiry = batch.expiryDate;
        if (expiry == null) continue;
        final remaining = remainingByBatch[batch.id] ?? 0;
        if (remaining <= 0) continue;
        final days = expiry.difference(today).inDays;
        if (days < 0) continue; // déjà expiré : on ne l'affiche pas ici.
        if (days > maxThreshold) continue;

        final type = _expiryAlertType(days, thresholds);
        final key = _ackKey(type.name, batch.id);
        if (acknowledged.contains(key)) continue;

        final product = activeProducts.firstWhere(
          (p) => p.id == batch.productId,
        );
        final lotLabel = batch.lotNumber ?? 'Lot sans numéro';
        alerts.add(
          Alert(
            type: type,
            severity: _severityFor(type),
            title: product.name,
            subtitle: days == 0
                ? "$lotLabel — expire aujourd'hui"
                : '$lotLabel — expire dans ${_daysLabel(days)}',
            entityId: batch.id,
            productId: product.id,
            batchId: batch.id,
            expiryDate: expiry,
          ),
        );
      }

      // Stock faible / rupture : une alerte par produit.
      final availableByProduct = _computeAvailableByProduct(
        batches,
        movements,
        today,
      );
      for (final product in activeProducts) {
        final available = availableByProduct[product.id] ?? 0;
        final minStock = product.minStockScaled;

        AlertType? type;
        if (available <= 0) {
          type = AlertType.outOfStock;
        } else if (minStock > 0 && available < minStock) {
          type = AlertType.lowStock;
        }

        if (type == null) continue;

        final key = _ackKey(type.name, product.id);
        if (acknowledged.contains(key)) continue;

        alerts.add(
          Alert(
            type: type,
            severity: _severityFor(type),
            title: product.name,
            subtitle: _stockSubtitle(
              type,
              available,
              minStock,
              product.quantityScale,
              product.unit,
            ),
            entityId: product.id,
            productId: product.id,
            availableQuantity: available,
          ),
        );
      }

      alerts.sort((a, b) {
        final severityOrder = {
          AlertSeverity.critical: 0,
          AlertSeverity.warning: 1,
          AlertSeverity.info: 2,
        };
        final cmp = severityOrder[a.severity]!.compareTo(
          severityOrder[b.severity]!,
        );
        if (cmp != 0) return cmp;
        return a.title.compareTo(b.title);
      });

      return Success(alerts);
    } on Exception catch (_) {
      return const Failure(AlertError.databaseError);
    }
  }

  /// Acquitte une alerte pour un utilisateur donné.
  Future<AppResult<void, AlertError>> acknowledge(
    String storeId,
    String alertType,
    String entityId,
    String userId,
  ) async {
    try {
      final now = TimeUtils.nowUtc();
      await _db
          .into(_db.alertAcknowledgements)
          .insertOnConflictUpdate(
            AlertAcknowledgementsCompanion.insert(
              id: '${storeId}_${userId}_${alertType}_$entityId',
              storeId: storeId,
              alertType: alertType,
              entityId: entityId,
              userId: userId,
              acknowledgedAtUtc: now,
            ),
          );
      return const Success(null);
    } on Exception catch (_) {
      return const Failure(AlertError.databaseError);
    }
  }

  List<int> _parseThresholds(String json) {
    try {
      final list = jsonDecode(json) as List;
      return list.cast<int>().where((t) => t > 0).toList()..sort();
    } on Exception catch (_) {
      return const [3, 7, 14, 30];
    }
  }

  AlertType _expiryAlertType(int days, List<int> thresholds) {
    if (days == 0) return AlertType.expiryToday;
    final sorted = [...thresholds]..sort();
    for (final threshold in sorted) {
      if (days <= threshold) {
        return switch (threshold) {
          3 => AlertType.expiry3d,
          7 => AlertType.expiry7d,
          14 => AlertType.expiry14d,
          30 => AlertType.expiry30d,
          _ => AlertType.expiry30d,
        };
      }
    }
    return AlertType.expiry30d;
  }

  AlertSeverity _severityFor(AlertType type) => switch (type) {
    AlertType.outOfStock || AlertType.expiryToday => AlertSeverity.critical,
    AlertType.lowStock ||
    AlertType.expiry3d ||
    AlertType.expiry7d => AlertSeverity.warning,
    AlertType.expiry14d || AlertType.expiry30d => AlertSeverity.info,
  };

  String _daysLabel(int days) {
    if (days == 0) return 'aujourd\'hui';
    if (days == 1) return '1 jour';
    return '$days jours';
  }

  String _stockSubtitle(
    AlertType type,
    int available,
    int minStock,
    int quantityScale,
    String unit,
  ) {
    final quantityLabel = _formatScaled(available, quantityScale, unit);
    if (type == AlertType.outOfStock) {
      return 'Rupture de stock — $quantityLabel';
    }
    return 'Stock faible — $quantityLabel (seuil : ${_formatScaled(minStock, quantityScale, unit)})';
  }

  String _formatScaled(int scaled, int scale, String unit) {
    if (scaled % scale == 0) {
      return '${scaled ~/ scale} $unit';
    }
    final value = scaled / scale;
    return '${value.toStringAsFixed(3)} $unit';
  }

  Map<String, int> _computeAvailableByProduct(
    List<StockBatche> batches,
    List<StockMovement> movements,
    DateTime today,
  ) {
    final result = <String, int>{};
    final remainingByBatch = <String, int>{};

    for (final movement in movements) {
      final batchId = movement.batchId;
      if (batchId == null) continue;
      remainingByBatch[batchId] =
          (remainingByBatch[batchId] ?? 0) + movement.quantitySignedScaled;
    }

    for (final batch in batches) {
      if (batch.expiryDate != null && batch.expiryDate!.isBefore(today)) {
        continue;
      }
      final remaining = remainingByBatch[batch.id] ?? 0;
      if (remaining <= 0) continue;
      result[batch.productId] = (result[batch.productId] ?? 0) + remaining;
    }

    return result;
  }

  Future<Set<String>> _acknowledgedKeys(String storeId, String userId) async {
    final rows = await (_db.select(
      _db.alertAcknowledgements,
    )..where((a) => a.storeId.equals(storeId))).get();
    return rows
        .where((r) => r.userId == userId)
        .map((r) => _ackKey(r.alertType, r.entityId))
        .toSet();
  }

  String _ackKey(String alertType, String entityId) => '${alertType}_$entityId';
}
