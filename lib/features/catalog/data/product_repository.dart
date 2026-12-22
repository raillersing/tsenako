import 'package:drift/drift.dart';

import '../../../core/id_utils.dart';
import '../../../core/money.dart';
import '../../../core/result.dart';
import '../../../core/time_utils.dart';
import '../../../database/app_database.dart';

/// Erreurs métier du repository des produits.
enum ProductError {
  nameTooShort,
  nameTooLong,
  internalCodeTooShort,
  internalCodeTooLong,
  internalCodeDuplicate,
  unitTooShort,
  unitTooLong,
  salePriceNegative,
  quantityScaleInvalid,
  minStockNegative,
  productNotFound,
  barcodeNotFound,
  barcodeDuplicate,
  categoryNotFound,
  databaseError,
}

/// Données d'entrée pour créer ou mettre à jour un produit.
class ProductInput {
  ProductInput({
    required this.name,
    required this.internalCode,
    required this.unit,
    required this.salePrice,
    this.categoryId,
    this.quantityScale = 1000,
    this.minStockScaled = 0,
    this.trackExpiry = false,
    this.imageUrl,
  });

  final String name;
  final String internalCode;
  final String unit;
  final Money salePrice;
  final String? categoryId;
  final int quantityScale;
  final int minStockScaled;
  final bool trackExpiry;
  final String? imageUrl;
}

/// Repository d'écriture unique pour les produits et leurs codes-barres.
class ProductRepository {
  ProductRepository(this._db);

  final AppDatabase _db;

  /// Retourne un produit par son identifiant, avec ses codes-barres actifs.
  Future<Product?> getById(String id) async {
    return (_db.select(
      _db.products,
    )..where((p) => p.id.equals(id))).getSingleOrNull();
  }

  /// Retourne les codes-barres actifs d'un produit.
  Future<List<ProductBarcode>> getBarcodes(String productId) async {
    return (_db.select(_db.productBarcodes)
          ..where((b) => b.productId.equals(productId) & b.active.equals(true))
          ..orderBy([(b) => OrderingTerm(expression: b.createdAtUtc)]))
        .get();
  }

  /// Recherche les produits actifs et non archivés par nom (insensible à la casse).
  Future<List<Product>> searchByName(String storeId, String query) async {
    final pattern = '%${query.trim().toLowerCase()}%';
    return (_db.select(_db.products)
          ..where(
            (p) =>
                p.storeId.equals(storeId) &
                p.archived.equals(false) &
                p.name.lower().like(pattern),
          )
          ..orderBy([(p) => OrderingTerm(expression: p.name)]))
        .get();
  }

  /// Recherche un produit par son code interne exact.
  Future<Product?> findByInternalCode(
    String storeId,
    String internalCode,
  ) async {
    return (_db.select(_db.products)..where(
          (p) =>
              p.storeId.equals(storeId) &
              p.internalCode.equals(internalCode.trim()) &
              p.archived.equals(false),
        ))
        .getSingleOrNull();
  }

  /// Recherche un produit par code-barre normalisé dans le magasin demandé.
  Future<Product?> findByBarcode(String storeId, String rawCode) async {
    final normalized = _normalizeBarcode(rawCode);
    final query = _db.select(_db.productBarcodes).join([
      innerJoin(
        _db.products,
        _db.products.id.equalsExp(_db.productBarcodes.productId),
      ),
    ])
      ..where(
        _db.productBarcodes.normalizedCode.equals(normalized) &
            _db.productBarcodes.active.equals(true) &
            _db.products.storeId.equals(storeId),
      )
      ..limit(1);
    final row = await query.getSingleOrNull();
    return row?.readTable(_db.products);
  }

  /// Liste les catégories actives d'un magasin.
  Future<List<Category>> listCategories(String storeId) async {
    return (_db.select(_db.categories)
          ..where((c) => c.storeId.equals(storeId) & c.active.equals(true))
          ..orderBy([(c) => OrderingTerm(expression: c.name)]))
        .get();
  }

