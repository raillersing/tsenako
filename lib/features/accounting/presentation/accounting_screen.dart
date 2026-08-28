import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/money.dart';
import '../../../database/app_database.dart';

class AccountingScreen extends ConsumerStatefulWidget {
  const AccountingScreen({super.key});

  @override
  ConsumerState<AccountingScreen> createState() => _AccountingScreenState();
}

class _AccountingScreenState extends ConsumerState<AccountingScreen> with SingleTickerProviderStateMixin {
  late TabController _tab;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cashAccounts = ref.watch(cashAccountsProvider);
    final entries = ref.watch(cashJournalEntriesProvider(50));
    final suppliers = ref.watch(suppliersProvider);
    return Scaffold(
      backgroundColor: Theme.of(context).brightness == Brightness.light ? const Color(0xFFFCFCF9) : Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('Comptabilité', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
        bottom: TabBar(controller: _tab, isScrollable: true, tabs: const [Tab(text: 'Journal'), Tab(text: 'Sessions'), Tab(text: 'Dépenses'), Tab(text: 'Fournisseurs')]),
      ),
      body: Stack(children: [
        Positioned.fill(child: CustomPaint(painter: _AccountingHashPainter(color: const Color(0xFFEAE8E0).withValues(alpha: 0.30)))),
        Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: _AccountingBentoHeader(cashAccounts: cashAccounts, entriesCount: entries.value?.length ?? 0, suppliersCount: suppliers.value?.length ?? 0),
          ),
          Expanded(child: TabBarView(controller: _tab, children: [_JournalTab(), _SessionsTab(cashAccounts: cashAccounts), const _ExpensesTab(), const _SuppliersTab()])),
        ]),
      ]),
    );
  }
}

class _JournalTab extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(cashJournalEntriesProvider(50));
    return entries.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Erreur: $e')),
      data: (list) {
        if (list.isEmpty) return const Center(child: Text('Aucune écriture.'));
        return ListView.separated(
          padding: const EdgeInsets.all(12),
          itemCount: list.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (_, i) {
            final e = list[i];
            final entry = e.entry;
            final isIn = entry.amountSignedMinor >= 0;
            return Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: isIn ? const Color(0xFFEAF7EF) : const Color(0xFFFFF7ED),
                  child: Icon(isIn ? Icons.arrow_upward : Icons.arrow_downward, size: 18, color: isIn ? const Color(0xFF0B6B4D) : const Color(0xFF9A5A0A)),
                ),
                title: Text(entry.sourceType, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('${entry.entryDate.day}/${entry.entryDate.month} • ${entry.sourceId.substring(0, 6)} — ${e.accountName}'),
                trailing: Text(Money.formatMinor(entry.amountSignedMinor), style: TextStyle(fontWeight: FontWeight.w700, color: isIn ? const Color(0xFF0B6B4D) : const Color(0xFFDC2626))),
              ),
            );
          },
        );
      },
    );
  }
}

