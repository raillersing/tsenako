import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/widgets/money_text.dart';
import '../../../core/app_strings.dart';
import 'profit_report_controller.dart';

/// Écran de rapport de marge.
class ProfitReportScreen extends ConsumerStatefulWidget {
  const ProfitReportScreen({super.key});

  @override
  ConsumerState<ProfitReportScreen> createState() => _ProfitReportScreenState();
}

class _ProfitReportScreenState extends ConsumerState<ProfitReportScreen> {
  @override
  void initState() {
    super.initState();
    Future(() => ref.read(profitReportControllerProvider.notifier).load());
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(profitReportControllerProvider);

    ref.listen(profitReportControllerProvider.select((s) => s.exportSuccess), (
      _,
      success,
    ) {
      if (success != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(success)));
        ref.read(profitReportControllerProvider.notifier).clearExportMessage();
      }
    });

    ref.listen(profitReportControllerProvider.select((s) => s.exportError), (
      _,
      error,
    ) {
      if (error != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
        ref.read(profitReportControllerProvider.notifier).clearExportMessage();
      }
    });

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text(AppStrings.profitReportTitle),
          bottom: const TabBar(tabs: [Tab(text: 'Journalier'), Tab(text: 'Hebdo'), Tab(text: 'Mensuel'), Tab(text: 'Annuel')]),
          actions: [
            if (state.isExporting)
              const Padding(padding: EdgeInsets.all(16), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
            else ...[
              IconButton(icon: const Icon(Icons.table_view), tooltip: 'Exporter CSV', onPressed: () => ref.read(profitReportControllerProvider.notifier).exportCsv()),
              IconButton(icon: const Icon(Icons.picture_as_pdf), tooltip: AppStrings.profitReportExportPdf, onPressed: () => ref.read(profitReportControllerProvider.notifier).exportPdf()),
            ],
          ],
        ),
        body: Column(children: [
          _PeriodSelector(selected: state.period, onChanged: (period) => ref.read(profitReportControllerProvider.notifier).setPeriod(period)),
          Expanded(child: TabBarView(children: [
            _ReportTabBody(state: state, mode: _ReportMode.daily),
            _ReportTabBody(state: state, mode: _ReportMode.weekly),
            _ReportTabBody(state: state, mode: _ReportMode.monthly),
            _ReportTabBody(state: state, mode: _ReportMode.yearly),
          ])),
        ]),
      ),
    );
  }

  // ignore: unused_element
  Widget _body(BuildContext context, ProfitReportState state) => _ReportTabBody(state: state, mode: _ReportMode.daily);
}

enum _ReportMode { daily, weekly, monthly, yearly }

class _ReportTabBody extends ConsumerWidget {
  const _ReportTabBody({required this.state, required this.mode});
  final ProfitReportState state;
  final _ReportMode mode;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (state.isLoading) return const Center(child: CircularProgressIndicator());
    if (state.error != null) {
      return Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.error_outline, size: 48, color: Colors.red), const SizedBox(height: 16), Text(state.error!, textAlign: TextAlign.center), const SizedBox(height: 16), ElevatedButton(onPressed: () => ref.read(profitReportControllerProvider.notifier).load(), child: const Text(AppStrings.retryButton)) ])));
    }
    final report = state.report;
    if (report == null) return const Center(child: Text('Aucune donnée.'));
    return RefreshIndicator(
      onRefresh: () => ref.read(profitReportControllerProvider.notifier).load(),
      child: CustomScrollView(slivers: [
        SliverToBoxAdapter(child: _SummaryCard(report: report)),
        SliverToBoxAdapter(child: _EvolutionBars(report: report, mode: mode)),
        if (report.comparison != null) SliverToBoxAdapter(child: _ComparisonCard(report: report)),
        SliverToBoxAdapter(child: _DataQualityCard(report: report)),
        if (report.topByQuantity.isNotEmpty || report.topByProfit.isNotEmpty) SliverToBoxAdapter(child: _TopProductsSection(report: report)),
        SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), child: Text('Outil de pilotage interne — non certifié fiscalement/comptablement.', style: Theme.of(context).textTheme.labelSmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant, fontStyle: FontStyle.italic)))),
        if (report.sales.isEmpty) const SliverFillRemaining(child: Center(child: Text(AppStrings.profitReportEmpty)))
        else SliverList(delegate: SliverChildBuilderDelegate((context, index) => _SaleLineTile(sale: report.sales[index]), childCount: report.sales.length)),
      ]),
    );
  }
}

