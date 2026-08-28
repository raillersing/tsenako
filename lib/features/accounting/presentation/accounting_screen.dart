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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Comptabilité'),
        bottom: TabBar(
          controller: _tab,
          isScrollable: true,
          tabs: const [
            Tab(text: 'Journal'),
            Tab(text: 'Sessions'),
            Tab(text: 'Dépenses'),
            Tab(text: 'Fournisseurs'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tab,
        children: [
          _JournalTab(),
          _SessionsTab(cashAccounts: cashAccounts),
          const _ExpensesTab(),
          const _SuppliersTab(),
        ],
      ),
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
