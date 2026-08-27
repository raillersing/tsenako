import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';

import '../../../core/id_utils.dart';
import '../../../core/result.dart';
import '../../../core/time_utils.dart';
import '../../../database/app_database.dart';
import '../domain/onboarding_model.dart';

/// Erreurs métier du repository de configuration.
enum SettingsError {
  storeNameTooShort,
  pinTooShort,
  invalidExpiryThresholds,
  databaseError,
}

/// Repository de configuration : seul point d'écriture de la configuration
/// et des comptes initiaux. Toutes les écritures passent par des transactions.
class SettingsRepository {
  SettingsRepository(this._db);

  final AppDatabase _db;

  /// Ferme la connexion à la base de données.
  Future<void> close() async => _db.close();

  /// Récupère le magasin unique, s'il existe.
  Future<Store?> getStore() async {
    return _db.select(_db.stores).getSingleOrNull();
  }

  /// Renvoie l'objet `Store` existant ou null.
  Future<bool> hasStore() async => await getStore() != null;

  /// Récupère le propriétaire unique du magasin, s'il existe.
  Future<LocalUser?> getOwner() async {
    return (_db.select(_db.localUsers)
          ..where((u) => u.role.equals('owner'))
          ..limit(1))
        .getSingleOrNull();
  }

  /// Indique si le propriétaire a défini un PIN.
  Future<bool> hasPin() async {
    final owner = await getOwner();
    return owner?.pinHash != null && owner!.pinHash!.isNotEmpty;
  }

  /// Vérifie un PIN saisi contre le hachage du propriétaire.
  /// Renvoie `false` si aucun propriétaire ou aucun PIN n'existe.
  Future<bool> verifyPin(String pin) async {
    final owner = await getOwner();
    final hash = owner?.pinHash;
    if (hash == null || hash.isEmpty) return false;

    final parts = hash.split(':');
    if (parts.length != 2) return false;

    try {
      final saltBytes = base64Decode(parts[0]);
      final pinBytes = Uint8List.fromList(utf8.encode(pin));
      final combined = Uint8List(saltBytes.length + pinBytes.length);
      combined.setAll(0, saltBytes);
      combined.setAll(saltBytes.length, pinBytes);
      final digest = sha256.convert(combined);
      return digest.toString() == parts[1];
    } on Exception catch (_) {
      return false;
    }
  }

  /// Liste les comptes de trésorerie actifs.
  Future<List<CashAccount>> getCashAccounts() =>
      _db.select(_db.cashAccounts).get();

  /// Liste les fournisseurs d'un magasin.
  Future<List<Supplier>> listSuppliers(String storeId) async {
    return (_db.select(_db.suppliers)
          ..where((s) => s.storeId.equals(storeId))
          ..orderBy([(s) => OrderingTerm(expression: s.name)]))
        .get();
  }

  /// Retourne les seuils de péremption stockés, ou les valeurs par défaut.
  Future<List<int>> getExpiryThresholds() async {
    final row = await (_db.select(
      _db.appSettings,
    )..where((s) => s.key.equals('expiry_thresholds'))).getSingleOrNull();
    if (row == null) return const [3, 7, 14, 30];
    final list = jsonDecode(row.value) as List;
    return list.cast<int>();
  }