/// Granularite du graphe d'evolution : les buckets sont calcules depuis les
/// ventes reelles de la periode, jamais generees pseudo-aleatoirement.
enum _Grain { hour, day, month, year }

class _EvolutionBars extends StatelessWidget {
  const _EvolutionBars({required this.report, required this.mode});

  final ProfitReport report;
  final _ReportMode mode;

  static const _monthLabels = [
    'Jan', 'Fév', 'Mar', 'Avr', 'Mai', 'Juin',
    'Juil', 'Août', 'Sep', 'Oct', 'Nov', 'Déc',
  ];

  int get _windowDays =>
      DateTime(report.end.year, report.end.month, report.end.day)
          .difference(DateTime(report.start.year, report.start.month, report.start.day))
          .inDays +
      1;

  int _expectedBuckets(_Grain g) => switch (g) {
    _Grain.hour => 24,
    _Grain.day => _windowDays,
    _Grain.month =>
      (report.end.year - report.start.year) * 12 + report.end.month - report.start.month + 1,
    _Grain.year => report.end.year - report.start.year + 1,
  };

  /// Choisit la granularite selon l'onglet, puis degrade vers la granularite
  /// plus large tant que la fenetre produirait plus de 31 buckets.
  _Grain get _grain {
    final candidates = switch (mode) {
      _ReportMode.daily => const [_Grain.hour, _Grain.day, _Grain.month, _Grain.year],
      _ReportMode.weekly => const [_Grain.day, _Grain.month, _Grain.year],
      _ReportMode.monthly => const [_Grain.day, _Grain.month, _Grain.year],
      _ReportMode.yearly => const [_Grain.month, _Grain.year],
    };
    return candidates.firstWhere(
      (g) => _expectedBuckets(g) <= 31,
      orElse: () => _Grain.year,
    );
  }

  String _grainLabel(_Grain g) => switch (g) {
    _Grain.hour => 'CA par heure',
    _Grain.day => 'CA par jour',
    _Grain.month => 'CA par mois',
    _Grain.year => 'CA par année',
  };

  int _revenueWhere(bool Function(DateTime) test) {
    var sum = 0;
    for (final s in report.sales) {
      if (test(s.saleDate)) sum += s.revenue;
    }
    return sum;
  }

