import '../../../core/money.dart';
import '../../../core/quantity.dart';
import '../../../core/time_utils.dart';
import '../../../database/app_database.dart';
import '../../catalog/data/category_repository.dart';
import '../../catalog/data/product_repository.dart';
import '../../receiving/data/stock_receipt_repository.dart';
import '../../receiving/domain/receiving_model.dart';
import 'excel_inventory_parser.dart';

/// Résultat d'un import d'inventaire.
class InventoryImportResult {
  const InventoryImportResult({
    required this.productsCreated,
    required this.categoriesCreated,
    required this.stockLinesCreated,
    required this.skipped,
  });

  final int productsCreated;
  final int categoriesCreated;
  final int stockLinesCreated;

  /// Lignes invalides ou produits déjà existants, non importés.
  final List<String> skipped;
}

enum InventoryImportError { storeMissing, nothingToImport, databaseError }

/// Import d'un inventaire Excel : crée les produits manquants, les
/// catégories citées, et une réception de stock initiale pour les
/// quantités positives (pour que l'app démarre avec le vrai stock).
class InventoryImportService {
  InventoryImportService(AppDatabase db)
    : _productRepository = ProductRepository(db),
      _categoryRepository = CategoryRepository(db),
      _receiptRepository = StockReceiptRepository(db);

  final ProductRepository _productRepository;
  final CategoryRepository _categoryRepository;
  final StockReceiptRepository _receiptRepository;

  Future<InventoryImportResult> import({
    required String storeId,
    required List<InventoryRow> rows,
  }) async {
    final validRows = rows.where((r) => r.isValid).toList();
    final skipped = <String>[
      for (final row in rows.where((r) => !r.isValid))
        'Ligne ${row.lineNumber} : ${row.error}',
    ];

    // Produits déjà en catalogue (par code interne puis par nom) :
    // on ne duplique pas, on saute avec un message clair.
    final existingProducts = await _productRepository.listAll(storeId);
    final existingByCode = {
      for (final p in existingProducts) p.internalCode.trim().toLowerCase(): p,
    };
    final existingByName = {
      for (final p in existingProducts) p.name.trim().toLowerCase(): p,
    };

    final now = TimeUtils.nowUtc();
    final receiptLines = <ReceivingLineInput>[];
    var categoriesCreated = 0;
    var productsCreated = 0;

    // Catégories existantes : on réutilise, on ne crée qu'au besoin.
    final categoriesByName = {
      for (final c in await _categoryRepository.listAll(storeId))
        c.name.trim().toLowerCase(): c,
    };

    for (final row in validRows) {
      final name = row.name.trim();
      if (existingByName.containsKey(name.toLowerCase())) {
        skipped.add('Ligne ${row.lineNumber} : « $name » existe déjà.');
        continue;
      }

      Category? category;
      final categoryKey = (row.categoryName ?? '').trim().toLowerCase();
      if (categoryKey.isNotEmpty) {
        category = categoriesByName[categoryKey];
        if (category == null) {
          final result = await _categoryRepository.create(
            storeId: storeId,
            name: (row.categoryName ?? '').trim(),
          );
          result.when(
            success: (created) {
              categoriesByName[categoryKey] = created;
              category = created;
              categoriesCreated++;
            },
            failure: (_) {},
          );
          if (category == null) {
            skipped.add(
              'Ligne ${row.lineNumber} : catégorie « ${row.categoryName} » '
              'introuvable, produit importé sans catégorie.',
            );
          }
        }
      }

      final code = row.code.trim().isNotEmpty
          ? row.code.trim()
          : _autoCode(name, existingByCode.keys.toSet());
      // Un code demandé qui existe déjà : on le rend unique plutôt que
      // d'écraser un autre produit.
      var uniqueCode = code;
      var suffix = 1;
      while (existingByCode.containsKey(uniqueCode.toLowerCase())) {
        uniqueCode = '$code-${suffix++}';
      }

      final created = await _productRepository.create(
        storeId: storeId,
        input: ProductInput(
          name: name,
          internalCode: uniqueCode,
          unit: row.unit.trim().isEmpty ? 'pc' : row.unit.trim(),
          salePrice: Money.fromMinor(row.salePriceMinor)!,
          categoryId: category?.id,
          quantityScale: row.quantityScale,
          minStockScaled: row.minStockScaled,
          // Une date de péremption dans le fichier active le suivi des
          // alertes DLC pour ce produit.
          trackExpiry: row.expiryDate != null,
        ),
      );

      Product? product;
      created.when(success: (p) => product = p, failure: (_) {});
      if (product == null) {
        skipped.add('Ligne ${row.lineNumber} : « $name » non enregistré.');
        continue;
      }

      // Rattache les codes-barres du fichier : le scan en réception ou en
      // caisse retrouvera le produit par ce code.
      for (final rawCode in row.barcodes) {
        final added = await _productRepository.addBarcode(
          productId: product!.id,
          rawCode: rawCode,
        );
        added.when(
          success: (_) {},
          failure: (error) => skipped.add(
            'Ligne ${row.lineNumber} : code-barres $rawCode non rattaché '
            '(${error == ProductError.barcodeDuplicate
                ? 'déjà utilisé par un autre produit'
                : 'code refusé'}).',
          ),
        );
      }

      existingByCode[uniqueCode.toLowerCase()] = product!;
      existingByName[name.toLowerCase()] = product!;
      productsCreated++;

      if (row.hasInitialStock) {
        final quantity = Quantity.fromDisplay(
          value: row.quantity,
          scale: row.quantityScale,
        );
        if (quantity != null) {
          receiptLines.add(
            ReceivingLineInput(
              product: product!,
              quantity: quantity,
              unitCost: Money.fromMinor(row.costPriceMinor ?? 0)!,
              expiryDate: row.expiryDate,
            ),
          );
        }
      }
    }

    // Réception initiale unique : les quantités entrent comme lots FEFO.
    if (receiptLines.isNotEmpty) {
      final result = await _receiptRepository.createReceipt(
        ReceivingInput(
          storeId: storeId,
          documentNumber: 'IMPORT-${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}',
          receiptDate: DateTime(now.year, now.month, now.day),
          lines: receiptLines,
        ),
      );
      result.when(
        success: (_) {},
        failure: (error) => skipped.add(
          'Stock initial non enregistré '
          '(${error == StockReceiptError.databaseError ? 'erreur base de données' : 'erreur $error'}).',
        ),
      );
    }

    return InventoryImportResult(
      productsCreated: productsCreated,
      categoriesCreated: categoriesCreated,
      stockLinesCreated: receiptLines.length,
      skipped: skipped,
    );
  }

  /// Code interne automatique quand la colonne Code est vide :
  /// initiales du nom + compteur, unique dans le magasin.
  String _autoCode(String name, Set<String> taken) {
    final base = name
        .replaceAll(RegExp(r'[^a-zA-Z0-9 ]'), '')
        .trim()
        .split(RegExp(r'\s+'))
        .map((word) => word.isEmpty ? '' : word[0].toUpperCase())
        .join();
    final prefix = base.isEmpty ? 'P' : base;
    var code = prefix;
    var suffix = 1;
    final lowerTaken = taken.map((c) => c.toLowerCase()).toSet();
    while (lowerTaken.contains(code.toLowerCase())) {
      code = '$prefix${suffix++}';
    }
    return code;
  }
}