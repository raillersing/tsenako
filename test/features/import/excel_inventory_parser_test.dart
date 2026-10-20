import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/features/import/data/excel_inventory_parser.dart';

/// Construit un classeur xlsx en mémoire à partir de lignes brutes.
List<int> buildWorkbook(List<List<Object?>> rows) {
  final excel = Excel.createExcel();
  final sheet = excel['Inventaire'];
  for (final row in rows) {
    sheet.appendRow([
      for (final cell in row)
        switch (cell) {
          null => null,
          int v => IntCellValue(v),
          double v => DoubleCellValue(v),
          String v => TextCellValue(v),
          DateTime v => DateCellValue(
            year: v.year,
            month: v.month,
            day: v.day,
          ),
          _ => TextCellValue(cell.toString()),
        },
    ]);
  }
  return excel.encode()!;
}

void main() {
  group('parseInventoryWorkbook', () {
    test('lit un fichier standard avec en-têtes français', () {
      final bytes = buildWorkbook([
        ['Nom', 'Code', 'Catégorie', 'Unité', 'Prix de vente', "Prix d'achat", 'Quantité', 'Stock minimum'],
        ['Riz blanc', 'RIZ-001', 'Épicerie', 'kg', 5000, 3800, 12.5, 2],
        ['Coca 33cl', 'COC-001', 'Boissons', 'bte', 2500, 1800, 24, 6],
      ]);

      final result = parseInventoryWorkbook(bytes);

      expect(result.errorCount, 0);
      expect(result.validCount, 2);
      expect(result.sheetName, 'Inventaire');

      final riz = result.rows[0];
      expect(riz.name, 'Riz blanc');
      expect(riz.code, 'RIZ-001');
      expect(riz.categoryName, 'Épicerie');
      expect(riz.unit, 'kg');
      expect(riz.salePriceMinor, 5000);
      expect(riz.costPriceMinor, 3800);
      expect(riz.quantity, 12.5);
      expect(riz.minStockScaled, 2);
      // kg → échelle poids : 1000 unités internes par kg.
      expect(riz.quantityScale, 1000);
      expect(riz.hasInitialStock, isTrue);

      // bte → vendu à la pièce.
      expect(result.rows[1].quantityScale, 1);
    });

    test('tolère les variantes d\'en-têtes et les montants avec espaces', () {
      final bytes = buildWorkbook([
        ['Produit', 'Réf', 'Famille', 'Mesure', 'PV', 'PA', 'Stock actuel', 'Seuil'],
        ['Huile 1L', '', 'Crémerie', 'l', '10 500', '8 000', '1,5', ''],
      ]);

      final result = parseInventoryWorkbook(bytes);

      expect(result.errorCount, 0);
      final row = result.rows.single;
      expect(row.name, 'Huile 1L');
      expect(row.categoryName, 'Crémerie');
      expect(row.unit, 'l');
      expect(row.salePriceMinor, 10500);
      expect(row.costPriceMinor, 8000);
      expect(row.quantity, 1.5);
      expect(row.minStockScaled, 0);
expect(row.quantityScale, 1000);
    });

    test('signale les lignes invalides sans avorter l\'import', () {
      final bytes = buildWorkbook([
        ['Nom', 'Prix de vente', 'Quantité'],
        ['Sans prix', '', 3],
        ['Bon produit', 2000, 'abc'],
        ['', 1000, 1],
        ['Produit ok', 2000, 5],
      ]);

      final result = parseInventoryWorkbook(bytes);

      expect(result.rows.length, 4);
      expect(result.rows[0].error, contains('Prix de vente invalide'));
      expect(result.rows[1].error, contains('Quantité invalide'));
      expect(result.rows[2].error, contains('Nom du produit manquant'));
      expect(result.rows[3].error, isNull);
      expect(result.rows[3].name, 'Produit ok');
    });

    test('signale les doublons à l\'intérieur du fichier', () {
      final bytes = buildWorkbook([
        ['Nom', 'Prix de vente'],
        ['Riz', 5000],
        ['riz', 4000],
      ]);

      final result = parseInventoryWorkbook(bytes);

      expect(result.rows[0].isValid, isTrue);
      expect(result.rows[1].error, contains('Doublon'));
    });

    test('gère un classeur vide ou illisible', () {
      expect(parseInventoryWorkbook(buildWorkbook([])).isEmpty, isTrue);
      expect(parseInventoryWorkbook([0x50, 0x4B, 0x00, 0x01]).isEmpty, isTrue);
      expect(parseInventoryWorkbook([]).isEmpty, isTrue);
    });

    test('saute les lignes vides au milieu des données', () {
      final bytes = buildWorkbook([
        ['Nom', 'Prix de vente'],
        ['A', 1000],
        [''],
        ['B', 2000],
      ]);

      final result = parseInventoryWorkbook(bytes);

      expect(result.validCount, 2);
      expect(result.rows.map((r) => r.name).toList(), ['A', 'B']);
    });

    test('accepte un fichier sans colonnes facultatives', () {
      final bytes = buildWorkbook([
        ['Nom', 'Prix de vente'],
        ['Savon', 1500],
      ]);

      final result = parseInventoryWorkbook(bytes);

      final row = result.rows.single;
      expect(row.isValid, isTrue);
      expect(row.code, isEmpty);
      expect(row.categoryName, isNull);
      expect(row.quantity, 0);
      expect(row.hasInitialStock, isFalse);
      // Unité absente → pièce par défaut.
      expect(row.quantityScale, 1);
    });

    test('lit la date de péremption : cellule date Excel et texte ISO', () {
      final bytes = buildWorkbook([
        ['Nom', 'Prix de vente', 'Date de péremption'],
        ['Yaourt', 1500, DateTime(2027, 3, 15)],
        ['Lait', 2000, '2027-06-30'],
      ]);

      final result = parseInventoryWorkbook(bytes);

      expect(result.errorCount, 0);
      expect(result.rows[0].expiryDate, DateTime(2027, 3, 15));
      expect(result.rows[1].expiryDate, DateTime(2027, 6, 30));
    });

    test('lit les dates au format jj/MM/aaaa et années à 2 chiffres', () {
      final bytes = buildWorkbook([
        ['Nom', 'Prix de vente', 'DLC'],
        ['Huile', 9000, '15/03/2027'],
        ['Farine', 4000, '01/08/27'],
      ]);

      final result = parseInventoryWorkbook(bytes);

      expect(result.errorCount, 0);
      expect(result.rows[0].expiryDate, DateTime(2027, 3, 15));
      expect(result.rows[1].expiryDate, DateTime(2027, 8, 1));
    });

    test('signale une date illisible sans bloquer les autres lignes', () {
      final bytes = buildWorkbook([
        ['Nom', 'Prix de vente', 'Péremption'],
        ['Bon produit', 1500, '15/03/2027'],
        ['Produit cassé', 2000, 'bientôt'],
      ]);

      final result = parseInventoryWorkbook(bytes);

      expect(result.validCount, 1);
      final broken = result.rows[1];
      expect(broken.isValid, isFalse);
      expect(broken.error, contains('Date de péremption invalide'));
      expect(broken.error, contains('bientôt'));
      expect(broken.expiryDate, isNull);
    });

    test('refuse une date de péremption dans le passé', () {
      final past = DateTime.now().subtract(const Duration(days: 30));
      final bytes = buildWorkbook([
        ['Nom', 'Prix de vente', 'DLU'],
        ['Périmé', 1500, DateTime(past.year, past.month, past.day)],
      ]);

      final result = parseInventoryWorkbook(bytes);

      final row = result.rows.single;
      expect(row.isValid, isFalse);
      expect(row.error, contains('dans le passé'));
      expect(row.expiryDate, isNull);
    });

    test('lit la colonne code-barres et rattache les codes', () {
      final bytes = buildWorkbook([
        ['Nom', 'Prix de vente', 'Code-barres'],
        ['Coca 33cl', 2500, '5449000000996'],
        ['Huile', 9000, '4006381333931 / 3017620422003'],
      ]);

      final result = parseInventoryWorkbook(bytes);

      expect(result.errorCount, 0);
      expect(result.rows[0].barcodes, ['5449000000996']);
      // Plusieurs codes séparés par / ou ;.
      expect(result.rows[1].barcodes.length, 2);
    });

    test('signale un code-barres non valide sans bloquer la ligne', () {
      final bytes = buildWorkbook([
        ['Nom', 'Prix de vente', 'Code-barres'],
        ['Bon', 2500, '5449000000996'],
        ['Cassé', 2000, '12345'],
      ]);

      final result = parseInventoryWorkbook(bytes);

      expect(result.validCount, 1);
      final broken = result.rows[1];
      expect(broken.isValid, isFalse);
      expect(broken.error, contains('Code-barres invalide'));
      expect(broken.error, contains('12345'));
    });

    test('encode et décode le résultat pour la navigation', () {
      final bytes = buildWorkbook([
        ['Nom', 'Prix de vente', 'Quantité', 'Date de péremption', 'Code-barres'],
        ['Riz', 5000, 2.5, '2027-03-15', '5449000000996'],
        ['Cassé', 'oops', 1, '', ''],
      ]);
      final result = parseInventoryWorkbook(bytes);

      final restored = decodeParseResult(encodeParseResult(result));

      expect(restored.sheetName, result.sheetName);
      expect(restored.rows.length, 2);
      expect(restored.rows[0].name, 'Riz');
      expect(restored.rows[0].quantity, 2.5);
      expect(restored.rows[0].isValid, isTrue);
      expect(restored.rows[0].expiryDate, DateTime(2027, 3, 15));
      expect(restored.rows[0].barcodes, ['5449000000996']);
      expect(restored.rows[1].error, isNotNull);
    });
  });
}