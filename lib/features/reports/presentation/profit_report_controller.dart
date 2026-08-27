import 'package:flutter_riverpod/flutter_riverpod.dart';

export '../data/profit_report_repository.dart';
import '../data/profit_report_repository.dart';
export '../data/profit_pdf_exporter.dart';
import '../data/profit_pdf_exporter.dart';
import '../../../core/app_strings.dart';

/// Période prédéfinie pour le rapport de marge.
enum ReportPeriod {
  today,
  yesterday,
  thisWeek,
  lastWeek,
  thisMonth,
  lastMonth,
  thisYear,
  lastYear,
  custom,
  always,
}

/// État du rapport de marge.
class ProfitReportState {
  ProfitReportState({
    this.report,
    this.period = ReportPeriod.today,
    this.start,
    this.end,
    this.isLoading = true,
    this.isExporting = false,
    this.error,
    this.exportSuccess,
    this.exportError,
  });

  final ProfitReport? report;
  final ReportPeriod period;
  final DateTime? start;
  final DateTime? end;
  final bool isLoading;
  final bool isExporting;
  final String? error;
  final String? exportSuccess;
  final String? exportError;

  ProfitReportState copyWith({
    ProfitReport? report,
    ReportPeriod? period,
    DateTime? start,
    DateTime? end,
    bool? isLoading,
    bool? isExporting,
    String? error,
    String? exportSuccess,
    String? exportError,
  }) {
    return ProfitReportState(
      report: report ?? this.report,
      period: period ?? this.period,
      start: start ?? this.start,
      end: end ?? this.end,
      isLoading: isLoading ?? this.isLoading,
      isExporting: isExporting ?? this.isExporting,
      error: error,
      exportSuccess: exportSuccess,
      exportError: exportError,
    );
  }
}

/// Controller de l'écran de rapport de marge.
class ProfitReportController extends StateNotifier<ProfitReportState> {
  ProfitReportController(
    this._repository,
    this._storeId, {
    ProfitPdfExporter? exporter,
  }) : _exporter = exporter ?? ProfitPdfExporter(),
       super(ProfitReportState());

  final ProfitReportRepository _repository;
  final String _storeId;
  final ProfitPdfExporter _exporter;

  /// Charge le rapport pour la période actuelle.
  Future<void> load() async {
    final range = _rangeFor(state.period);
    state = state.copyWith(
      start: range.start,
      end: range.end,
      isLoading: true,
      error: null,
      exportSuccess: null,
      exportError: null,
    );
    final result = await _repository.getProfitReport(
      storeId: _storeId,
      start: range.start,
      end: range.end,
    );
    result.when(
      success: (report) {
        state = state.copyWith(report: report, isLoading: false);
      },
      failure: (_) {
        state = state.copyWith(
          isLoading: false,
          error: 'Erreur lors du chargement du rapport.',
        );
      },
    );
  }

  /// Change la période sélectionnée et recharge le rapport.
  Future<void> setPeriod(
    ReportPeriod period, {
    DateTime? start,
    DateTime? end,
  }) async {
    state = state.copyWith(period: period, start: start, end: end);
    await load();
  }

  /// Exporte le rapport courant au format PDF.
  Future<void> exportPdf() async {
    final report = state.report;
    if (report == null) {
      state = state.copyWith(
        exportError: AppStrings.profitReportExportPdfNoData,
      );
      return;
    }

    state = state.copyWith(
      isExporting: true,
      exportSuccess: null,
      exportError: null,
    );

    final result = await _exporter.export(report);
    result.when(
      success: (path) {
        state = state.copyWith(
          isExporting: false,
          exportSuccess: '${AppStrings.profitReportExportPdfSuccess} $path',
        );
      },
      failure: (error) {
        final message = switch (error) {
          PdfExportError.noDirectory => null,
          PdfExportError.writeError => AppStrings.profitReportExportPdfError,
        };
        state = state.copyWith(
          isExporting: false,
          exportError: message ?? 'Export annulé.',
        );
      },
    );
  }

  /// Exporte le rapport courant au format CSV (mêmes totaux que PDF/écran).
  Future<void> exportCsv() async {
    final report = state.report;
    if (report == null) {
      state = state.copyWith(
        exportError: AppStrings.profitReportExportPdfNoData,
      );
      return;
    }
    state = state.copyWith(
      isExporting: true,
      exportSuccess: null,
      exportError: null,
    );
    final directory = await _exporter.pickDirectory();
    if (directory == null) {
      state = state.copyWith(isExporting: false);
      return;
    }
    final csv = buildReportCsv(report);
    final result = await _exporter.writeCsv(csv, report, directory);
    result.when(
      success: (path) => state = state.copyWith(
        isExporting: false,
        exportSuccess: 'CSV enregistré : $path',
      ),
      failure: (_) => state = state.copyWith(
        isExporting: false,
        exportError: AppStrings.profitReportExportPdfError,
      ),
    );
  }

  /// Efface le message de feedback d'export.
  void clearExportMessage() {
    state = state.copyWith(exportSuccess: null, exportError: null);
  }

  ({DateTime start, DateTime end}) _rangeFor(ReportPeriod period) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return switch (period) {
      ReportPeriod.today => (start: today, end: today),
      ReportPeriod.yesterday => (
        start: today.subtract(const Duration(days: 1)),
        end: today.subtract(const Duration(days: 1)),
      ),
      ReportPeriod.thisWeek => (
        start: today.subtract(Duration(days: today.weekday - 1)),
        end: today,
      ),
      ReportPeriod.lastWeek => (
        start: today.subtract(Duration(days: today.weekday - 1 + 7)),
        end: today
            .subtract(Duration(days: today.weekday - 1 + 7))
            .add(Duration(days: today.weekday - 1)),
      ),
      ReportPeriod.thisMonth => (
        start: DateTime(today.year, today.month, 1),
        end: today,
      ),
      ReportPeriod.lastMonth => (
        start: DateTime(today.year, today.month - 1, 1),
        end: (() {
          final lastMonthLastDay = DateTime(today.year, today.month, 0).day;
          final day = today.day > lastMonthLastDay
              ? lastMonthLastDay
              : today.day;
          return DateTime(today.year, today.month - 1, day);
        })(),
      ),
      ReportPeriod.thisYear => (start: DateTime(today.year, 1, 1), end: today),
      ReportPeriod.lastYear => (
        start: DateTime(today.year - 1, 1, 1),
        end: DateTime(today.year - 1, 12, 31),
      ),
      ReportPeriod.always => (start: DateTime(2000, 1, 1), end: today),
      ReportPeriod.custom => (
        start: state.start ?? today,
        end: state.end ?? today,
      ),
    };
  }
}
