import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/providers.dart';
import '../../../core/app_strings.dart';
import '../../../database/app_database.dart';
import '../data/cash_session_repository.dart';
import 'close_session_dialog.dart';

/// Écran de gestion des sessions de caisse.
class CashSessionScreen extends ConsumerWidget {
  const CashSessionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accountsAsync = ref.watch(cashAccountsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.cashSessionTitle)),
      body: accountsAsync.when(
        data: (accounts) => _AccountsList(accounts: accounts),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => const Center(child: Text('Erreur de chargement.')),
      ),
    );
  }
}

class _AccountsList extends ConsumerWidget {
  const _AccountsList({required this.accounts});

  final List<CashAccount> accounts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (accounts.isEmpty) {
      return const Center(child: Text(AppStrings.cashSessionNoAccount));
    }

    return ListView.builder(
      itemCount: accounts.length,
      itemBuilder: (context, index) {
        final account = accounts[index];
        final sessionsAsync = ref.watch(
          cashAccountSessionsProvider(account.id),
        );
        return sessionsAsync.when(
          data: (sessions) {
            final open = _openSessionView(sessions);
            return _AccountTile(
              account: account,
              openSession: open?.session,
              onOpen: () => _openSession(context, ref, account.id),
              onClose: open == null
                  ? null
                  : () => _closeSession(
                      context,
                      ref,
                      open.session.id,
                      account.id,
                    ),
            );
          },
          loading: () => const ListTile(
            title: Text('…'),
            trailing: SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
          error: (_, _) => ListTile(
            title: Text(account.name),
            subtitle: const Text('Erreur de chargement.'),
          ),
        );
      },
    );
  }

  CashSessionView? _openSessionView(List<CashSessionView> sessions) {
    if (sessions.isEmpty) return null;
    final first = sessions.first;
    return first.session.closedAtUtc == null ? first : null;
  }

  Future<void> _openSession(
    BuildContext context,
    WidgetRef ref,
    String accountId,
  ) async {
    final repository = ref.read(cashSessionRepositoryProvider);
    final result = await repository.openSession(cashAccountId: accountId);
    if (!context.mounted) return;

    result.when(
      success: (_) {
        ref.invalidate(cashAccountSessionsProvider(accountId));
        _showMessage(context, AppStrings.cashSessionOpenSuccess);
      },
      failure: (error) {
        final message = switch (error) {
          CashSessionError.alreadyOpen => AppStrings.cashSessionAlreadyOpen,
          CashSessionError.noCashAccount => AppStrings.cashSessionNoAccount,
          CashSessionError.databaseError => AppStrings.cashSessionNoAccount,
          _ => AppStrings.cashSessionNoAccount,
        };
        _showMessage(context, message);
      },
    );
  }

  Future<void> _closeSession(
    BuildContext context,
    WidgetRef ref,
    String sessionId,
    String accountId,
  ) async {
    final repository = ref.read(cashSessionRepositoryProvider);
    final expectedBalanceMinor = await repository.expectedBalanceForSession(
      sessionId,
    );
    if (!context.mounted) return;
    if (expectedBalanceMinor == null) {
      _showMessage(context, AppStrings.cashSessionNotFound);
      return;
    }

    final closeResult = await showDialog<CloseSessionResult>(
      context: context,
      builder: (_) =>
          CloseSessionDialog(expectedBalanceMinor: expectedBalanceMinor),
    );
    if (closeResult == null || !context.mounted) return;

    final result = await repository.closeSession(
      sessionId: sessionId,
      countedBalanceMinor: closeResult.countedBalanceMinor,
      note: closeResult.note,
    );
    if (!context.mounted) return;

    result.when(
      success: (_) {
        ref.invalidate(cashAccountSessionsProvider(accountId));
        _showMessage(context, AppStrings.cashSessionCloseSuccess);
      },
      failure: (error) {
        final message = switch (error) {
          CashSessionError.alreadyClosed => AppStrings.cashSessionAlreadyClosed,
          CashSessionError.sessionNotFound => AppStrings.cashSessionNotFound,
          _ => AppStrings.cashSessionNoAccount,
        };
        _showMessage(context, message);
      },
    );
  }

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

class _AccountTile extends StatelessWidget {
  const _AccountTile({
    required this.account,
    required this.openSession,
    required this.onOpen,
    required this.onClose,
  });

  final CashAccount account;
  final CashSession? openSession;
  final VoidCallback onOpen;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('dd/MM/yyyy HH:mm');

    return ListTile(
      title: Text(account.name),
      subtitle: openSession == null
          ? null
          : Text(
              '${AppStrings.cashSessionOpenedAt} '
              '${dateFormat.format(openSession!.openedAtUtc.toLocal())}',
            ),
      trailing: openSession == null
          ? FilledButton.tonal(
              onPressed: onOpen,
              child: const Text(AppStrings.cashSessionOpen),
            )
          : Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Chip(
                  avatar: const Icon(Icons.check_circle_outline),
                  label: Text(AppStrings.cashSessionOpened),
                ),
                FilledButton(
                  onPressed: onClose,
                  child: const Text(AppStrings.cashSessionClose),
                ),
              ],
            ),
    );
  }
}