  /// Termine l'onboarding en créant dans une transaction atomique :
  /// - le magasin
  /// - les paramètres de base
  /// - l'utilisateur propriétaire (sans PIN ou avec PIN haché)
  /// - les comptes de trésorerie par défaut
  /// - optionnellement le jeu de démonstration
  Future<AppResult<void, SettingsError>> completeOnboarding(
    OnboardingInput input,
  ) async {
    final validation = _validate(input);
    if (validation != null) return Failure(validation);

    final now = TimeUtils.nowUtc();
    final storeId = IdUtils.newId();
    final ownerId = IdUtils.newId();
    final operationId = IdUtils.newOperationId();
    final timezone = input.timezone ?? 'UTC';
    final fiscalYearStart =
        input.fiscalYearStart ?? DateTime(now.year, now.month, 1);

    try {
      await _db.transaction(() async {
        await _db
            .into(_db.stores)
            .insert(
              StoresCompanion.insert(
                id: storeId,
                name: input.storeName,
                currencyCode: Value(input.currencyCode),
                locale: Value(input.locale),
                timezone: Value(timezone),
                firstDayOfWeek: Value(input.firstDayOfWeek),
                fiscalYearStart: Value(fiscalYearStart),
                expiryThresholdsJson: Value(jsonEncode(input.expiryThresholds)),
                createdAtUtc: now,
                updatedAtUtc: now,
              ),
            );

        await _db
            .into(_db.localUsers)
            .insert(
              LocalUsersCompanion.insert(
                id: ownerId,
                storeId: storeId,
                displayName: 'Propriétaire',
                role: 'owner',
                pinHash: input.ownerPin == null
                    ? const Value.absent()
                    : Value(_hashPin(input.ownerPin!)),
                active: const Value(true),
                createdAtUtc: now,
                updatedAtUtc: now,
              ),
            );

        await _setSettings([
          ('onboarding_complete', 'true', now),
          ('currency_code', input.currencyCode, now),
          ('locale', input.locale, now),
          ('timezone', timezone, now),
          ('first_day_of_week', input.firstDayOfWeek, now),
          ('fiscal_year_start', fiscalYearStart.toIso8601String(), now),
          ('expiry_thresholds', jsonEncode(input.expiryThresholds), now),
          ('owner_id', ownerId, now),
        ]);

        for (final account in input.cashAccounts) {
          await _db
              .into(_db.cashAccounts)
              .insert(
                CashAccountsCompanion.insert(
                  id: IdUtils.newId(),
                  storeId: storeId,
                  name: account.$1,
                  accountType: account.$2,
                  openingBalanceMinor: const Value(0),
                  active: const Value(true),
                  createdAtUtc: now,
                ),
              );
        }

        await _db
            .into(_db.auditEvents)
            .insert(
              AuditEventsCompanion.insert(
                id: IdUtils.newId(),
                storeId: storeId,
                userId: Value(ownerId),
                operationId: operationId,
                action: 'onboarding_complete',
                entityType: 'store',
                entityId: Value(storeId),
                detailsJson: Value(input.toJsonString()),
                createdAtUtc: now,
              ),
            );

        if (input.loadDemo) {
          await _insertDemoData(storeId, ownerId, operationId, now);
        }
      });
      return const Success(null);
    } on Exception catch (_) {
      return const Failure(SettingsError.databaseError);
    }
  }

  /// Enregistre ou met à jour une valeur de paramètre.
  Future<void> setValue(String key, String value) async {
    final now = TimeUtils.nowUtc();
    await _db
        .into(_db.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(
            key: key,
            value: value,
            updatedAtUtc: now,
          ),
        );
  }

