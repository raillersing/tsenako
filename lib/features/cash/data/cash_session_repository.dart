import 'package:drift/drift.dart';

import '../../../core/id_utils.dart';
import '../../../core/result.dart';
import '../../../core/time_utils.dart';
import '../../../database/app_database.dart';

/// Erreurs métier du repository des sessions de caisse.
enum CashSessionError {
  alreadyOpen,
  alreadyClosed,
  sessionNotFound,
  noCashAccount,
  databaseError,
}

/// Vue d'une session de caisse avec son compte.
class CashSessionView {
  const CashSessionView({required this.session, required this.account});

  final CashSession session;
  final CashAccount account;
}

/// Repository d'écriture et de lecture des sessions de caisse.
class CashSessionRepository {
  CashSessionRepository(this._db);

  final AppDatabase _db;

  /// Ouvre une nouvelle session pour le compte donné.
  /// Rejette si une session est déjà ouverte sur ce compte.
  Future<AppResult<String, CashSessionError>> openSession({
    required String cashAccountId,
  }) async {
    final sessionId = IdUtils.newId();
    final now = TimeUtils.nowUtc();

    try {
      return await _db.transaction(() async {
        final account = await (_db.select(
          _db.cashAccounts,
        )..where((a) => a.id.equals(cashAccountId))).getSingleOrNull();
        if (account == null) {
          return const Failure(CashSessionError.noCashAccount);
        }

        final existing = await _openSessionForAccount(cashAccountId);
        if (existing != null) {
          return const Failure(CashSessionError.alreadyOpen);
        }

        await _db
            .into(_db.cashSessions)
            .insert(
              CashSessionsCompanion.insert(
                id: sessionId,
                cashAccountId: cashAccountId,
                openedAtUtc: now,
                createdAtUtc: now,
              ),
            );
        return Success(sessionId);
      });
    } on Exception catch (_) {
      return const Failure(CashSessionError.databaseError);
    }
  }

  /// Renvoie la session ouverte pour le compte, s'il en existe une.
  Future<CashSession?> getOpenSession(String cashAccountId) async {
    return _openSessionForAccount(cashAccountId);
  }

  /// Liste les sessions d'un compte, ouvertes d'abord, puis les plus récentes.
  Future<List<CashSessionView>> listSessions(
    String cashAccountId, {
    int? limit,
  }) async {
    final query =
        _db.select(_db.cashSessions).join([
            innerJoin(
              _db.cashAccounts,
              _db.cashAccounts.id.equalsExp(_db.cashSessions.cashAccountId),
            ),
          ])
          ..where(_db.cashSessions.cashAccountId.equals(cashAccountId))
          ..orderBy([
            OrderingTerm.desc(
              _db.cashSessions.closedAtUtc,
              nulls: NullsOrder.first,
            ),
            OrderingTerm.desc(_db.cashSessions.openedAtUtc),
          ]);

    if (limit != null) {
      query.limit(limit);
    }

    final rows = await query.get();
    return rows.map((row) {
      return CashSessionView(
        session: row.readTable(_db.cashSessions),
        account: row.readTable(_db.cashAccounts),
      );
    }).toList();
  }

  /// Calcule le solde attendu d'une session ouverte (solde d'ouverture du compte
  /// + ensemble des écritures du journal jusqu'à la clôture, sans double comptage).
  Future<int?> expectedBalanceForSession(String sessionId) async {
    final session = await (_db.select(
      _db.cashSessions,
    )..where((s) => s.id.equals(sessionId))).getSingleOrNull();
    if (session == null) return null;

    final account = await (_db.select(
      _db.cashAccounts,
    )..where((a) => a.id.equals(session.cashAccountId))).getSingle();
    return account.openingBalanceMinor +
        await _ledgerSumTotal(session.cashAccountId);
  }

  /// Clôture une session ouverte en enregistrant le solde compté,
  /// le solde attendu calculé depuis les écritures, et l'écart.
  Future<AppResult<void, CashSessionError>> closeSession({
    required String sessionId,
    required int countedBalanceMinor,
    String? note,
  }) async {
    final now = TimeUtils.nowUtc();
    try {
      return await _db.transaction(() async {
        final session = await (_db.select(
          _db.cashSessions,
        )..where((s) => s.id.equals(sessionId))).getSingleOrNull();
        if (session == null) {
          return const Failure(CashSessionError.sessionNotFound);
        }
        if (session.closedAtUtc != null) {
          return const Failure(CashSessionError.alreadyClosed);
        }

        final account = await (_db.select(
          _db.cashAccounts,
        )..where((a) => a.id.equals(session.cashAccountId))).getSingle();

        final expectedBalanceMinor =
            account.openingBalanceMinor +
            await _ledgerSumTotal(session.cashAccountId);
        final differenceMinor = countedBalanceMinor - expectedBalanceMinor;

        await _db
            .update(_db.cashSessions)
            .replace(
              session.copyWith(
                closedAtUtc: Value(now),
                expectedBalanceMinor: Value(expectedBalanceMinor),
                countedBalanceMinor: Value(countedBalanceMinor),
                differenceMinor: Value(differenceMinor),
                closureNote: Value(note),
              ),
            );
        return const Success(null);
      });
    } on Exception catch (_) {
      return const Failure(CashSessionError.databaseError);
    }
  }

  Future<int> _ledgerSumTotal(String cashAccountId) async {
    final rows = await (_db.select(
      _db.cashLedgerEntries,
    )..where((e) => e.cashAccountId.equals(cashAccountId))).get();
    return rows.fold<int>(0, (sum, row) => sum + row.amountSignedMinor);
  }

  Future<CashSession?> _openSessionForAccount(String cashAccountId) async {
    return (_db.select(_db.cashSessions)
          ..where(
            (s) =>
                s.cashAccountId.equals(cashAccountId) & s.closedAtUtc.isNull(),
          )
          ..limit(1))
        .getSingleOrNull();
  }
}