  List<({String label, int revenue})> _buckets(_Grain grain) {
    switch (grain) {
      case _Grain.hour:
        return List.generate(
          24,
          (h) => (
            label: h % 3 == 0 ? '$h h' : '',
            revenue: _revenueWhere((d) => d.hour == h),
          ),
        );
      case _Grain.day:
        final start = DateTime(report.start.year, report.start.month, report.start.day);
        final end = DateTime(report.end.year, report.end.month, report.end.day);
        final showAll = _windowDays <= 7;
        final buckets = <({String label, int revenue})>[];
        for (var d = start; !d.isAfter(end); d = d.add(const Duration(days: 1))) {
          final label = showAll || d.day % 5 == 0 || d == end ? '${d.day}/${d.month}' : '';
          buckets.add((
            label: label,
            revenue: _revenueWhere((s) =>
                s.year == d.year && s.month == d.month && s.day == d.day),
          ));
        }
        return buckets;
      case _Grain.month:
        final buckets = <({String label, int revenue})>[];
        var m = DateTime(report.start.year, report.start.month, 1);
        final last = DateTime(report.end.year, report.end.month, 1);
        while (true) {
          final showYear = m.month == 1 || m == last;
          buckets.add((
            label: showYear ? '${_monthLabels[m.month - 1]} ${m.year}' : _monthLabels[m.month - 1],
            revenue: _revenueWhere((s) => s.year == m.year && s.month == m.month),
          ));
          if (m == last) break;
          m = DateTime(m.year, m.month + 1, 1);
        }
        return buckets;
      case _Grain.year:
        return [
          for (var y = report.start.year; y <= report.end.year; y++)
            (label: '$y', revenue: _revenueWhere((s) => s.year == y)),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    if (report.sales.isEmpty) {
      return Card(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'Aucune vente sur la période sélectionnée — pas d\'évolution à afficher.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    final grain = _grain;
    final buckets = _buckets(grain);
    final width = buckets.length > 12 ? 6.0 : 12.0;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _grainLabel(grain),
              style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 120,
              child: BarChart(
                BarChartData(
                  barGroups: [
                    for (int i = 0; i < buckets.length; i++)
                      BarChartGroupData(
                        x: i,
                        barRods: [
                          BarChartRodData(
                            toY: buckets[i].revenue.toDouble(),
                            color: Theme.of(context).colorScheme.primary,
                            width: width,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ],
                      ),
                  ],
                  titlesData: FlTitlesData(
                    leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 22,
                        getTitlesWidget: (v, _) {
                          final idx = v.toInt();
                          if (idx < 0 || idx >= buckets.length) return const SizedBox();
                          final label = buckets[idx].label;
                          if (label.isEmpty) return const SizedBox();
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              label,
                              style: TextStyle(fontSize: 9, color: Theme.of(context).colorScheme.onSurfaceVariant),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  gridData: FlGridData(show: false),
                  borderData: FlBorderData(show: false),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'CA total ${formatMoneyAr(report.revenue)} • ${formatMoneyAr(report.grossProfit)} marge',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PeriodSelector extends StatelessWidget {
  const _PeriodSelector({required this.selected, required this.onChanged});

  final ReportPeriod selected;
  final ValueChanged<ReportPeriod> onChanged;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: SegmentedButton<ReportPeriod>(
        selected: {selected},
        onSelectionChanged: (set) {
          if (set.isNotEmpty) onChanged(set.first);
        },
        segments: const [
          ButtonSegment(value: ReportPeriod.today, label: Text('Auj.')),
          ButtonSegment(value: ReportPeriod.yesterday, label: Text('Hier')),
          ButtonSegment(value: ReportPeriod.thisWeek, label: Text('Sem.')),
          ButtonSegment(value: ReportPeriod.lastWeek, label: Text('Sem.-1')),
          ButtonSegment(value: ReportPeriod.thisMonth, label: Text('Mois')),
          ButtonSegment(value: ReportPeriod.lastMonth, label: Text('Mois-1')),
          ButtonSegment(value: ReportPeriod.thisYear, label: Text('Année')),
          ButtonSegment(value: ReportPeriod.always, label: Text('Toujours')),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.report});

  final ProfitReport report;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: _Metric(
                    label: AppStrings.profitReportRevenue,
                    value: formatMoneyAr(report.revenue),
                  ),
                ),
                Expanded(
                  child: _Metric(
                    label: AppStrings.profitReportCogs,
                    value: formatMoneyAr(report.cogs),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _Metric(
                    label: AppStrings.profitReportGrossProfit,
                    value: formatMoneyAr(report.grossProfit),
                    valueColor: report.grossProfit >= 0
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.error,
                  ),
                ),
                Expanded(
                  child: _Metric(
                    label: AppStrings.profitReportMargin,
                    value: report.marginPercent != null
                        ? '${report.marginPercent!.toStringAsFixed(1)} %'
                        : AppStrings.profitReportNotComparable,
                  ),
                ),
              ],
            ),
            if (report.isEstimate) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(
                    Icons.info_outline,
                    size: 16,
                    color: Theme.of(context).colorScheme.tertiary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      AppStrings.profitReportEstimate,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.tertiary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ComparisonCard extends StatelessWidget {
  const _ComparisonCard({required this.report});

  final ProfitReport report;

  @override
  Widget build(BuildContext context) {
    final c = report.comparison;
    if (c == null) return const SizedBox.shrink();
    String fmt(double? v) => v == null
        ? AppStrings.profitReportNotComparable
        : '${v.toStringAsFixed(1)} %';
    String pts(double? v) => v == null
        ? AppStrings.profitReportNotComparable
        : '${v.toStringAsFixed(1)} pts';
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Comparatif période précédente (même portion)',
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _Metric(
                    label: 'CA précédent',
                    value: formatMoneyAr(c.previousRevenue),
                  ),
                ),
                Expanded(
                  child: _Metric(
                    label: 'Δ CA',
                    value: fmt(c.revenueChangePercent),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _Metric(
                    label: 'Marge précédente',
                    value: formatMoneyAr(c.previousGrossProfit),
                  ),
                ),
                Expanded(
                  child: _Metric(
                    label: 'Δ Marge',
                    value: pts(c.marginPointsChange),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DataQualityCard extends StatelessWidget {
  const _DataQualityCard({required this.report});

  final ProfitReport report;

  @override
  Widget build(BuildContext context) {
    final q = report.dataQuality;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Qualité des données',
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              'Couverture coûts: ${q.costCoveragePercent == null ? AppStrings.profitReportNotComparable : '${q.costCoveragePercent!.toStringAsFixed(1)} %'}',
            ),
            Text(
              'Dernier inventaire: ${q.lastInventoryDate == null ? '—' : '${q.lastInventoryDate!.day}/${q.lastInventoryDate!.month}/${q.lastInventoryDate!.year}'}',
            ),
            Text('Stocks négatifs: ${q.negativeStocksCount}'),
            Text('Corrections: ${q.correctionsCount}'),
            Text('Catégories dépenses: ${q.expenseCategoriesCount}'),
            if (q.costCoveragePercent != null && q.costCoveragePercent! < 100)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  AppStrings.profitReportEstimate,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: Theme.of(context).colorScheme.tertiary),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TopProductsSection extends StatelessWidget {
  const _TopProductsSection({required this.report});
  final ProfitReport report;
  @override
  Widget build(BuildContext context) {
    if (report.topByQuantity.isEmpty && report.topByProfit.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        if (report.topByQuantity.isNotEmpty)
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Top 5 quantité vendue', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                SizedBox(height: 120, child: BarChart(BarChartData(
                  barGroups: [
                    for (int i = 0; i < report.topByQuantity.length; i++)
                      BarChartGroupData(x: i, barRods: [BarChartRodData(toY: report.topByQuantity[i].quantityScaled.toDouble(), color: Theme.of(context).colorScheme.primary, width: 14, borderRadius: BorderRadius.circular(4))]),
                  ],
                  titlesData: FlTitlesData(
                    leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, getTitlesWidget: (v, _) {
                      final idx = v.toInt();
                      if (idx < 0 || idx >= report.topByQuantity.length) return const SizedBox();
                      final name = report.topByQuantity[idx].productName;
                      return Padding(padding: const EdgeInsets.only(top: 4), child: Text(name.length > 6 ? name.substring(0, 6) : name, style: const TextStyle(fontSize: 9)));
                    })),
                  ),
                  gridData: FlGridData(show: false),
                  borderData: FlBorderData(show: false),
                ))),
                const SizedBox(height: 8),
                ...report.topByQuantity.map((p) => Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Row(children: [Expanded(child: Text(p.productName, style: const TextStyle(fontSize: 12))), Text('${(p.quantityScaled / p.quantityScale).toStringAsFixed(1)} ${p.unit} • ${formatMoneyAr(p.revenue)}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()]))]))),
              ]),
            ),
          ),
        if (report.topByProfit.isNotEmpty)
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Top 5 bénéfice', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                SizedBox(height: 120, child: BarChart(BarChartData(
                  barGroups: [
                    for (int i = 0; i < report.topByProfit.length; i++)
                      BarChartGroupData(x: i, barRods: [BarChartRodData(toY: report.topByProfit[i].profit.toDouble(), color: report.topByProfit[i].profit >= 0 ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.error, width: 14, borderRadius: BorderRadius.circular(4))]),
                  ],
                  titlesData: FlTitlesData(
                    leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, getTitlesWidget: (v, _) {
                      final idx = v.toInt();
                      if (idx < 0 || idx >= report.topByProfit.length) return const SizedBox();
                      final name = report.topByProfit[idx].productName;
                      return Padding(padding: const EdgeInsets.only(top: 4), child: Text(name.length > 6 ? name.substring(0, 6) : name, style: const TextStyle(fontSize: 9)));
                    })),
                  ),
                  gridData: FlGridData(show: false),
                  borderData: FlBorderData(show: false),
                ))),
                const SizedBox(height: 8),
                ...report.topByProfit.map((p) => Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Row(children: [Expanded(child: Text(p.productName, style: const TextStyle(fontSize: 12))), Text('${formatMoneyAr(p.profit)} • ${p.profit >= 0 ? '+' : ''}${p.revenue > 0 ? ((p.profit / p.revenue) * 100).toStringAsFixed(1) : '—'}%', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()], color: p.profit >= 0 ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.error))]))),
              ]),
            ),
          ),
      ],
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value, this.valueColor});

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            color: valueColor,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _SaleLineTile extends StatelessWidget {
  const _SaleLineTile({required this.sale});

  final ProfitSaleLine sale;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(sale.documentNumber),
      subtitle: Text(
        '${_formatDate(sale.saleDate)} — ${formatMoneyAr(sale.revenue)}',
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            formatMoneyAr(sale.grossProfit),
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: sale.grossProfit >= 0
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).colorScheme.error,
            ),
          ),
          if (sale.isEstimate)
            Text(
              'Estimé',
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: Theme.of(context).colorScheme.tertiary),
            ),
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.year}';
  }
}
