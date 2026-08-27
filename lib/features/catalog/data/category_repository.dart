import 'package:drift/drift.dart';

import '../../../core/id_utils.dart';
import '../../../core/result.dart';
import '../../../core/time_utils.dart';
import '../../../database/app_database.dart';

/// Erreurs métier du repository des catégories.
enum CategoryError {
  nameTooShort,
  nameTooLong,
  duplicateName,
  notFound,
  databaseError,
}

/// Repository d'écriture unique pour les catégories de produits.
///
/// Règles métiers appliquées :
/// - le nom est obligatoire et ne dépasse pas 80 caractères
/// - deux catégories actives du même magasin ne peuvent pas avoir le même nom
///   (insensible à la casse, après trim)
/// - la suppression est logique (`active = false`)
/// - toutes les écritures passent par une transaction.
class CategoryRepository {
  CategoryRepository(this._db);

  final AppDatabase _db;

  /// Toutes les catégories du magasin, actives d'abord, puis par nom.
  Future<List<Category>> listActive(String storeId) async {
    return (_db.select(_db.categories)
          ..where((c) => c.storeId.equals(storeId) & c.active.equals(true))
          ..orderBy([(c) => OrderingTerm(expression: c.name)]))
        .get();
  }

  /// Toutes les catégories du magasin, actives et inactives.
  Future<List<Category>> listAll(String storeId) async {
    return (_db.select(_db.categories)
          ..where((c) => c.storeId.equals(storeId))
          ..orderBy([
            (c) => OrderingTerm(expression: c.active, mode: OrderingMode.desc),
            (c) => OrderingTerm(expression: c.name),
          ]))
        .get();
  }

  /// Retourne une catégorie par son identifiant.
  Future<Category?> getById(String id) async {
    return (_db.select(
      _db.categories,
    )..where((c) => c.id.equals(id))).getSingleOrNull();
  }

  /// Crée une catégorie.
  Future<AppResult<Category, CategoryError>> create({
    required String storeId,
    required String name,
    String? colorHex,
  }) async {
    final normalized = _normalize(name);
    final validation = await _validateName(storeId, normalized);
    if (validation != null) return Failure(validation);

    final now = TimeUtils.nowUtc();
    final id = IdUtils.newId();
    final companion = CategoriesCompanion.insert(
      id: id,
      storeId: storeId,
      name: name.trim(),
      colorHex: colorHex == null ? const Value.absent() : Value(colorHex),
      active: const Value(true),
      createdAtUtc: now,
    );

    try {
      await _db.transaction(() async {
        await _db.into(_db.categories).insert(companion);
      });
      final created = await getById(id);
      if (created == null) {
        return const Failure(CategoryError.databaseError);
      }
      return Success(created);
    } on Exception catch (_) {
      return const Failure(CategoryError.databaseError);
    }
  }

  /// Met à jour une catégorie existante.
  Future<AppResult<Category, CategoryError>> update({
    required String id,
    required String storeId,
    required String name,
    String? colorHex,
  }) async {
    final existing = await getById(id);
    if (existing == null) {
      return const Failure(CategoryError.notFound);
    }

    final normalized = _normalize(name);
    final validation = await _validateName(storeId, normalized, excludeId: id);
    if (validation != null) return Failure(validation);

    try {
      await _db.transaction(() async {
        await (_db.update(_db.categories)..where((c) => c.id.equals(id))).write(
          CategoriesCompanion(
            name: Value(name.trim()),
            colorHex: colorHex == null ? const Value.absent() : Value(colorHex),
          ),
        );
      });
      final updated = await getById(id);
      if (updated == null) {
        return const Failure(CategoryError.databaseError);
      }
      return Success(updated);
    } on Exception catch (_) {
      return const Failure(CategoryError.databaseError);
    }
  }

  /// Désactive une catégorie (suppression logique).
  Future<AppResult<void, CategoryError>> deactivate(String id) async {
    final existing = await getById(id);
    if (existing == null) {
      return const Failure(CategoryError.notFound);
    }

    try {
      await _db.transaction(() async {
        await (_db.update(_db.categories)..where((c) => c.id.equals(id))).write(
          const CategoriesCompanion(active: Value(false)),
        );
      });
      return const Success(null);
    } on Exception catch (_) {
      return const Failure(CategoryError.databaseError);
    }
  }

  /// Réactive une catégorie désactivée.
  Future<AppResult<void, CategoryError>> reactivate(String id) async {
    final existing = await getById(id);
    if (existing == null) {
      return const Failure(CategoryError.notFound);
    }

    try {
      await _db.transaction(() async {
        await (_db.update(_db.categories)..where((c) => c.id.equals(id))).write(
          const CategoriesCompanion(active: Value(true)),
        );
      });
      return const Success(null);
    } on Exception catch (_) {
      return const Failure(CategoryError.databaseError);
    }
  }

  String _normalize(String name) => name.trim().toLowerCase();

  Future<CategoryError?> _validateName(
    String storeId,
    String normalized, {
    String? excludeId,
  }) async {
    if (normalized.isEmpty) return CategoryError.nameTooShort;
    if (normalized.length > 80) return CategoryError.nameTooLong;

    final existing = await _db
        .customSelect(
          'SELECT id FROM categories '
          "WHERE store_id = ? AND active = 1 AND LOWER(TRIM(name)) = ?",
          variables: [Variable<String>(storeId), Variable<String>(normalized)],
        )
        .get();

    final conflict = existing.any(
      (row) => excludeId == null || row.read<String>('id') != excludeId,
    );
    if (conflict) return CategoryError.duplicateName;

    return null;
  }
}
