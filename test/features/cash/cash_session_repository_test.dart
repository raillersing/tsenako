import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/core/id_utils.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/cash/data/cash_session_repository.dart';

void main() {
  group('CashSessionRepository', () {
    late AppDatabase db;
    late CashSessionRepository repository;
    late String storeId;
    late String accountId;
    late Future<CashSession> Function(String) sessionById;
    late Future<void> Function(DateTime, int) insertLedgerEntry;

    setUp(() async {
      db = AppDatabase.inMemory();
      repository = CashSessionRepository(db);
      storeId = IdUtils.newId();
      accountId = IdUtils.newId();

      sessionById = (sessionId) async {
        return (db.select(
          db.cashSessions,
        )..where((s) => s.id.equals(sessionId))).getSingle();
      };
      insertLedgerEntry = (entryDate, amount) async {
        await db
            .into(db.cashLedgerEntries)
            .insert(
              CashLedgerEntriesCompanion.insert(
                id: IdUtils.newId(),
                cashAccountId: accountId,
                entryType: 'sale_in',
                amountSignedMinor: amount,
                sourceType: 'sale',
                sourceId: 'sale-1',
                operationId: IdUtils.newOperationId(),
                entryDate: entryDate,
                createdAtUtc: TimeUtils.nowUtc(),
              ),
            );
      };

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
              name: 'Caisse',
              accountType: 'cash',
              createdAtUtc: now,
            ),
          );
    });

    tearDown(() async {
      await db.close();
    });

    test('openSession crée une session et retourne son id', () async {
      final result = await repository.openSession(cashAccountId: accountId);

      expect(result.isSuccess, isTrue);
      final sessionId = result.value;
      expect(sessionId, isA<String>());

      final open = await repository.getOpenSession(accountId);
      expect(open, isNotNull);
      expect(open!.id, sessionId);
      expect(open.closedAtUtc, isNull);
    });

    test('openSession refuse si une session est déjà ouverte', () async {
      await repository.openSession(cashAccountId: accountId);

      final result = await repository.openSession(cashAccountId: accountId);

      expect(result.isFailure, isTrue);
      expect(result.error, CashSessionError.alreadyOpen);
    });

    test('openSession retourne noCashAccount pour un id inexistant', () async {
      final result = await repository.openSession(cashAccountId: 'unknown');

      expect(result.isFailure, isTrue);
      expect(result.error, CashSessionError.noCashAccount);
    });

    test('listSessions place la session ouverte en premier', () async {
      await repository.openSession(cashAccountId: accountId);

      final sessions = await repository.listSessions(accountId);

      expect(sessions.length, 1);
      expect(sessions.first.session.closedAtUtc, isNull);
      expect(sessions.first.account.name, 'Caisse');
    });

    test('expectedBalanceForSession calcule le solde attendu', () async {
      final openResult = await repository.openSession(cashAccountId: accountId);
      final sessionId = openResult.value!;
      final session = await sessionById(sessionId);

      await insertLedgerEntry(
        session.openedAtUtc.add(const Duration(minutes: 1)),
        7500,
      );

      final expected = await repository.expectedBalanceForSession(sessionId);
      expect(expected, 7500);
    });

    test('closeSession calcule l\'écart et ferme la session', () async {
      final openResult = await repository.openSession(cashAccountId: accountId);
      final sessionId = openResult.value!;
      final session = await sessionById(sessionId);

      await insertLedgerEntry(
        session.openedAtUtc.add(const Duration(minutes: 1)),
        5000,
      );

      final result = await repository.closeSession(
        sessionId: sessionId,
        countedBalanceMinor: 5100,
        note: 'test',
      );

      expect(result.isSuccess, isTrue);
      final closed = await sessionById(sessionId);
      expect(closed.closedAtUtc, isNotNull);
      expect(closed.expectedBalanceMinor, 5000);
      expect(closed.countedBalanceMinor, 5100);
      expect(closed.differenceMinor, 100);
      expect(closed.closureNote, 'test');
    });

    test('closeSession refuse une session déjà fermée', () async {
      final openResult = await repository.openSession(cashAccountId: accountId);
      final sessionId = openResult.value!;
      await repository.closeSession(
        sessionId: sessionId,
        countedBalanceMinor: 0,
      );

      final result = await repository.closeSession(
        sessionId: sessionId,
        countedBalanceMinor: 0,
      );

      expect(result.isFailure, isTrue);
      expect(result.error, CashSessionError.alreadyClosed);
    });

    test('closeSession retourne sessionNotFound pour un id inconnu', () async {
      final result = await repository.closeSession(
        sessionId: 'unknown',
        countedBalanceMinor: 0,
      );

      expect(result.isFailure, isTrue);
      expect(result.error, CashSessionError.sessionNotFound);
    });
  });
}
