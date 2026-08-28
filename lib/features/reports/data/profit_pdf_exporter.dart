import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/result.dart';
import 'profit_report_repository.dart';

/// Erreurs métier de l'export PDF/CSV.
enum PdfExportError { noDirectory, writeError }

/// Génère le CSV du rapport avec les mêmes totaux que l'écran/PDF.
String buildReportCsv(ProfitReport report) {
  final buffer = StringBuffer();
  buffer.writeln(
    'document_number,sale_date,revenue,cogs,gross_profit,margin_percent,is_estimate',
  );
  for (final sale in report.sales) {
    final margin = sale.revenue > 0
        ? (sale.grossProfit / sale.revenue * 100).toStringAsFixed(1)
        : 'Non comparable';
    buffer.writeln(
      '${sale.documentNumber},'
      '${sale.saleDate.toIso8601String()},'
      '${sale.revenue},'
      '${sale.cogs},'
      '${sale.grossProfit},'
      '$margin,'
      '${sale.isEstimate}',
    );
  }
  buffer.writeln(
    'TOTAL,${report.start.toIso8601String()}_${report.end.toIso8601String()},${report.revenue},${report.cogs},${report.grossProfit},${report.marginPercent?.toStringAsFixed(1) ?? 'Non comparable'},${report.isEstimate}',
  );
  buffer.writeln(
    'DISCLAIMER,Outil de pilotage interne — non certifie fiscalement/comptablement.',
  );
  if (report.topByQuantity.isNotEmpty) {
    buffer.writeln('TOP_QUANTITY,product_name,quantity,unit,revenue,cogs,profit');
    for (final p in report.topByQuantity) {
      buffer.writeln('${p.productName},${p.quantityScaled},${p.quantityScale},${p.unit},${p.revenue},${p.cogs},${p.profit}');
    }
  }
  if (report.topByProfit.isNotEmpty) {
    buffer.writeln('TOP_PROFIT,product_name,quantity,revenue,cogs,profit,unit');
    for (final p in report.topByProfit) {
      buffer.writeln('${p.productName},${p.quantityScaled},${p.revenue},${p.cogs},${p.profit},${p.unit}');
    }
  }
  return buffer.toString();
}

/// Exporte un rapport de marge au format PDF.
class ProfitPdfExporter {
  Future<String?> pickDirectory() => FilePicker.getDirectoryPath();

  Future<AppResult<String, PdfExportError>> writeCsv(
    String csv,
    ProfitReport report,
    String directory,
  ) async {
    final path = p.join(
      directory,
      'marge_${_formatDate(report.start)}_${_formatDate(report.end)}.csv',
    );
    try {
      final file = File(path);
      await file.writeAsString(csv);
      return Success(path);
    } on Exception catch (_) {
      return const Failure(PdfExportError.writeError);
    }
  }

  /// Ouvre un sélecteur de répertoire, génère le PDF et l'enregistre.
  Future<AppResult<String, PdfExportError>> export(ProfitReport report) async {
    final directory = await FilePicker.getDirectoryPath();
    if (directory == null) {
      return const Failure(PdfExportError.noDirectory);
    }
    return exportToDirectory(report, directory);
  }

  /// Génère le PDF et l'écrit dans le répertoire donné.
  Future<AppResult<String, PdfExportError>> exportToDirectory(
    ProfitReport report,
    String directory,
  ) async {
    final path = p.join(directory, _fileName(report));
    try {
      final file = File(path);
      await file.writeAsBytes(await buildPdf(report));
      return Success(path);
    } on Exception catch (_) {
      return const Failure(PdfExportError.writeError);
    }
  }

