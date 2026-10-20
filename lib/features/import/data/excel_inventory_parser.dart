import 'dart:convert';

import 'package:excel/excel.dart';

import '../../catalog/data/barcode_utils.dart';

/// Résultat du parsing d'un classeur d'inventaire.
class InventoryParseResult {
  const InventoryParseResult({required this.rows, required this.sheetName});

  /// Lignes de données (en-tête exclu), y compris les lignes en erreur.
  final List<InventoryRow> rows;
  final String sheetName;

  int get validCount => rows.where((r) => r.isValid).length;
  int get errorCount => rows.length - validCount;
  bool get isEmpty => rows.isEmpty;
  bool get isNotEmpty => rows.isNotEmpty;
}

/// Une ligne du fichier, brute puis validée.
/// Le fichier peut contenir des lignes invalides : on les montre à
/// l'utilisateur avec leur message plutôt que d'avorter tout l'import.
class InventoryRow {
  const InventoryRow({
    required this.lineNumber,
    required this.name,
    required this.code,
    required this.categoryName,
    required this.unit,
    required this.salePriceMinor,
    required this.costPriceMinor,
    required this.quantity,
    required this.minStockScaled,
    required this.expiryDate,
    this.barcodes = const [],
    this.error,
  });

  /// Numéro de ligne dans la feuille Excel (1-based, en-tête inclus).
  final int lineNumber;
  final String name;
  final String code;
  final String? categoryName;
  final String unit;
  final int salePriceMinor;
  final int? costPriceMinor;
  final double quantity;
  final int minStockScaled;

  /// Date de péremption (colonne facultative), null si absente ou vide.
  final DateTime? expiryDate;

  /// Codes-barres (colonne facultative) : EAN/UPC valides, rattachés au
  /// produit créé pour que le scan en réception/caisse le retrouve.
  final List<String> barcodes;
  final String? error;

  bool get isValid => error == null;
  bool get hasInitialStock => quantity > 0;

  /// kg et L se vendent au poids/volume : 1000 unités internes par unité.
  int get quantityScale =>
      (unit.trim().toLowerCase() == 'kg' || unit.trim().toLowerCase() == 'l')
      ? 1000
      : 1;

  InventoryRow withError(String message) => InventoryRow(
    lineNumber: lineNumber,
    name: name,
    code: code,
    categoryName: categoryName,
    unit: unit,
    salePriceMinor: salePriceMinor,
    costPriceMinor: costPriceMinor,
    quantity: quantity,
    minStockScaled: minStockScaled,
    expiryDate: expiryDate,
    barcodes: barcodes,
    error: message,
  );
}

/// Parseur de fichier Excel d'inventaire.
///
/// Format attendu (en-têtes souples, ordre libre, colonnes superflues
/// ignorées) : Nom | Code | Catégorie | Unité | Prix de vente |
/// Prix d'achat | Quantité | Stock minimum. Seuls Nom et Prix de vente
/// sont obligatoires.
InventoryParseResult parseInventoryWorkbook(List<int> bytes) {
  final Excel excel;
  try {
    excel = Excel.decodeBytes(bytes);
  } on Object {
    // Fichier non-xlsx ou corrompu : laissé à l'écran pour un message clair.
    return const InventoryParseResult(rows: [], sheetName: '');
  }

  // Feuille de données : la première qui contient au moins une ligne
  // non vide (le classeur peut garder la feuille « Sheet1 » par défaut).
  Sheet? sheet;
  String sheetName = '';
  for (final entry in excel.tables.entries) {
    if (entry.value.rows.any((row) => row.any((c) => _cellText(c) != ''))) {
      sheet = entry.value;
      sheetName = entry.key;
      break;
    }
  }
  if (sheet == null) {
    return const InventoryParseResult(rows: [], sheetName: '');
  }

  final rows = sheet.rows;
  if (rows.isEmpty) {
    return InventoryParseResult(rows: const [], sheetName: sheetName);
  }

  // La ligne d'en-tête est la première ligne non vide.
  var headerIndex = -1;
  for (var i = 0; i < rows.length; i++) {
    if (rows[i].any((c) => _cellText(c) != '')) {
      headerIndex = i;
      break;
    }
  }
  if (headerIndex < 0 || headerIndex >= rows.length - 1) {
    // En-tête seule, ou en-tête introuvable : aucune donnée.
    return InventoryParseResult(rows: const [], sheetName: sheetName);
  }

  final columns = _mapColumns(rows[headerIndex]);

  final parsed = <InventoryRow>[];
  final seenNames = <String>{};
  for (var i = headerIndex + 1; i < rows.length; i++) {
    final cells = rows[i];
    final row = _parseRow(
      lineNumber: i + 1,
      cells: cells,
      columns: columns,
    );
    if (row == null) continue; // ligne vide
    // Doublon dans le fichier même : on le signale, pas d'écrasement.
    final key = row.name.trim().toLowerCase();
    if (row.name.trim().isNotEmpty && !seenNames.add(key)) {
      parsed.add(row.withError('Doublon : « ${row.name.trim()} » apparaît déjà.'));
      continue;
    }
    parsed.add(row);
  }

  return InventoryParseResult(rows: parsed, sheetName: sheetName);
}

