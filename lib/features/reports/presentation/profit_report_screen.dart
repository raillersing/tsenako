import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/app_strings.dart';
import '../../../core/money.dart';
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

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.profitReportTitle),
        actions: [
          if (state.isExporting)
            const Padding(
              padding: EdgeInsets.all(16),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else ...[
            IconButton(
              icon: const Icon(Icons.table_view),
              tooltip: 'Exporter CSV',
              onPressed: () =>
                  ref.read(profitReportControllerProvider.notifier).exportCsv(),
            ),
            IconButton(
              icon: const Icon(Icons.picture_as_pdf),
              tooltip: AppStrings.profitReportExportPdf,
              onPressed: () =>
                  ref.read(profitReportControllerProvider.notifier).exportPdf(),
            ),
          ],
        ],
      ),
      body: Column(
        children: [
          _PeriodSelector(
            selected: state.period,
            onChanged: (period) {
              ref
                  .read(profitReportControllerProvider.notifier)
                  .setPeriod(period);
            },
          ),
          Expanded(child: _body(context, state)),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, ProfitReportState state) {
    if (state.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (state.error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
              const SizedBox(height: 16),
              Text(state.error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () =>
                    ref.read(profitReportControllerProvider.notifier).load(),
                child: const Text(AppStrings.retryButton),
              ),
            ],
          ),
        ),
      );
    }

    final report = state.report;
    if (report == null) {
      return const Center(child: Text('Aucune donnée.'));
    }

    return RefreshIndicator(
      onRefresh: () => ref.read(profitReportControllerProvider.notifier).load(),
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: _SummaryCard(report: report)),
          if (report.comparison != null)
            SliverToBoxAdapter(child: _ComparisonCard(report: report)),
          SliverToBoxAdapter(child: _DataQualityCard(report: report)),
          if (report.topByQuantity.isNotEmpty || report.topByProfit.isNotEmpty)
            SliverToBoxAdapter(child: _TopProductsSection(report: report)),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                'Outil de pilotage interne — non certifié fiscalement/comptablement.',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          ),
          if (report.sales.isEmpty)
            const SliverFillRemaining(
              child: Center(child: Text(AppStrings.profitReportEmpty)),
            )
          else
            SliverList(
              delegate: SliverChildBuilderDelegate((context, index) {
                final sale = report.sales[index];
                return _SaleLineTile(sale: sale);
              }, childCount: report.sales.length),
            ),
        ],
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
                    value: Money.formatMinor(report.revenue),
                  ),
                ),
                Expanded(
                  child: _Metric(
                    label: AppStrings.profitReportCogs,
                    value: Money.formatMinor(report.cogs),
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
                    value: Money.formatMinor(report.grossProfit),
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
                    value: Money.formatMinor(c.previousRevenue),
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
                    value: Money.formatMinor(c.previousGrossProfit),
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
                ...report.topByQuantity.map((p) => Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Row(children: [Expanded(child: Text(p.productName, style: const TextStyle(fontSize: 12))), Text('${(p.quantityScaled / p.quantityScale).toStringAsFixed(1)} ${p.unit} • ${Money.formatMinor(p.revenue)}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600))]))),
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
                ...report.topByProfit.map((p) => Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Row(children: [Expanded(child: Text(p.productName, style: const TextStyle(fontSize: 12))), Text('${Money.formatMinor(p.profit)} • ${p.profit >= 0 ? '+' : ''}${p.revenue > 0 ? ((p.profit / p.revenue) * 100).toStringAsFixed(1) : '—'}%', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: p.profit >= 0 ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.error))]))),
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
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w700, color: valueColor),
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
        '${_formatDate(sale.saleDate)} — ${Money.formatMinor(sale.revenue)}',
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            Money.formatMinor(sale.grossProfit),
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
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