  /// Construit les bytes du PDF à partir du rapport.
  Future<Uint8List> buildPdf(ProfitReport report) async {
    final pdf = pw.Document();
    final title = pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold);
    final section = pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold);
    final label = pw.TextStyle(fontSize: 10, color: PdfColors.grey700);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (context) {
          return [
            pw.Text('Rapport de marge brute', style: title),
            pw.SizedBox(height: 4),
            pw.Text(
              'Periode : ${_formatDate(report.start)} au ${_formatDate(report.end)}',
              style: const pw.TextStyle(fontSize: 10),
            ),
            pw.SizedBox(height: 16),
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: _metric(
                    'Chiffre d\'affaires',
                    _formatMoney(report.revenue),
                    label,
                  ),
                ),
                pw.Expanded(
                  child: _metric(
                    'Cout des ventes',
                    _formatMoney(report.cogs),
                    label,
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 12),
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: _metric(
                    'Marge brute',
                    _formatMoney(report.grossProfit),
                    label,
                  ),
                ),
                pw.Expanded(
                  child: _metric(
                    'Marge %',
                    report.marginPercent != null
                        ? '${report.marginPercent!.toStringAsFixed(1)} %'
                        : 'Non comparable',
                    label,
                  ),
                ),
              ],
            ),
            if (report.isEstimate) ...[
              pw.SizedBox(height: 8),
              pw.Text(
                'Certains couts manquent : le resultat est une estimation.',
                style: const pw.TextStyle(fontSize: 9, color: PdfColors.orange),
              ),
            ],
            if (report.comparison != null) ...[
              pw.SizedBox(height: 12),
              pw.Text(
                'Comparatif periode precedente (meme portion)',
                style: section,
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                'CA precedent: ${_formatMoney(report.comparison!.previousRevenue)} - Delta CA: ${report.comparison!.revenueChangePercent == null ? 'Non comparable' : '${report.comparison!.revenueChangePercent!.toStringAsFixed(1)} %'}',
                style: const pw.TextStyle(fontSize: 9),
              ),
              pw.Text(
                'Marge precedente: ${_formatMoney(report.comparison!.previousGrossProfit)} - Delta marge: ${report.comparison!.marginPointsChange == null ? 'Non comparable' : '${report.comparison!.marginPointsChange!.toStringAsFixed(1)} pts'}',
                style: const pw.TextStyle(fontSize: 9),
              ),
            ],
            pw.SizedBox(height: 12),
            pw.Text('Qualite des donnees', style: section),
            pw.SizedBox(height: 4),
            pw.Text(
              'Couverture couts: ${report.dataQuality.costCoveragePercent == null ? 'Non comparable' : '${report.dataQuality.costCoveragePercent!.toStringAsFixed(1)} %'} - Dernier inventaire: ${report.dataQuality.lastInventoryDate == null ? '-' : _formatDate(report.dataQuality.lastInventoryDate!)} - Stocks negatifs: ${report.dataQuality.negativeStocksCount} - Corrections: ${report.dataQuality.correctionsCount}',
              style: const pw.TextStyle(fontSize: 9),
            ),
            pw.SizedBox(height: 12),
            pw.Text(
              'Outil de pilotage interne - non certifie fiscalement/comptablement. Les totaux PDF sont identiques a l\'ecran et au CSV.',
              style: pw.TextStyle(
                fontSize: 7,
                color: PdfColors.grey600,
                fontStyle: pw.FontStyle.italic,
              ),
            ),
            pw.SizedBox(height: 20),
            pw.Text('Detail des ventes', style: section),
            pw.SizedBox(height: 8),
            _tableHeader(label),
            for (final sale in report.sales) _saleRow(sale),
            if (report.topByQuantity.isNotEmpty) ...[
              pw.SizedBox(height: 16),
              pw.Text('Top 5 quantite vendue', style: section),
              pw.SizedBox(height: 4),
              for (final p in report.topByQuantity) pw.Text('${p.productName} — ${(p.quantityScaled / p.quantityScale).toStringAsFixed(1)} ${p.unit} • ${_formatMoney(p.revenue)}', style: const pw.TextStyle(fontSize: 9)),
            ],
            if (report.topByProfit.isNotEmpty) ...[
              pw.SizedBox(height: 12),
              pw.Text('Top 5 benefice', style: section),
              pw.SizedBox(height: 4),
              for (final p in report.topByProfit) pw.Text('${p.productName} — ${_formatMoney(p.profit)} (${p.revenue > 0 ? ((p.profit / p.revenue) * 100).toStringAsFixed(1) : '—'}%)', style: const pw.TextStyle(fontSize: 9)),
            ],
          ];
        },
      ),
    );

    return pdf.save();
  }

  pw.Widget _metric(String labelText, String value, pw.TextStyle labelStyle) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(labelText, style: labelStyle),
        pw.SizedBox(height: 2),
        pw.Text(
          value,
          style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
        ),
      ],
    );
  }

  pw.Widget _tableHeader(pw.TextStyle labelStyle) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 4),
      decoration: const pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey400)),
      ),
      child: pw.Row(
        children: [
          pw.Expanded(flex: 2, child: pw.Text('Document', style: labelStyle)),
          pw.Expanded(child: pw.Text('Date', style: labelStyle)),
          pw.Expanded(child: pw.Text('CA', style: labelStyle)),
          pw.Expanded(child: pw.Text('Cout', style: labelStyle)),
          pw.Expanded(child: pw.Text('Marge', style: labelStyle)),
        ],
      ),
    );
  }

  pw.Widget _saleRow(ProfitSaleLine sale) {
    final valueStyle = const pw.TextStyle(fontSize: 9);
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 3),
      child: pw.Row(
        children: [
          pw.Expanded(
            flex: 2,
            child: pw.Text(sale.documentNumber, style: valueStyle),
          ),
          pw.Expanded(
            child: pw.Text(_formatDate(sale.saleDate), style: valueStyle),
          ),
          pw.Expanded(
            child: pw.Text(_formatMoney(sale.revenue), style: valueStyle),
          ),
          pw.Expanded(
            child: pw.Text(_formatMoney(sale.cogs), style: valueStyle),
          ),
          pw.Expanded(
            child: pw.Text(
              _formatMoney(sale.grossProfit),
              style: pw.TextStyle(
                fontSize: 9,
                fontWeight: pw.FontWeight.bold,
                color: sale.grossProfit >= 0 ? PdfColors.green : PdfColors.red,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _fileName(ProfitReport report) {
    final start = _formatDate(report.start);
    final end = _formatDate(report.end);
    return 'marge_${start}_$end.pdf';
  }

  String _formatDate(DateTime date) {
    return '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }

  String _formatMoney(int minor) {
    final digits = minor.toString();
    final buffer = StringBuffer();
    var count = 0;
    for (var i = digits.length - 1; i >= 0; i--) {
      if (count > 0 && count % 3 == 0) {
        buffer.write(' ');
      }
      buffer.write(digits[i]);
      count++;
    }
    final formatted = buffer.toString().split('').reversed.join();
    return 'Ar $formatted';
  }
}