/// Index de colonnes d'après les en-têtes reconnus (synonymes français
/// et anglais, accents et casse ignorés).
List<int?> _mapColumns(List<Data?> headerCells) {
  String squash(String raw) => _normalizeHeader(raw).replaceAll(' ', '');
  final labels = headerCells.map(_cellText).map(squash).toList();
  int? find(List<String> synonyms) {
    for (final synonym in synonyms) {
      final index = labels.indexOf(squash(synonym));
      if (index >= 0) return index;
    }
    return null;
  }

  return [
    find(['nom', 'produit', 'designation', 'article', 'name']),
    find(['code', 'reference', 'ref']),
    find(['categorie', 'category', 'famille', 'rayon']),
    find(['unite', 'unit', 'unite de vente', 'mesure']),
    find([
      'prix de vente',
      'prix vente',
      'pv',
      'sale price',
      'prix de vente ar',
      'prix unitaire de vente',
    ]),
    find(["prix d'achat", 'prix achat', 'prix d achat', 'pa', 'cout', 'cout achat', 'cost']),
    find(['quantite', 'quantity', 'qte', 'stock', 'stock actuel', 'stock initial', 'qty']),
    find(['stock minimum', 'stock min', 'seuil', 'minimum', 'min']),
    find([
      'date de peremption',
      'peremption',
      'dlc',
      'dlu',
      'dluo',
      'ddm',
      'expiration',
      'expiry',
      'date d expiration',
      'date peremption',
    ]),
    find([
      'code barre',
      'codebarre',
      'codebarres',
      'codes barres',
      'codesbarres',
      'barcode',
      'ean',
      'gencod',
      'code ean',
      'code a barres',
    ]),
  ];
}

/// Ligne en erreur : mêmes champs, mais marquée invalide.
InventoryRow _errorRow({
  required int lineNumber,
  required String name,
  required String code,
  required String categoryName,
  required String unit,
  required int salePriceMinor,
  required int? costPriceMinor,
  required double quantity,
  required int minStockScaled,
  required List<String> barcodes,
  required String error,
}) {
  return InventoryRow(
    lineNumber: lineNumber,
    name: name,
    code: code,
    categoryName: categoryName.isEmpty ? null : categoryName,
    unit: unit,
    salePriceMinor: salePriceMinor,
    costPriceMinor: costPriceMinor,
    quantity: quantity,
    minStockScaled: minStockScaled,
    expiryDate: null,
    barcodes: barcodes,
    error: error,
  );
}

