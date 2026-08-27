import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/app/providers.dart';
import 'package:tsenako/core/app_strings.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/cash/data/cash_journal_repository.dart';
import 'package:tsenako/features/cash/presentation/cash_journal_screen.dart';

void main() {
  CashJournalEntry buildEntry({
    required int amount,
    String type = 'sale_in',
    String accountName = 'Caisse',
  }) {
    final now = DateTime(2026, 8, 26, 14, 30);
    return CashJournalEntry(
      entry: CashLedgerEntry(
        id: 'entry-1',
        cashAccountId: 'account-1',
        entryType: type,
        amountSignedMinor: amount,
        sourceType: 'sale',
        sourceId: 'sale-1',
        operationId: 'op-1',
        entryDate: now,
        createdAtUtc: now,
      ),
      accountName: accountName,
    );
  }

  Widget pumpWithEntries(List<CashJournalEntry> entries) {
    return ProviderScope(
      overrides: [
        cashJournalEntriesProvider.overrideWith((ref, limit) async => entries),
      ],
      child: const MaterialApp(home: CashJournalScreen()),
    );
  }

  testWidgets('CashJournalScreen affiche les écritures', (tester) async {
    await tester.pumpWidget(
      pumpWithEntries([
        buildEntry(amount: 5000),
        buildEntry(amount: -1200, type: 'expense'),
      ]),
    );
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.cashJournalTitle), findsOneWidget);
    expect(find.text(AppStrings.cashJournalEntrySale), findsOneWidget);
    expect(find.text(AppStrings.cashJournalEntryExpense), findsOneWidget);
    expect(find.textContaining('Ar'), findsWidgets);
  });

  testWidgets('CashJournalScreen affiche l\'état vide', (tester) async {
    await tester.pumpWidget(pumpWithEntries(const []));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.cashJournalEmpty), findsOneWidget);
  });
}
