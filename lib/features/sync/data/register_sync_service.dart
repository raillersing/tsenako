import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';

import '../../../core/time_utils.dart';
import '../../../database/app_database.dart';

/// Réponse HTTP minimale pour permettre le test sans dépendance externe
/// et la simulation déterministe de réponses perdues / coupures réseau.
class SyncHttpResponse {
  const SyncHttpResponse({required this.statusCode, required this.body});
  final int statusCode;
  final String body;
}

typedef SyncHttpTransport = Future<SyncHttpResponse> Function({
  required String method,
  required Uri uri,
  required Map<String, String> headers,
  String? body,
});

/// Résumé d'un cycle de synchronisation caisse <-> serveur local.
class SyncCycleReport {
  const SyncCycleReport({
    required this.online,
    this.ackedCount = 0,
    this.conflictCount = 0,
    this.rejectedCount = 0,
    this.pulledProducts = 0,
    this.pulledQuotas = 0,
    this.errorMessage,
  });

  final bool online;
  final int ackedCount;
  final int conflictCount;
  final int rejectedCount;
  final int pulledProducts;
  final int pulledQuotas;
  final String? errorMessage;
}

/// État synthétique de la file durable locale (destiné à la supervision / diagnostic).
class LocalSyncStatus {
  const LocalSyncStatus({
    required this.configured,
    this.serverUrl,
    this.registerName,
    required this.pendingCount,
    required this.conflictCount,
    required this.rejectedCount,
    required this.canSellOnline,
    required this.canSellOffline,
    this.offlineAuthExpiresAt,
    this.pendingRevocation = false,
    this.revoked = false,
    this.oldestPendingAtUtc,
    this.lastSyncAtUtc,
  });

  final bool configured;
  final String? serverUrl;
  final String? registerName;
  final int pendingCount;
  final int conflictCount;
  final int rejectedCount;
  final bool canSellOnline;
  final bool canSellOffline;
  final DateTime? offlineAuthExpiresAt;
  final bool pendingRevocation;
  final bool revoked;
  final DateTime? oldestPendingAtUtc;
  final DateTime? lastSyncAtUtc;

  bool get offlineAuthExpired =>
      offlineAuthExpiresAt != null &&
      !offlineAuthExpiresAt!.isAfter(TimeUtils.nowUtc());
}

/// Service de synchronisation durable entre la caisse SQLite (Flutter) et
/// le serveur local PostgreSQL (`/api/registers/sync/push` & `/pull`).
class RegisterSyncService {
  RegisterSyncService(this._db, {SyncHttpTransport? transport})
    : _transport = transport ?? _defaultHttpTransport;

  final AppDatabase _db;
  final SyncHttpTransport _transport;
  bool _syncInFlight = false;

  static Future<SyncHttpResponse> _defaultHttpTransport({
    required String method,
    required Uri uri,
    required Map<String, String> headers,
    String? body,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client.openUrl(method, uri);
      headers.forEach((k, v) => request.headers.set(k, v));
      if (body != null) {
        final bytes = utf8.encode(body);
        request.headers.contentLength = bytes.length;
        request.add(bytes);
      }
      final response = await request.close().timeout(const Duration(seconds: 15));
      final responseBody = await response.transform(utf8.decoder).join();
      return SyncHttpResponse(
        statusCode: response.statusCode,
        body: responseBody,
      );
    } finally {
      client.close();
    }
  }