  /// Liste les produits actifs et non archivés d'un magasin, optionnellement filtrés par catégorie.
  Future<List<Product>> listActive({
    required String storeId,
    String? categoryId,
  }) async {
    return (_db.select(_db.products)
          ..where((p) {
            final base = p.storeId.equals(storeId) & p.archived.equals(false);
            if (categoryId == null) return base;
            return base & p.categoryId.equals(categoryId);
          })
          ..orderBy([(p) => OrderingTerm(expression: p.name)]))
        .get();
  }

  /// Liste tous les produits d'un magasin, archivés en dernier.
  Future<List<Product>> listAll(String storeId) async {
    return (_db.select(_db.products)
          ..where((p) => p.storeId.equals(storeId))
          ..orderBy([
            (p) => OrderingTerm(expression: p.archived, mode: OrderingMode.asc),
            (p) => OrderingTerm(expression: p.name),
          ]))
        .get();
  }

  /// Crée un produit.
  Future<AppResult<Product, ProductError>> create({
    required String storeId,
    required ProductInput input,
  }) async {
    final validation = await _validate(storeId, input);
    if (validation != null) return Failure(validation);

    final now = TimeUtils.nowUtc();
    final id = IdUtils.newId();

    try {
      await _db.transaction(() async {
        await _db
            .into(_db.products)
            .insert(
              ProductsCompanion.insert(
                id: id,
                storeId: storeId,
                categoryId: input.categoryId == null
                    ? const Value.absent()
                    : Value(input.categoryId),
                internalCode: input.internalCode.trim(),
                name: input.name.trim(),
                unit: input.unit.trim(),
                quantityScale: Value(input.quantityScale),
                salePriceMinor: input.salePrice.minor,
                minStockScaled: Value(input.minStockScaled),
                trackExpiry: Value(input.trackExpiry),
                imageUrl: input.imageUrl == null ? const Value.absent() : Value(input.imageUrl),
                archived: const Value(false),
                createdAtUtc: now,
                updatedAtUtc: now,
              ),
            );
      });

      final created = await getById(id);
      if (created == null) {
        return const Failure(ProductError.databaseError);
      }
      return Success(created);
    } on Exception catch (_) {
      return const Failure(ProductError.databaseError);
    }
  }

  /// Met à jour un produit existant.
  Future<AppResult<Product, ProductError>> update({
    required String id,
    required String storeId,
    required ProductInput input,
  }) async {
    final existing = await (_db.select(
      _db.products,
    )..where((p) => p.id.equals(id) & p.storeId.equals(storeId))).getSingleOrNull();
    if (existing == null) {
      return const Failure(ProductError.productNotFound);
    }

    final validation = await _validate(storeId, input, excludeId: id);
    if (validation != null) return Failure(validation);

    try {
      await _db.transaction(() async {
        await (_db.update(
          _db.products,
        )..where((p) => p.id.equals(id) & p.storeId.equals(storeId))).write(
          ProductsCompanion(
            categoryId: input.categoryId == null
                ? const Value.absent()
                : Value(input.categoryId),
            internalCode: Value(input.internalCode.trim()),
            name: Value(input.name.trim()),
            unit: Value(input.unit.trim()),
            quantityScale: Value(input.quantityScale),
            salePriceMinor: Value(input.salePrice.minor),
            minStockScaled: Value(input.minStockScaled),
            trackExpiry: Value(input.trackExpiry),
            imageUrl: input.imageUrl == null ? const Value.absent() : Value(input.imageUrl),
            updatedAtUtc: Value(TimeUtils.nowUtc()),
          ),
        );
      });

      final updated = await getById(id);
      if (updated == null) {
        return const Failure(ProductError.databaseError);
      }
      return Success(updated);
    } on Exception catch (_) {
      return const Failure(ProductError.databaseError);
    }
  }

  /// Archive un produit (suppression logique).
  Future<AppResult<void, ProductError>> archive(String id) async {
    final existing = await getById(id);
    if (existing == null) {
      return const Failure(ProductError.productNotFound);
    }

    try {
      await _db.transaction(() async {
        await (_db.update(_db.products)..where((p) => p.id.equals(id))).write(
          const ProductsCompanion(archived: Value(true)),
        );
      });
      return const Success(null);
    } on Exception catch (_) {
      return const Failure(ProductError.databaseError);
    }
  }