InventoryRow? _parseRow({
  required int lineNumber,
  required List<Data?> cells,
  required List<int?> columns,
}) {
  String cellText(int? index) =>
      index == null || index >= cells.length ? '' : _cellText(cells[index]);

  final name = cellText(columns[0]).trim();
  final code = cellText(columns[1]).trim();
  final categoryName = cellText(columns[2]).trim();
  final unit = cellText(columns[3]).trim();
  final salePriceRaw = cellText(columns[4]);
  final costPriceRaw = cellText(columns[5]);
  final quantityRaw = cellText(columns[6]);
  final minStockRaw = cellText(columns[7]);
  final expiryRaw = cellText(columns[8]);
  final barcodeRaw = cellText(columns[9]);

  final nameEmpty = name.isEmpty;
  final salePriceEmpty = salePriceRaw.trim().isEmpty;
  final everythingElseEmpty =
      code.isEmpty &&
      categoryName.isEmpty &&
      unit.isEmpty &&
      salePriceRaw.trim().isEmpty &&
      costPriceRaw.trim().isEmpty &&
      quantityRaw.trim().isEmpty &&
      minStockRaw.trim().isEmpty &&
      expiryRaw.trim().isEmpty &&
      barcodeRaw.trim().isEmpty;

  if (nameEmpty && everythingElseEmpty) return null; // ligne vide

  if (nameEmpty) {
    return InventoryRow(
      lineNumber: lineNumber,
      name: '',
      code: code,
      categoryName: categoryName.isEmpty ? null : categoryName,
      unit: unit,
      salePriceMinor: 0,
      costPriceMinor: null,
      quantity: 0,
      minStockScaled: 0,
      expiryDate: null,
      error: 'Nom du produit manquant.',
    );
  }

  final salePrice = salePriceEmpty ? null : _parseAmount(salePriceRaw)?.round();
  if (salePrice == null) {
    return InventoryRow(
      lineNumber: lineNumber,
      name: name,
      code: code,
      categoryName: categoryName.isEmpty ? null : categoryName,
      unit: unit,
      salePriceMinor: 0,
      costPriceMinor: null,
      quantity: 0,
      minStockScaled: 0,
      expiryDate: null,
      error: 'Prix de vente invalide : « $salePriceRaw ».',
    );
  }

  final costPrice = costPriceRaw.trim().isEmpty
      ? null
      : _parseAmount(costPriceRaw)?.round();
  if (costPriceRaw.trim().isNotEmpty && costPrice == null) {
    return InventoryRow(
      lineNumber: lineNumber,
      name: name,
      code: code,
      categoryName: categoryName.isEmpty ? null : categoryName,
      unit: unit,
      salePriceMinor: salePrice,
      costPriceMinor: null,
      quantity: 0,
      minStockScaled: 0,
      expiryDate: null,
      error: "Prix d'achat invalide : « $costPriceRaw ».",
    );
  }

  final quantity = quantityRaw.trim().isEmpty
      ? 0.0
      : _parseAmount(quantityRaw)?.toDouble();
  if (quantity == null) {
    return InventoryRow(
      lineNumber: lineNumber,
      name: name,
      code: code,
      categoryName: categoryName.isEmpty ? null : categoryName,
      unit: unit,
      salePriceMinor: salePrice,
      costPriceMinor: costPrice,
      quantity: 0,
      minStockScaled: 0,
      expiryDate: null,
      error: 'Quantité invalide : « $quantityRaw ».',
    );
  }

  final minStock = minStockRaw.trim().isEmpty
      ? 0
      : _parseAmount(minStockRaw)?.round();
  if (minStockRaw.trim().isNotEmpty && minStock == null) {
    return InventoryRow(
      lineNumber: lineNumber,
      name: name,
      code: code,
      categoryName: categoryName.isEmpty ? null : categoryName,
      unit: unit,
      salePriceMinor: salePrice,
      costPriceMinor: costPrice,
      quantity: quantity,
      minStockScaled: 0,
      expiryDate: null,
      error: 'Stock minimum invalide : « $minStockRaw ».',
    );
  }

  // Codes-barres : scindés sur / ou ; puis validés. Un code non standard
  // ne pourrait jamais être retrouvé au scan (l'écran de scan ne lit que
  // des EAN/UPC valides) : on le signale plutôt que de l'attacher en vain.
  final barcodes = barcodeRaw
      .split(RegExp(r'[/;]'))
      .map((c) => c.trim())
      .where((c) => c.isNotEmpty)
      .toList();
  final invalidBarcode = barcodes
      .where((c) => !BarcodeUtils.isValidStandardBarcode(c))
      .toList();
  if (invalidBarcode.isNotEmpty) {
    return _errorRow(
      lineNumber: lineNumber,
      name: name,
      code: code,
      categoryName: categoryName,
      unit: unit,
      salePriceMinor: salePrice,
      costPriceMinor: costPrice,
      quantity: quantity,
      minStockScaled: minStock ?? 0,
      barcodes: barcodes,
      error:
          'Code-barres invalide : « ${invalidBarcode.join(', ')} ». '
          'Seuls les codes EAN/UPC valides sont acceptés.',
    );
  }

  final expiryDate = expiryRaw.trim().isEmpty
      ? null
      : _parseFlexibleDate(expiryRaw);
  if (expiryRaw.trim().isNotEmpty && expiryDate == null) {
    return _errorRow(
      lineNumber: lineNumber,
      name: name,
      code: code,
      categoryName: categoryName,
      unit: unit,
      salePriceMinor: salePrice,
      costPriceMinor: costPrice,
      quantity: quantity,
      minStockScaled: minStock ?? 0,
      barcodes: barcodes,
      error:
          'Date de péremption invalide : « $expiryRaw » '
          '(formats acceptés : 15/03/2027 ou 2027-03-15).',
    );
  }

  // Une date passée ferait échouer la réception de stock initial entière
  // (validation DLC du référentiel) : on la refuse ligne par ligne ici,
  // pour qu'une seule mauvaise date ne bloque pas tout l'import.
  if (expiryDate != null) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (expiryDate.isBefore(today)) {
      return _errorRow(
        lineNumber: lineNumber,
        name: name,
        code: code,
        categoryName: categoryName,
        unit: unit,
        salePriceMinor: salePrice,
        costPriceMinor: costPrice,
        quantity: quantity,
        minStockScaled: minStock ?? 0,
        barcodes: barcodes,
        error:
            'Date de péremption dans le passé : '
            '${expiryDate.day.toString().padLeft(2, '0')}/'
            '${expiryDate.month.toString().padLeft(2, '0')}/'
            '${expiryDate.year}. Corrigez-la ou laissez la cellule vide.',
      );
    }
  }

  return InventoryRow(
    lineNumber: lineNumber,
    name: name,
    code: code,
    categoryName: categoryName.isEmpty ? null : categoryName,
    unit: unit,
    salePriceMinor: salePrice,
    costPriceMinor: costPrice,
    quantity: quantity,
    minStockScaled: minStock ?? 0,
    expiryDate: expiryDate,
    barcodes: barcodes,
  );
}