  /// Configure l'enrôlement de cette caisse auprès du serveur local du magasin.
  Future<void> configureRegister({
    required String serverBaseUrl,
    required String registerToken,
    String storeId = '',
    String? registerId,
    String? registerName,
    bool canSellOnline = true,
    bool canSellOffline = true,
    DateTime? offlineAuthExpiresAt,
  }) async {
    final normalized = serverBaseUrl.endsWith('/')
        ? serverBaseUrl.substring(0, serverBaseUrl.length - 1)
        : serverBaseUrl;
    final existingUrl = await (_db.select(_db.appSettings)
          ..where((s) => s.key.equals('register_server_url')))
        .getSingleOrNull();
    final existingStore = await (_db.select(_db.appSettings)
          ..where((s) => s.key.equals('register_store_id')))
        .getSingleOrNull();
    final endpointChanged =
        (existingUrl?.value ?? '') != normalized ||
        (storeId.isNotEmpty && (existingStore?.value ?? '') != storeId);

    final now = TimeUtils.nowUtc();
    final entries = <String, String>{
      'register_server_url': normalized,
      'register_token': registerToken,
      'register_store_id': storeId,
      'register_id': ?registerId,
      'register_name': ?registerName,
      'register_can_sell_online': canSellOnline ? 'true' : 'false',
      'register_can_sell_offline': canSellOffline ? 'true' : 'false',
      'register_offline_expires_at':
          offlineAuthExpiresAt?.toUtc().toIso8601String() ?? '',
      'register_pending_revocation': 'false',
      'register_revoked': 'false',
      if (endpointChanged) 'sync_cursor_version': '0',
      if (endpointChanged) 'sync_cursor_id': '',
    };
    await _db.transaction(() async {
      for (final e in entries.entries) {
        await _db
            .into(_db.appSettings)
            .insertOnConflictUpdate(
              AppSettingsCompanion.insert(
                key: e.key,
                value: e.value,
                updatedAtUtc: now,
              ),
            );
      }
    });
  }

  Future<Map<String, String>> _readConfig() async {
    final rows = await _db.select(_db.appSettings).get();
    return {for (final r in rows) r.key: r.value};
  }

  Future<void> _setSetting(String key, String value, DateTime now) async {
    await _db
        .into(_db.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(key: key, value: value, updatedAtUtc: now),
        );
  }

  /// Retourne l'état local de la file de synchronisation et des droits de la caisse.
  Future<LocalSyncStatus> getStatus() async {
    final cfg = await _readConfig();
    final configured =
        (cfg['register_server_url'] ?? '').isNotEmpty &&
        (cfg['register_token'] ?? '').isNotEmpty;
    final outboxRows = await _db.select(_db.syncOutbox).get();
    final pending = outboxRows.where((r) => r.status == 'pending').toList()
      ..sort((a, b) => a.createdAtUtc.compareTo(b.createdAtUtc));
    final conflicts = outboxRows.where((r) => r.status == 'conflict').length;
    final rejected = outboxRows.where((r) => r.status == 'rejected').length;

    return LocalSyncStatus(
      configured: configured,
      serverUrl: cfg['register_server_url'],
      registerName: cfg['register_name'],
      pendingCount: pending.length,
      conflictCount: conflicts,
      rejectedCount: rejected,
      canSellOnline: cfg['register_can_sell_online'] != 'false',
      canSellOffline: cfg['register_can_sell_offline'] == 'true',
      offlineAuthExpiresAt: DateTime.tryParse(
        cfg['register_offline_expires_at'] ?? '',
      ),
      pendingRevocation: cfg['register_pending_revocation'] == 'true',
      revoked: cfg['register_revoked'] == 'true',
      oldestPendingAtUtc: pending.isEmpty ? null : pending.first.createdAtUtc,
      lastSyncAtUtc: DateTime.tryParse(cfg['register_last_sync_at'] ?? ''),
    );
  }

  /// Liste les opérations non acquittées (en attente, rejetées ou en conflit) pour le gérant.
  Future<List<SyncOutboxData>> listUnackedOperations() {
    return (_db.select(_db.syncOutbox)
          ..where((o) => o.status.isNotValue('acked'))
          ..orderBy([(o) => OrderingTerm.asc(o.createdAtUtc)]))
        .get();
  }

  /// Permet au gérant de relancer une opération rejetée après correction.
  Future<void> requeueRejected(String operationId) async {
    await (_db.update(
      _db.syncOutbox,
    )..where((o) => o.operationId.equals(operationId) & o.status.equals('rejected')))
        .write(
          SyncOutboxCompanion(
            status: const Value('pending'),
            lastError: const Value(null),
            updatedAtUtc: Value(TimeUtils.nowUtc()),
          ),
        );
  }

  /// Retourne le quota hors ligne restant localement pour un produit, ou null si la caisse
  /// n'est pas configurée avec des quotas serveur.
  Future<int?> getRemainingOfflineQuotaScaled(String productId) async {
    final quota = await (_db.select(
      _db.offlineQuotas,
    )..where((q) => q.productId.equals(productId))).getSingleOrNull();
    if (quota == null) return 0;
    final rem = quota.allocatedScaled - quota.consumedScaled;
    return rem < 0 ? 0 : rem;
  }