  /// Désarchive un produit.
  Future<AppResult<void, ProductError>> unarchive(String id) async {
    final existing = await getById(id);
    if (existing == null) {
      return const Failure(ProductError.productNotFound);
    }

    try {
      await _db.transaction(() async {
        await (_db.update(_db.products)..where((p) => p.id.equals(id))).write(
          const ProductsCompanion(archived: Value(false)),
        );
      });
      return const Success(null);
    } on Exception catch (_) {
      return const Failure(ProductError.databaseError);
    }
  }

  /// Ajoute un code-barre à un produit.
  Future<AppResult<ProductBarcode, ProductError>> addBarcode({
    required String productId,
    required String rawCode,
  }) async {
    final normalized = _normalizeBarcode(rawCode);
    if (normalized.isEmpty) {
      return const Failure(ProductError.barcodeNotFound);
    }

    final product = await getById(productId);
    if (product == null) {
      return const Failure(ProductError.productNotFound);
    }

    final existing = await findByBarcode(product.storeId, rawCode);
    if (existing != null && existing.id != productId) {
      return const Failure(ProductError.barcodeDuplicate);
    }

    try {
      final now = TimeUtils.nowUtc();
      final id = IdUtils.newId();
      await _db
          .into(_db.productBarcodes)
          .insert(
            ProductBarcodesCompanion.insert(
              id: id,
              productId: productId,
              rawCode: rawCode.trim(),
              normalizedCode: normalized,
              active: const Value(true),
              createdAtUtc: now,
            ),
          );
      final created = await (_db.select(
        _db.productBarcodes,
      )..where((b) => b.id.equals(id))).getSingle();
      return Success(created);
    } on Exception catch (_) {
      return const Failure(ProductError.databaseError);
    }
  }

  /// Désactive un code-barre.
  Future<AppResult<void, ProductError>> deactivateBarcode(
    String barcodeId,
  ) async {
    final existing = await (_db.select(
      _db.productBarcodes,
    )..where((b) => b.id.equals(barcodeId))).getSingleOrNull();
    if (existing == null) {
      return const Failure(ProductError.barcodeNotFound);
    }

    try {
      await _db.transaction(() async {
        await (_db.update(_db.productBarcodes)
              ..where((b) => b.id.equals(barcodeId)))
            .write(const ProductBarcodesCompanion(active: Value(false)));
      });
      return const Success(null);
    } on Exception catch (_) {
      return const Failure(ProductError.databaseError);
    }
  }

  Future<ProductError?> _validate(
    String storeId,
    ProductInput input, {
    String? excludeId,
  }) async {
    final name = input.name.trim();
    if (name.isEmpty) return ProductError.nameTooShort;
    if (name.length > 150) return ProductError.nameTooLong;

    final code = input.internalCode.trim();
    if (code.isEmpty) return ProductError.internalCodeTooShort;
    if (code.length > 40) return ProductError.internalCodeTooLong;

    final unit = input.unit.trim();
    if (unit.isEmpty) return ProductError.unitTooShort;
    if (unit.length > 20) return ProductError.unitTooLong;

    if (input.salePrice.minor < 0) return ProductError.salePriceNegative;
    if (input.quantityScale <= 0) return ProductError.quantityScaleInvalid;
    if (input.minStockScaled < 0) return ProductError.minStockNegative;

    final existing = await _db
        .customSelect(
          'SELECT id FROM products '
          "WHERE store_id = ? AND internal_code = ? AND archived = 0",
          variables: [Variable<String>(storeId), Variable<String>(code)],
        )
        .get();

    final conflict = existing.any(
      (row) => excludeId == null || row.read<String>('id') != excludeId,
    );
    if (conflict) return ProductError.internalCodeDuplicate;

    if (input.categoryId != null) {
      final category =
          await (_db.select(_db.categories)..where(
                (c) =>
                    c.id.equals(input.categoryId!) &
                    c.storeId.equals(storeId) &
                    c.active.equals(true),
              ))
              .getSingleOrNull();
      if (category == null) return ProductError.categoryNotFound;
    }

    return null;
  }

  String _normalizeBarcode(String code) {
    return code.replaceAll(RegExp(r'\s+'), '').trim().toLowerCase();
  }
}
