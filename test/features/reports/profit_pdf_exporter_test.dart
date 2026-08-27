import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/features/reports/data/profit_pdf_exporter.dart';
import 'package:tsenako/features/reports/data/profit_report_repository.dart';

void main() {
  group('ProfitPdfExporter', () {
    late ProfitPdfExporter exporter;

    setUp(() {
      exporter = ProfitPdfExporter();
    });

    ProfitReport dummyReport() {
      return ProfitReport(
        start: DateTime.utc(2024, 1, 15),
        end: DateTime.utc(2024, 1, 15),
        revenue: 50000,
        cogs: 30000,
        grossProfit: 20000,
        marginPercent: 40.0,
        isEstimate: false,
        sales: [
          ProfitSaleLine(
            saleId: 'sale-1',
            documentNumber: 'V-001',
            saleDate: DateTime.utc(2024, 1, 15, 10, 30),
            revenue: 50000,
            cogs: 30000,
            grossProfit: 20000,
            isEstimate: false,
          ),
        ],
        dataQuality: ReportDataQuality(
          costCoveragePercent: 100.0,
          lastInventoryDate: DateTime.utc(2024, 1, 10),
          negativeStocksCount: 0,
          correctionsCount: 2,
          expenseCategoriesCount: 3,
        ),
        comparison: ReportComparison(
          previousRevenue: 40000,
          previousCogs: 25000,
          previousGrossProfit: 15000,
          revenueChangePercent: 25.0,
          cogsChangePercent: 20.0,
          marginPointsChange: 2.5,
        ),
      );
    }

    test('buildPdf génère un fichier PDF non vide', () async {
      final bytes = await exporter.buildPdf(dummyReport());
      expect(bytes, isNotEmpty);
      expect(bytes.length, greaterThan(100));
    });

    test('exportToDirectory écrit le PDF et retourne le chemin', () async {
      final directory = await Directory.systemTemp.createTemp('pdf-export-');
      final report = dummyReport();

      final result = await exporter.exportToDirectory(report, directory.path);
      expect(result.isSuccess, isTrue);

      final filePath = result.value!;
      expect(File(filePath).existsSync(), isTrue);
      expect(filePath, contains('marge_2024-01-15_2024-01-15.pdf'));

      await directory.delete(recursive: true);
    });
  });
}