  /// Pousse les opérations en attente vers le serveur local.
  /// Acquitte UNIQUEMENT après confirmation explicite du serveur (`status == 'acked'`).
  /// En cas de coupure ou réponse perdue, conserve l'opération avec le MÊME `operationId`.
  Future<SyncCycleReport> pushPendingOperations() async {
    final cfg = await _readConfig();
    final baseUrl = cfg['register_server_url'] ?? '';
    final token = cfg['register_token'] ?? '';
    final storeId = cfg['register_store_id'] ?? '';
    if (baseUrl.isEmpty || token.isEmpty) {
      return const SyncCycleReport(online: false, errorMessage: 'not_configured');
    }

    final pending = await (_db.select(_db.syncOutbox)
          ..where((o) => o.status.equals('pending'))
          ..orderBy([(o) => OrderingTerm.asc(o.createdAtUtc)]))
        .get();

    if (pending.isEmpty) {
      return const SyncCycleReport(online: true);
    }

    int acked = 0;
    int conflicts = 0;
    int rejected = 0;
    String? lastErrorMessage;

    // Le serveur limite chaque requête push à 100 opérations maximum.
    const batchSize = 100;
    for (var offset = 0; offset < pending.length; offset += batchSize) {
      final chunk = pending.sublist(
        offset,
        offset + batchSize > pending.length ? pending.length : offset + batchSize,
      );
      final remainingCount = pending.length - offset - acked;
      final now = TimeUtils.nowUtc();
      final operations = chunk
          .map((row) => jsonDecode(row.payloadJson) as Map<String, dynamic>)
          .toList();

      SyncHttpResponse response;
      try {
        response = await _transport(
          method: 'POST',
          uri: Uri.parse('$baseUrl/api/registers/sync/push'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({
            'storeId': storeId,
            'operations': operations,
            'pendingCount': remainingCount < 0 ? 0 : remainingCount,
            'oldestPendingAt':
                pending.first.createdAtUtc.toUtc().toIso8601String(),
          }),
        );
      } catch (e) {
        // Coupure réseau ou réponse perdue : on incrémente attempts et on PRÉSERVE les opérations.
        await _db.transaction(() async {
          for (final row in chunk) {
            await (_db.update(
              _db.syncOutbox,
            )..where((o) => o.id.equals(row.id))).write(
              SyncOutboxCompanion(
                attempts: Value(row.attempts + 1),
                lastError: Value('network_error: $e'),
                updatedAtUtc: Value(now),
              ),
            );
          }
        });
        return SyncCycleReport(
          online: false,
          ackedCount: acked,
          conflictCount: conflicts,
          rejectedCount: rejected,
          errorMessage: 'network_error: $e',
        );
      }

      if (response.statusCode >= 500 ||
          response.statusCode == 401 ||
          response.statusCode == 403 ||
          response.statusCode == 404 ||
          response.statusCode == 429 ||
          response.statusCode == 400) {
        final code = 'http_${response.statusCode}';
        await _db.transaction(() async {
          for (final row in chunk) {
            await (_db.update(
              _db.syncOutbox,
            )..where((o) => o.id.equals(row.id))).write(
              SyncOutboxCompanion(
                attempts: Value(row.attempts + 1),
                lastError: Value(code),
                updatedAtUtc: Value(now),
              ),
            );
          }
        });
        return SyncCycleReport(
          online: response.statusCode < 500 && response.statusCode != 429,
          ackedCount: acked,
          conflictCount: conflicts,
          rejectedCount: rejected,
          errorMessage: code,
        );
      }

      Map<String, dynamic> decoded;
      try {
        decoded = jsonDecode(response.body) as Map<String, dynamic>;
      } catch (_) {
        return SyncCycleReport(
          online: false,
          ackedCount: acked,
          conflictCount: conflicts,
          rejectedCount: rejected,
          errorMessage: 'invalid_json',
        );
      }

      final results = (decoded['results'] as List?) ?? const [];
      final resultByOpId = <String, Map<String, dynamic>>{};
      for (final item in results) {
        if (item is Map<String, dynamic> && item['operationId'] is String) {
          resultByOpId[item['operationId'] as String] = item;
        }
      }

      await _db.transaction(() async {
        for (final row in chunk) {
          final item = resultByOpId[row.operationId];
          if (item == null) {
            // Aucun accusé reçu pour cette opération : on la préserve en pending.
            lastErrorMessage = 'missing_ack';
            await (_db.update(
              _db.syncOutbox,
            )..where((o) => o.id.equals(row.id))).write(
              SyncOutboxCompanion(
                attempts: Value(row.attempts + 1),
                lastError: const Value('missing_ack'),
                updatedAtUtc: Value(now),
              ),
            );
            continue;
          }
          final status = item['status'] as String?;
          if (status == 'acked') {
            acked++;
            await (_db.update(
              _db.syncOutbox,
            )..where((o) => o.id.equals(row.id))).write(
              SyncOutboxCompanion(
                status: const Value('acked'),
                attempts: Value(row.attempts + 1),
                lastError: const Value(null),
                serverResultId: Value(item['saleId'] as String?),
                updatedAtUtc: Value(now),
                ackedAtUtc: Value(now),
              ),
            );
          } else if (status == 'conflict') {
            conflicts++;
            await (_db.update(
              _db.syncOutbox,
            )..where((o) => o.id.equals(row.id))).write(
              SyncOutboxCompanion(
                status: const Value('conflict'),
                attempts: Value(row.attempts + 1),
                lastError: Value(item['error'] as String? ?? 'operation_conflict'),
                updatedAtUtc: Value(now),
              ),
            );
          } else if (status == 'rejected') {
            final err = item['error'] as String? ?? 'rejected';
            if (err == 'service_unavailable') {
              lastErrorMessage = err;
              await (_db.update(
                _db.syncOutbox,
              )..where((o) => o.id.equals(row.id))).write(
                SyncOutboxCompanion(
                  attempts: Value(row.attempts + 1),
                  lastError: Value(err),
                  updatedAtUtc: Value(now),
                ),
              );
            } else {
              rejected++;
              await (_db.update(
                _db.syncOutbox,
              )..where((o) => o.id.equals(row.id))).write(
                SyncOutboxCompanion(
                  status: const Value('rejected'),
                  attempts: Value(row.attempts + 1),
                  lastError: Value(err),
                  updatedAtUtc: Value(now),
                ),
              );
            }
          }
        }
        if (acked > 0) {
          await _setSetting('register_last_sync_at', now.toIso8601String(), now);
        }
      });
    }

    return SyncCycleReport(
      online: true,
      ackedCount: acked,
      conflictCount: conflicts,
      rejectedCount: rejected,
      errorMessage: lastErrorMessage,
    );
  }

  /// Récupère par pages (reprise sans perte par curseur serveur) le catalogue,
  /// les prix validés, les droits de la caisse et ses quotas hors ligne.
  /// Ne modifie JAMAIS les ventes déjà enregistrées localement.
  Future<SyncCycleReport> pullCatalogAndQuotas({int pageLimit = 100}) async {
    final cfg = await _readConfig();
    final baseUrl = cfg['register_server_url'] ?? '';
    final token = cfg['register_token'] ?? '';
    if (baseUrl.isEmpty || token.isEmpty) {
      return const SyncCycleReport(online: false, errorMessage: 'not_configured');
    }

    int cursorVersion = int.tryParse(cfg['sync_cursor_version'] ?? '0') ?? 0;
    String cursorId = cfg['sync_cursor_id'] ?? '';
    int totalPulledProducts = 0;
    int totalPulledQuotas = 0;

    final pendingRows = await (_db.select(_db.syncOutbox)
          ..where((o) => o.status.equals('pending'))
          ..orderBy([(o) => OrderingTerm.asc(o.createdAtUtc)]))
        .get();

    // Calcul des consommations hors ligne encore NON acquittées localement,
    // afin de ne pas ré-accorder un quota déjà consommé localement avant synchro.
    final pendingOfflineConsumed = <String, int>{};
    for (final row in pendingRows) {
      try {
        final payload = jsonDecode(row.payloadJson) as Map<String, dynamic>;
        if (payload['soldOffline'] == true) {
          final lines = (payload['lines'] as List?) ?? const [];
          for (final l in lines) {
            if (l is Map<String, dynamic>) {
              final pid = l['productId'] as String?;
              final qty = l['quantityScaled'] as int?;
              if (pid != null && qty != null && qty > 0) {
                pendingOfflineConsumed[pid] =
                    (pendingOfflineConsumed[pid] ?? 0) + qty;
              }
            }
          }
        }
      } catch (_) {}
    }

    bool hasMore = true;
    int guard = 0;

    while (hasMore && guard < 50) {
      guard++;
      final queryParams = <String, String>{
        'afterVersion': '$cursorVersion',
        'afterId': cursorId,
        'limit': '$pageLimit',
        'pendingCount': '${pendingRows.length}',
        'oldestPendingAt': pendingRows.isEmpty
            ? ''
            : pendingRows.first.createdAtUtc.toUtc().toIso8601String(),
      };
      final uri = Uri.parse(
        '$baseUrl/api/registers/sync/pull',
      ).replace(queryParameters: queryParams);

      SyncHttpResponse response;
      try {
        response = await _transport(
          method: 'GET',
          uri: uri,
          headers: {'Authorization': 'Bearer $token'},
        );
      } catch (e) {
        return SyncCycleReport(
          online: false,
          pulledProducts: totalPulledProducts,
          pulledQuotas: totalPulledQuotas,
          errorMessage: 'network_error: $e',
        );
      }

      if (response.statusCode != 200) {
        return SyncCycleReport(
          online: response.statusCode < 500,
          pulledProducts: totalPulledProducts,
          pulledQuotas: totalPulledQuotas,
          errorMessage: 'http_${response.statusCode}',
        );
      }

      Map<String, dynamic> data;
      try {
        data = jsonDecode(response.body) as Map<String, dynamic>;
      } catch (_) {
        return SyncCycleReport(
          online: false,
          pulledProducts: totalPulledProducts,
          pulledQuotas: totalPulledQuotas,
          errorMessage: 'invalid_json',
        );
      }
      final storeJson = data['store'] as Map<String, dynamic>;
      final registerJson = data['register'] as Map<String, dynamic>;
      final productsJson = (data['products'] as List?) ?? const [];
      final cashAccountsJson = (data['cashAccounts'] as List?) ?? const [];
      final quotasJson = (data['quotas'] as List?) ?? const [];
      final cursorJson = data['cursor'] as Map<String, dynamic>;
      final now = TimeUtils.nowUtc();
      final storeId = storeJson['id'] as String;

      // Chaque page est appliquée atomiquement : le curseur n'avance qu'après commit SQLite.
      await _db.transaction(() async {
        await _db
            .into(_db.stores)
            .insertOnConflictUpdate(
              StoresCompanion.insert(
                id: storeId,
                name: storeJson['name'] as String,
                currencyCode: Value(storeJson['currencyCode'] as String? ?? 'MGA'),
                locale: Value(storeJson['locale'] as String? ?? 'fr'),
                timezone: Value(storeJson['timezone'] as String? ?? 'UTC'),
                createdAtUtc: now,
                updatedAtUtc: now,
              ),
            );

        for (final acc in cashAccountsJson) {
          final a = acc as Map<String, dynamic>;
          await _db
              .into(_db.cashAccounts)
              .insertOnConflictUpdate(
                CashAccountsCompanion.insert(
                  id: a['id'] as String,
                  storeId: storeId,
                  name: a['name'] as String,
                  accountType: a['accountType'] as String,
                  openingBalanceMinor: Value(a['openingBalanceMinor'] as int? ?? 0),
                  active: const Value(true),
                  createdAtUtc: now,
                ),
              );
        }

        // Met à jour les produits & codes-barres sans jamais toucher aux tables sales / sale_lines.
        for (final pRaw in productsJson) {
          final p = pRaw as Map<String, dynamic>;
          final productId = p['id'] as String;
          await _db
              .into(_db.products)
              .insertOnConflictUpdate(
                ProductsCompanion.insert(
                  id: productId,
                  storeId: storeId,
                  internalCode: p['internalCode'] as String,
                  name: p['name'] as String,
                  unit: p['unit'] as String? ?? 'pcs',
                  quantityScale: Value(p['quantityScale'] as int? ?? 1000),
                  salePriceMinor: p['salePriceMinor'] as int,
                  minStockScaled: Value(p['minStockScaled'] as int? ?? 0),
                  trackExpiry: Value(p['trackExpiry'] as bool? ?? false),
                  archived: Value(p['archived'] as bool? ?? false),
                  createdAtUtc: now,
                  updatedAtUtc:
                      DateTime.tryParse(p['updatedAtUtc'] as String? ?? '') ?? now,
                ),
              );

          final barcodes = (p['barcodes'] as List?) ?? const [];
          for (final bcRaw in barcodes) {
            final bc = bcRaw as Map<String, dynamic>;
            await _db
                .into(_db.productBarcodes)
                .insertOnConflictUpdate(
                  ProductBarcodesCompanion.insert(
                    id: bc['id'] as String,
                    productId: productId,
                    rawCode: bc['rawCode'] as String,
                    normalizedCode: bc['normalizedCode'] as String,
                    active: const Value(true),
                    createdAtUtc: now,
                  ),
                );
          }
          totalPulledProducts++;
        }

        // Met à jour les droits et l'identité du magasin / caisse
        await _setSetting('register_store_id', storeId, now);
        await _setSetting('onboarding_complete', 'true', now);
        await _setSetting('register_id', registerJson['id'] as String, now);
        await _setSetting('register_name', registerJson['name'] as String, now);
        await _setSetting(
          'register_can_sell_online',
          (registerJson['canSellOnline'] == true) ? 'true' : 'false',
          now,
        );
        await _setSetting(
          'register_can_sell_offline',
          (registerJson['canSellOffline'] == true) ? 'true' : 'false',
          now,
        );
        await _setSetting(
          'register_offline_expires_at',
          (registerJson['offlineAuthExpiresAt'] as String?) ?? '',
          now,
        );
        await _setSetting(
          'register_pending_revocation',
          registerJson['pendingRevocationAt'] != null ? 'true' : 'false',
          now,
        );
        await _setSetting(
          'register_revoked',
          registerJson['revokedAt'] != null ? 'true' : 'false',
          now,
        );

        // Met à jour les quotas hors ligne en préservant les ventes locales encore en pending
        for (final qRaw in quotasJson) {
          final q = qRaw as Map<String, dynamic>;
          final productId = q['productId'] as String;
          // Assure que le produit existe localement avant d'insérer la FK offline_quotas
          final prodExists = await (_db.select(
            _db.products,
          )..where((p) => p.id.equals(productId))).getSingleOrNull();
          if (prodExists == null) continue;

          final serverAllocated = q['allocatedScaled'] as int? ?? 0;
          final serverConsumed = q['consumedOfflineScaled'] as int? ?? 0;
          final localUnacked = pendingOfflineConsumed[productId] ?? 0;
          await _db
              .into(_db.offlineQuotas)
              .insertOnConflictUpdate(
                OfflineQuotasCompanion.insert(
                  productId: productId,
                  storeId: storeId,
                  allocatedScaled: Value(serverAllocated),
                  consumedScaled: Value(serverConsumed + localUnacked),
                  serverVersion: Value(q['version'] as int? ?? 1),
                  updatedAtUtc: now,
                ),
              );
          totalPulledQuotas++;
        }

        cursorVersion = cursorJson['version'] as int? ?? cursorVersion;
        cursorId = cursorJson['id'] as String? ?? '';
        await _setSetting('sync_cursor_version', '$cursorVersion', now);
        await _setSetting('sync_cursor_id', cursorId, now);
        await _setSetting('register_last_sync_at', now.toIso8601String(), now);
      });

      hasMore = cursorJson['hasMore'] == true;
    }

    return SyncCycleReport(
      online: true,
      pulledProducts: totalPulledProducts,
      pulledQuotas: totalPulledQuotas,
    );
  }

  /// Exécute un cycle complet automatique : envoi des opérations locales puis réception serveur.
  /// Sérialisé par un verrou mémoire pour éviter deux cycles concurrents.
  Future<SyncCycleReport> syncNow({int pageLimit = 100}) async {
    if (_syncInFlight) {
      return const SyncCycleReport(online: true, errorMessage: 'sync_in_progress');
    }
    _syncInFlight = true;
    try {
      final pushReport = await pushPendingOperations();
      if (!pushReport.online) return pushReport;
      final pullReport = await pullCatalogAndQuotas(pageLimit: pageLimit);
      return SyncCycleReport(
        online: pullReport.online,
        ackedCount: pushReport.ackedCount,
        conflictCount: pushReport.conflictCount,
        rejectedCount: pushReport.rejectedCount,
        pulledProducts: pullReport.pulledProducts,
        pulledQuotas: pullReport.pulledQuotas,
        errorMessage: pullReport.errorMessage ?? pushReport.errorMessage,
      );
    } finally {
      _syncInFlight = false;
    }
  }
}