  /// Récupère une valeur de paramètre.
  Future<String?> getValue(String key) async {
    final row = await (_db.select(
      _db.appSettings,
    )..where((s) => s.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  SettingsError? _validate(OnboardingInput input) {
    if (input.storeName.trim().isEmpty || input.storeName.trim().length > 120) {
      return SettingsError.storeNameTooShort;
    }
    if (input.ownerPin != null && input.ownerPin!.length < 4) {
      return SettingsError.pinTooShort;
    }
    if (input.expiryThresholds.length < 2 ||
        input.expiryThresholds.any((t) => t <= 0)) {
      return SettingsError.invalidExpiryThresholds;
    }
    return null;
  }

  Future<void> _setSettings(List<(String, String, DateTime)> values) async {
    await _db.batch((b) {
      b.insertAllOnConflictUpdate(
        _db.appSettings,
        values
            .map(
              (v) => AppSettingsCompanion.insert(
                key: v.$1,
                value: v.$2,
                updatedAtUtc: v.$3,
              ),
            )
            .toList(),
      );
    });
  }

  /// Hachage du PIN avec sel unique.
  /// Le sel est stocké dans la valeur hachée (format SHA-256(salt + pin)).
  String _hashPin(String pin) {
    final saltBytes = Uint8List.fromList(
      List<int>.generate(16, (_) => IdUtils.newId().hashCode % 256),
    );
    final pinBytes = Uint8List.fromList(utf8.encode(pin));
    final combined = Uint8List(saltBytes.length + pinBytes.length);
    combined.setAll(0, saltBytes);
    combined.setAll(saltBytes.length, pinBytes);
    final hash = sha256.convert(combined);
    return '${base64Encode(saltBytes)}:${hash.toString()}';
  }

  /// Insère un jeu de démonstration clairement identifié.
  Future<void> _insertDemoData(
    String storeId,
    String ownerId,
    String operationId,
    DateTime now,
  ) async {
    final demoCategoryId = IdUtils.newId();
    await _db
        .into(_db.categories)
        .insert(
          CategoriesCompanion.insert(
            id: demoCategoryId,
            storeId: storeId,
            name: 'Démonstration',
            active: const Value(true),
            createdAtUtc: now,
          ),
        );

    final productId = IdUtils.newId();
    await _db
        .into(_db.products)
        .insert(
          ProductsCompanion.insert(
            id: productId,
            storeId: storeId,
            categoryId: Value(demoCategoryId),
            internalCode: 'DEMO-001',
            name: 'Produit démo (Riz 1kg)',
            unit: 'kg',
            quantityScale: const Value(1000),
            salePriceMinor: 4500,
            minStockScaled: const Value(5000),
            trackExpiry: const Value(true),
            archived: const Value(false),
            createdAtUtc: now,
            updatedAtUtc: now,
          ),
        );

    final barcodeId = IdUtils.newId();
    await _db
        .into(_db.productBarcodes)
        .insert(
          ProductBarcodesCompanion.insert(
            id: barcodeId,
            productId: productId,
            rawCode: '1234567890123',
            normalizedCode: '1234567890123',
            active: const Value(true),
            createdAtUtc: now,
          ),
        );

    final supplierId = IdUtils.newId();
    await _db
        .into(_db.suppliers)
        .insert(
          SuppliersCompanion.insert(
            id: supplierId,
            storeId: storeId,
            name: 'Fournisseur démo',
            active: const Value(true),
            createdAtUtc: now,
          ),
        );

    final receiptId = IdUtils.newId();
    await _db
        .into(_db.stockReceipts)
        .insert(
          StockReceiptsCompanion.insert(
            id: receiptId,
            storeId: storeId,
            supplierId: Value(supplierId),
            documentNumber: 'REC-DEMO-001',
            operationId: operationId,
            receiptDate: now,
            createdAtUtc: now,
          ),
        );

    final batch1Id = IdUtils.newId();
    final batch2Id = IdUtils.newId();
    final expiry1 = now.add(const Duration(days: 30));
    final expiry2 = now.add(const Duration(days: 60));

    for (final entry in [
      (batch1Id, 20000, expiry1),
      (batch2Id, 15000, expiry2),
    ]) {
      await _db
          .into(_db.stockBatches)
          .insert(
            StockBatchesCompanion.insert(
              id: entry.$1,
              productId: productId,
              lotNumber: Value('LOT-${entry.$1.substring(0, 6)}'),
              expiryDate: Value(entry.$3),
              receivedDate: now,
              unitCostMinor: const Value(3500),
              supplierId: Value(supplierId),
              createdAtUtc: now,
            ),
          );
      await _db
          .into(_db.stockMovements)
          .insert(
            StockMovementsCompanion.insert(
              id: IdUtils.newId(),
              storeId: storeId,
              productId: productId,
              batchId: Value(entry.$1),
              movementType: 'receipt_in',
              quantitySignedScaled: entry.$2,
              unitCostMinor: const Value(3500),
              operationId: operationId,
              sourceId: Value(receiptId),
              movementDate: now,
              createdAtUtc: now,
            ),
          );
    }

    await _db.batch((b) {
      b.insertAll(_db.stockReceiptLines, [
        StockReceiptLinesCompanion.insert(
          id: IdUtils.newId(),
          receiptId: receiptId,
          productId: productId,
          batchId: batch1Id,
          quantityReceivedScaled: 20000,
          unitCostMinor: const Value(3500),
          createdAtUtc: now,
        ),
        StockReceiptLinesCompanion.insert(
          id: IdUtils.newId(),
          receiptId: receiptId,
          productId: productId,
          batchId: batch2Id,
          quantityReceivedScaled: 15000,
          unitCostMinor: const Value(3500),
          createdAtUtc: now,
        ),
      ]);
    });

    await _db
        .into(_db.auditEvents)
        .insert(
          AuditEventsCompanion.insert(
            id: IdUtils.newId(),
            storeId: storeId,
            userId: Value(ownerId),
            operationId: operationId,
            action: 'demo_data_loaded',
            entityType: 'store',
            entityId: Value(storeId),
            createdAtUtc: now,
          ),
        );
  }
}
