import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/core/id_utils.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/cash/data/cash_journal_repository.dart';

void main() {
  late AppDatabase db;
  late CashJournalRepository repository;
  late String storeId;
  late String accountId;

  setUp(() async {
    db = AppDatabase.inMemory();
    repository = CashJournalRepository(db);
    storeId = IdUtils.newId();
    accountId = IdUtils.newId();
    final now = TimeUtils.nowUtc();

    await db
        .into(db.stores)
        .insert(
          StoresCompanion.insert(
            id: storeId,
            name: 'Magasin test',
            createdAtUtc: now,
            updatedAtUtc: now,
          ),
        );

    await db
        .into(db.cashAccounts)
        .insert(
          CashAccountsCompanion.insert(
            id: accountId,
            storeId: storeId,
            name: 'Caisse principale',
            accountType: 'cash',
            createdAtUtc: now,
          ),
        );
  });

  tearDown(() => db.close());

  test('CashJournalRepository liste les écritures du magasin', () async {
    final now = TimeUtils.nowUtc();
    await db
        .into(db.cashLedgerEntries)
        .insert(
          CashLedgerEntriesCompanion.insert(
            id: IdUtils.newId(),
            cashAccountId: accountId,
            entryType: 'sale_in',
            amountSignedMinor: 12500,
            sourceType: 'sale',
            sourceId: IdUtils.newId(),
            operationId: IdUtils.newOperationId(),
            entryDate: now,
            createdAtUtc: now,
          ),
        );

    final entries = await repository.listEntries(storeId);

    expect(entries.length, 1);
    expect(entries.first.entry.amountSignedMinor, 12500);
    expect(entries.first.accountName, 'Caisse principale');
  });

  test('CashJournalRepository retourne une liste vide sans écriture', () async {
    final entries = await repository.listEntries(storeId);
    expect(entries, isEmpty);
  });

  test('CashJournalRepository limite le nombre de résultats', () async {
    final now = TimeUtils.nowUtc();
    for (var i = 0; i < 5; i++) {
      await db
          .into(db.cashLedgerEntries)
          .insert(
            CashLedgerEntriesCompanion.insert(
              id: IdUtils.newId(),
              cashAccountId: accountId,
              entryType: 'sale_in',
              amountSignedMinor: 1000 * (i + 1),
              sourceType: 'sale',
              sourceId: IdUtils.newId(),
              operationId: IdUtils.newOperationId(),
              entryDate: now.add(Duration(minutes: i)),
              createdAtUtc: now,
            ),
          );
    }

    final entries = await repository.listEntries(storeId, limit: 2);
    expect(entries.length, 2);
  });
}