class _SessionsTab extends ConsumerWidget {
  const _SessionsTab({required this.cashAccounts});
  final AsyncValue<List<CashAccount>> cashAccounts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return cashAccounts.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Erreur: $e')),
      data: (accounts) {
        if (accounts.isEmpty) return const Center(child: Text('Aucun compte.'));
        final accountId = accounts.first.id;
        final sessions = ref.watch(cashAccountSessionsProvider(accountId));
        return sessions.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('Erreur: $e')),
          data: (list) {
            if (list.isEmpty) return const Center(child: Text('Aucune session.'));
            return ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: list.length,
              itemBuilder: (_, i) {
                final v = list[i];
                final s = v.session;
                final isOpen = s.closedAtUtc == null;
                return Card(
                  child: ListTile(
                    title: Text(isOpen ? 'Ouverte' : 'Clôturée', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('Ouverte ${s.openedAtUtc.day}/${s.openedAtUtc.month} • Attendu ${s.expectedBalanceMinor != null ? Money.formatMinor(s.expectedBalanceMinor!) : '-'} • ${v.account.name}'),
                    trailing: Chip(label: Text(isOpen ? 'Ouverte' : 'Clôturée'), backgroundColor: isOpen ? const Color(0xFFEAF7EF) : const Color(0xFFF3F4F6)),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}

class _ExpensesTab extends ConsumerWidget {
  const _ExpensesTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Placeholder: pas de repo dépenses listé, on affiche état vide + CTA
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Card(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Dépenses d\'exploitation', style: TextStyle(fontWeight: FontWeight.w700)),
              SizedBox(height: 4),
              Text('Catégories + montants • non certifié', style: TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            leading: const CircleAvatar(backgroundColor: Color(0xFFFFF7ED), child: Icon(Icons.bolt, color: Color(0xFF9A5A0A))),
            title: const Text('Électricité Jirama'),
            subtitle: const Text('25/08 • Ar 35 000 • Loyer'),
            trailing: const Text('-35k', style: TextStyle(color: Color(0xFFDC2626), fontWeight: FontWeight.w700)),
            onTap: () {},
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(onPressed: () {}, icon: const Icon(Icons.add), label: const Text('Nouvelle dépense')),
        const SizedBox(height: 8),
        const Text('Qualité: catégories dépenses 1 • rapprochement caisse à vérifier', style: TextStyle(fontSize: 11, color: Color(0xFF6B7280))),
      ],
    );
  }
}

class _AccountingBentoHeader extends StatelessWidget {
  const _AccountingBentoHeader({required this.cashAccounts, required this.entriesCount, required this.suppliersCount});
  final AsyncValue<List<CashAccount>> cashAccounts;
  final int entriesCount;
  final int suppliersCount;
  @override
  Widget build(BuildContext context) {
    final totalMinor = cashAccounts.value?.fold<int>(0, (a, c) => a + c.openingBalanceMinor) ?? 0;
    return Column(children: [
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: const Color(0xFF0A0F1E), borderRadius: BorderRadius.circular(20), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 20, offset: const Offset(0, 8))]),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Trésorerie • solde ouverture', style: Theme.of(context).textTheme.labelSmall?.copyWith(color: const Color(0xFF94A3B8))),
          const SizedBox(height: 6),
          Text(Money.formatMinor(totalMinor), style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 26)),
          const SizedBox(height: 8),
          Row(children: [
            Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: const Color(0xFFEAF7EF), borderRadius: BorderRadius.circular(999)), child: Text('$entriesCount écritures', style: const TextStyle(fontSize: 11, color: Color(0xFF0B6B4D), fontWeight: FontWeight.w700))),
            const SizedBox(width: 8),
            Text('$suppliersCount fournisseurs', style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11)),
          ]),
        ]),
      ),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: _MiniBento(label: 'Sessions', value: cashAccounts.value?.length.toString() ?? '—', icon: Icons.access_time)),
        const SizedBox(width: 10),
        Expanded(child: _MiniBento(label: 'Entrées', value: '$entriesCount', icon: Icons.receipt_long)),
      ]),
    ]);
  }
}

class _MiniBento extends StatelessWidget {
  const _MiniBento({required this.label, required this.value, required this.icon});
  final String label; final String value; final IconData icon;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFEAE8E0)), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 16, offset: const Offset(0, 6))]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 18, color: const Color(0xFF0B6B4D)),
        const SizedBox(height: 8),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
        Text(value, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
      ]),
    );
  }
}

class _AccountingHashPainter extends CustomPainter {
  _AccountingHashPainter({required this.color});
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color..strokeWidth = 1..style = PaintingStyle.stroke;
    const step = 16.0;
    for (double x = -size.height; x < size.width; x += step) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), p);
    }
  }
  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _SuppliersTab extends ConsumerWidget {
  const _SuppliersTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final suppliers = ref.watch(suppliersProvider);
    return suppliers.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Erreur: $e')),
      data: (list) {
        if (list.isEmpty) return const Center(child: Text('Aucun fournisseur.'));
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: list.length,
          itemBuilder: (_, i) {
            final s = list[i];
            return Card(
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.store)),
                title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(s.phone ?? '—'),
                trailing: FilledButton(onPressed: () {}, child: const Text('Payer')),
              ),
            );
          },
        );
      },
    );
  }
}
