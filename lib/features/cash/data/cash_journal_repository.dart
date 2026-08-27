import 'package:drift/drift.dart';

import '../../../database/app_database.dart';

/// Vue d'une écriture de caisse avec son compte.
class CashJournalEntry {
  const CashJournalEntry({required this.entry, required this.accountName});

  final CashLedgerEntry entry;
  final String accountName;
}

/// Repository de lecture du journal de caisse.
class CashJournalRepository {
  CashJournalRepository(this._db);

  final AppDatabase _db;

  /// Liste les écritures de caisse d'un magasin, les plus récentes en premier.
  Future<List<CashJournalEntry>> listEntries(
    String storeId, {
    int? limit,
  }) async {
    final query =
        _db.select(_db.cashLedgerEntries).join([
            innerJoin(
              _db.cashAccounts,
              _db.cashAccounts.id.equalsExp(
                _db.cashLedgerEntries.cashAccountId,
              ),
            ),
          ])
          ..where(_db.cashAccounts.storeId.equals(storeId))
          ..orderBy([OrderingTerm.desc(_db.cashLedgerEntries.entryDate)]);

    if (limit != null) {
      query.limit(limit);
    }

    final rows = await query.get();
    return rows.map((row) {
      final entry = row.readTable(_db.cashLedgerEntries);
      final account = row.readTable(_db.cashAccounts);
      return CashJournalEntry(entry: entry, accountName: account.name);
    }).toList();
  }
}