/// Date tolérante : ISO (Excel), dd/MM/yyyy et dd-MM-yyyy (usage local).
DateTime? _parseFlexibleDate(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  final iso = DateTime.tryParse(text);
  if (iso != null) {
    return DateTime(iso.year, iso.month, iso.day);
  }
  final parts = text.split(RegExp(r'[/\-.]'));
  if (parts.length == 3) {
    final day = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    var year = int.tryParse(parts[2]);
    if (day != null && month != null && year != null) {
      if (year < 100) year += 2000; // 15/03/27 → 2027
      try {
        return DateTime(year, month, day);
      } on Exception {
        return null;
      }
    }
  }
  return null;
}

/// Lecture tolérante d'un montant / quantité : accepte « 5 000 »
/// (tous types d'espaces), « 5,5 », « 12.5 », « Ar 5000 ».
num? _parseAmount(String raw) {
  final text = raw
      .trim()
      .replaceAll('\u00A0', '') // espace insécable
      .replaceAll('\u202F', '') // espace fine insécable
      .replaceAll(' ', '')
      .replaceAll(RegExp(r'ar', caseSensitive: false), '')
      .replaceAll(',', '.')
      .trim();
  if (text.isEmpty) return null;
  return num.tryParse(text);
}

/// Normalise un en-tête : minuscules, sans accents ni ponctuation.
String _normalizeHeader(String raw) {
  final lower = raw.trim().toLowerCase();
  final withAscii = lower.runes.map((rune) {
    const map = {
      0xE0: 'a', 0xE2: 'a', 0xE6: 'ae', 0xE7: 'c', 0xE8: 'e', 0xE9: 'e',
      0xEA: 'e', 0xEB: 'e', 0xEE: 'i', 0xEF: 'i', 0xF4: 'o', 0xF6: 'o',
      0xF9: 'u', 0xFB: 'u', 0x153: 'oe', 0x27: '', 0x2D: ' ',
    };
    return map[rune] ?? String.fromCharCode(rune);
  }).join();
  return withAscii.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
}

/// Texte d'une cellule, quel que soit le type (texte, nombre, formule).
String _cellText(Data? cell) {
  if (cell == null) return '';
  final value = cell.value;
  if (value == null) return '';
  if (value is DoubleCellValue) {
    // Excel stocke souvent les nombres en double : 5000.0 → « 5000 ».
    return value.value == value.value.toInt()
        ? value.value.toInt().toString()
        : value.value.toString();
  }
  return value.toString().trim();
}

/// Sérialise le résultat pour le passage d'écran à écran via JSON :
/// évite de transporter le fichier entre les routes.
String encodeParseResult(InventoryParseResult result) =>
    jsonEncode({
      'sheetName': result.sheetName,
      'rows': result.rows
          .map(
            (r) => {
              'lineNumber': r.lineNumber,
              'name': r.name,
              'code': r.code,
              'categoryName': r.categoryName,
              'unit': r.unit,
              'salePriceMinor': r.salePriceMinor,
              'costPriceMinor': r.costPriceMinor,
              'quantity': r.quantity,
              'minStockScaled': r.minStockScaled,
              'expiryDate': r.expiryDate?.toIso8601String(),
              'barcodes': r.barcodes,
              'error': r.error,
            },
          )
          .toList(),
    });

InventoryParseResult decodeParseResult(String json) {
  final data = jsonDecode(json) as Map<String, dynamic>;
  final rows = (data['rows'] as List)
      .map(
        (e) => InventoryRow(
          lineNumber: e['lineNumber'] as int,
          name: e['name'] as String,
          code: e['code'] as String,
          categoryName: e['categoryName'] as String?,
          unit: e['unit'] as String,
          salePriceMinor: e['salePriceMinor'] as int,
          costPriceMinor: e['costPriceMinor'] as int?,
          quantity: (e['quantity'] as num).toDouble(),
          minStockScaled: e['minStockScaled'] as int,
          expiryDate: (e['expiryDate'] as String?) == null
              ? null
              : DateTime.parse(e['expiryDate'] as String),
          barcodes: (e['barcodes'] as List?)?.cast<String>() ?? const [],
          error: e['error'] as String?,
        ),
      )
      .toList();
  return InventoryParseResult(
    rows: rows,
    sheetName: data['sheetName'] as String,
  );
}