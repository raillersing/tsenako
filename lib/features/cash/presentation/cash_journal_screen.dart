import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/widgets/money_text.dart';
import '../../../core/app_strings.dart';
import '../data/cash_journal_repository.dart';

/// Écran du journal de caisse.
class CashJournalScreen extends ConsumerWidget {
  const CashJournalScreen({super.key, this.limit = 100});

  final int limit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entriesAsync = ref.watch(cashJournalEntriesProvider(limit));

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.cashJournalTitle)),
      body: entriesAsync.when(
        data: (entries) => _buildBody(context, entries),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('Erreur : $error')),
      ),
    );
  }

  Widget _buildBody(BuildContext context, List<CashJournalEntry> entries) {
    if (entries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.receipt_long_outlined,
                size: 64,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text(
                AppStrings.cashJournalEmpty,
                style: Theme.of(context).textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final item = entries[index];
        final entry = item.entry;
        final amount = formatMoneyAr(entry.amountSignedMinor.abs());
        final isIncoming = entry.amountSignedMinor >= 0;

        return ListTile(
          leading: Icon(
            isIncoming ? Icons.arrow_downward : Icons.arrow_upward,
            color: isIncoming
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.error,
          ),
          title: Text(_entryLabel(entry.entryType)),
          subtitle: Text(
            '${item.accountName}\n${_formatDate(entry.entryDate)}',
          ),
          trailing: Text(
            '${isIncoming ? '+' : '-'} $amount',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: isIncoming
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).colorScheme.error,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        );
      },
    );
  }

  String _entryLabel(String entryType) {
    return switch (entryType) {
      'sale_in' => AppStrings.cashJournalEntrySale,
      'transfer_in' => AppStrings.cashJournalEntryTransferIn,
      'transfer_out' => AppStrings.cashJournalEntryTransferOut,
      'owner_contribution' => AppStrings.cashJournalEntryOwnerContribution,
      'owner_withdrawal' => AppStrings.cashJournalEntryOwnerWithdrawal,
      'expense' => AppStrings.cashJournalEntryExpense,
      'supplier_payment' => AppStrings.cashJournalEntrySupplierPayment,
      _ => AppStrings.cashJournalEntryUnknown,
    };
  }

  String _formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '$day/$month/${date.year} $hour:$minute';
  }
}
