import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/theme/tokens.dart';
import '../../../app/widgets/tsenako_widgets.dart';
import '../../../database/app_database.dart';

class AccountingScreen extends ConsumerStatefulWidget {
  const AccountingScreen({super.key});

  @override
  ConsumerState<AccountingScreen> createState() => _AccountingScreenState();
}

class _AccountingScreenState extends ConsumerState<AccountingScreen>
    with SingleTickerProviderStateMixin {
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
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              TSpace.screenPadding,
              12,
              TSpace.screenPadding,
              0,
            ),
            child: _AccountingHeader(
              cashAccounts: cashAccounts,
              entriesCount: entries.value?.length ?? 0,
              suppliersCount: suppliers.value?.length ?? 0,
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tab,
              children: [
                _JournalTab(),
                _SessionsTab(cashAccounts: cashAccounts),
                const _ExpensesTab(),
                const _SuppliersTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _JournalTab extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(cashJournalEntriesProvider(50));
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return entries.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Erreur : $e')),
      data: (list) {
        if (list.isEmpty) {
          return const EmptyState(
            icon: Icons.receipt_long_rounded,
            title: 'Aucune écriture',
            message: 'Les ventes et mouvements de caisse apparaîtront ici.',
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(14),
          itemCount: list.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (_, i) {
            final e = list[i];
            final entry = e.entry;
            final isIn = entry.amountSignedMinor >= 0;
            final inBg = isDark ? TColors.nightSand : TColors.okBg;
            final outBg = isDark ? TColors.nightWarnBg : TColors.warnBg;
            final inFg = isDark ? TColors.lime : TColors.green700;
            final outFg = isDark ? TColors.nightWarn : TColors.mangoDark;
            final srcShort = entry.sourceId.length > 6
                ? entry.sourceId.substring(0, 6)
                : entry.sourceId;
            return Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: isIn ? inBg : outBg,
                  child: Icon(
                    isIn ? Icons.arrow_upward : Icons.arrow_downward,
                    size: 18,
                    color: isIn ? inFg : outFg,
                  ),
                ),
                title: Text(
                  entry.sourceType,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  '${entry.entryDate.day}/${entry.entryDate.month} • $srcShort — ${e.accountName}',
                ),
                trailing: MoneyText(
                  entry.amountSignedMinor,
                  size: 15,
                  color: isIn ? inFg : (isDark ? TColors.nightDanger : TColors.danger),
                ),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return cashAccounts.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Erreur : $e')),
      data: (accounts) {
        if (accounts.isEmpty) {
          return const Center(child: Text('Aucun compte.'));
        }
        final accountId = accounts.first.id;
        final sessions = ref.watch(cashAccountSessionsProvider(accountId));
        return sessions.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('Erreur : $e')),
          data: (list) {
            if (list.isEmpty) {
              return const Center(child: Text('Aucune session.'));
            }
            return ListView.builder(
              padding: const EdgeInsets.all(14),
              itemCount: list.length,
              itemBuilder: (_, i) {
                final v = list[i];
                final s = v.session;
                final isOpen = s.closedAtUtc == null;
                final expected = s.expectedBalanceMinor != null
                    ? formatMoneyAr(s.expectedBalanceMinor!)
                    : '-';
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    title: Text(
                      isOpen ? 'Ouverte' : 'Clôturée',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      'Ouverte ${s.openedAtUtc.day}/${s.openedAtUtc.month} • Attendu $expected • ${v.account.name}',
                      style: const TextStyle(
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    trailing: Chip(
                      label: Text(isOpen ? 'Ouverte' : 'Clôturée'),
                      backgroundColor: isOpen
                          ? (isDark ? TColors.nightSand : TColors.okBg)
                          : (isDark ? TColors.nightBg : TColors.sand),
                    ),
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
    return const EmptyState(
      icon: Icons.receipt_long_outlined,
      title: 'Aucune dépense enregistrée',
      message:
          "Le suivi des dépenses d'exploitation (loyer, électricité, transport) "
          'arrivera dans une prochaine version. Le journal de caisse et les '
          'sessions ci-contre reflètent déjà les données réelles.',
    );
  }
}

class _AccountingHeader extends StatelessWidget {
  const _AccountingHeader({
    required this.cashAccounts,
    required this.entriesCount,
    required this.suppliersCount,
  });

  final AsyncValue<List<CashAccount>> cashAccounts;
  final int entriesCount;
  final int suppliersCount;

  @override
  Widget build(BuildContext context) {
    final totalMinor =
        cashAccounts.value?.fold<int>(0, (a, c) => a + c.openingBalanceMinor) ??
        0;
    return Column(
      children: [
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: TColors.green900,
            borderRadius: BorderRadius.circular(TRadius.card),
            boxShadow: const [TShadow.card],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const WovenAccentStrip(),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Trésorerie • solde ouverture',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: TColors.lime,
                      ),
                    ),
                    const SizedBox(height: 6),
                    MoneyText(
                      totalMinor,
                      size: 28,
                      color: Colors.white,
                      useDisplayFont: true,
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: TColors.lime,
                            borderRadius: BorderRadius.circular(TRadius.chip),
                          ),
                          child: Text(
                            '$entriesCount écritures',
                            style: const TextStyle(
                              fontSize: 12,
                              color: TColors.green900,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          '$suppliersCount fournisseurs',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: KpiCard(
                label: 'Comptes',
                icon: Icons.access_time_rounded,
                value: Text(
                  cashAccounts.value?.length.toString() ?? '—',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: KpiCard(
                label: 'Écritures',
                icon: Icons.receipt_long_rounded,
                value: Text(
                  '$entriesCount',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SuppliersTab extends ConsumerWidget {
  const _SuppliersTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final suppliers = ref.watch(suppliersProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return suppliers.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Erreur : $e')),
      data: (list) {
        if (list.isEmpty) {
          return const Center(child: Text('Aucun fournisseur.'));
        }
        return ListView.builder(
          padding: const EdgeInsets.all(14),
          itemCount: list.length,
          itemBuilder: (_, i) {
            final s = list[i];
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: isDark ? TColors.nightSand : TColors.sand,
                  child: Icon(
                    Icons.store_rounded,
                    color: isDark ? TColors.lime : TColors.green900,
                  ),
                ),
                title: Text(
                  s.name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(s.phone ?? '—'),
                trailing: Text(
                  '—',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: isDark ? TColors.nightInkSoft : TColors.inkSoft,
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
