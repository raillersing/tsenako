import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../database/app_database.dart';
import '../data/register_sync_service.dart';

/// Écran gérant d'enrôlement de la caisse Android auprès du serveur local
/// et de supervision de la file durable de synchronisation.
class RegisterEnrollmentScreen extends ConsumerStatefulWidget {
  const RegisterEnrollmentScreen({super.key});

  @override
  ConsumerState<RegisterEnrollmentScreen> createState() =>
      _RegisterEnrollmentScreenState();
}

class _RegisterEnrollmentScreenState
    extends ConsumerState<RegisterEnrollmentScreen> {
  final _serverUrlController = TextEditingController();
  final _tokenController = TextEditingController();

  LocalSyncStatus? _status;
  List<SyncOutboxData> _unacked = const [];
  bool _loading = true;
  bool _busy = false;
  String? _notice;
  String? _error;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _serverUrlController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    try {
      final sync = ref.read(registerSyncServiceProvider);
      final status = await sync.getStatus();
      final unacked = await sync.listUnackedOperations();
      if (!mounted) return;
      if (_serverUrlController.text.isEmpty &&
          (status.serverUrl?.isNotEmpty ?? false)) {
        _serverUrlController.text = status.serverUrl!;
      }
      setState(() {
        _status = status;
        _unacked = unacked;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Impossible de lire l\'état de synchronisation local.';
        _loading = false;
      });
    }
  }

  Future<void> _enrollAndSync() async {
    final url = _serverUrlController.text.trim();
    final token = _tokenController.text.trim();

    if (url.isEmpty ||
        (!url.startsWith('https://') && !url.startsWith('http://'))) {
      setState(() {
        _error =
            'Indique une adresse valide (ex. https://192.168.0.101:8447).';
        _notice = null;
      });
      return;
    }
    if (token.length < 16) {
      setState(() {
        _error =
            'Colle le jeton d\'enrôlement généré sur le PC (écran Caisses & quotas).';
        _notice = null;
      });
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });

    try {
      final sync = ref.read(registerSyncServiceProvider);
      final db = ref.read(databaseProvider);
      final previousSettings = await db.select(db.appSettings).get();
      final prevMap = {for (final r in previousSettings) r.key: r.value};
      final hadConfig =
          (prevMap['register_server_url'] ?? '').isNotEmpty &&
          (prevMap['register_token'] ?? '').isNotEmpty;

      await sync.configureRegister(
        serverBaseUrl: url,
        registerToken: token,
      );
      final report = await sync.syncNow();
      if (!mounted) return;
      if (!report.online || report.errorMessage == 'http_401' || report.errorMessage == 'http_403') {
        // Ne pas écraser silencieusement une configuration fonctionnelle si l'enrôlement échoue.
        if (hadConfig) {
          await db.transaction(() async {
            for (final key in const [
              'register_server_url',
              'register_token',
              'register_store_id',
              'register_id',
              'register_name',
              'register_can_sell_online',
              'register_can_sell_offline',
              'register_offline_expires_at',
              'register_pending_revocation',
              'register_revoked',
              'sync_cursor_version',
              'sync_cursor_id',
            ]) {
              final prev = prevMap[key];
              if (prev != null) {
                await db.into(db.appSettings).insertOnConflictUpdate(
                  AppSettingsCompanion.insert(
                    key: key,
                    value: prev,
                    updatedAtUtc: DateTime.now().toUtc(),
                  ),
                );
              }
            }
          });
        }
        setState(() {
          _error = hadConfig
              ? 'Échec de liaison (${report.errorMessage ?? 'réseau'}) — ancienne configuration conservée.'
              : 'Configuration enregistrée mais serveur local injoignable (${report.errorMessage ?? 'réseau'}). Vérifie le Wi-Fi et le certificat.';
        });
      } else {
        _tokenController.clear();
        setState(() {
          _notice =
              'Caisse reliée et synchronisée : ${report.pulledProducts} produit(s), ${report.pulledQuotas} quota(s) reçus, ${report.ackedCount} vente(s) acquittée(s).';
        });
      }
      await _refresh();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Erreur lors de l\'enrôlement. Vérifie l\'adresse et le jeton.';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _syncNow() async {
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      final report = await ref.read(registerSyncServiceProvider).syncNow();
      if (!mounted) return;
      if (!report.online) {
        setState(() {
          _error =
              'Serveur local inaccessible (${report.errorMessage ?? 'hors ligne'}). Les ventes locales restent en attente.';
        });
      } else {
        setState(() {
          _notice =
              'Synchronisation terminée : ${report.ackedCount} acquittée(s), ${report.pulledProducts} produit(s) mis à jour, ${report.conflictCount} conflit(s), ${report.rejectedCount} rejet(s).';
        });
      }
      await _refresh();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _requeue(String operationId) async {
    await ref.read(registerSyncServiceProvider).requeueRejected(operationId);
    await _syncNow();
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;

    return Scaffold(
      appBar: AppBar(title: const Text('Liaison serveur & synchro')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_error != null)
                  Card(
                    color: Theme.of(context).colorScheme.errorContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ),
                if (_notice != null)
                  Card(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        _notice!,
                        style: TextStyle(
                          color:
                              Theme.of(context).colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'État de cette caisse',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          status?.configured == true
                              ? 'Reliée : ${status!.registerName ?? 'Caisse enregistrée'}'
                              : 'Non reliée au serveur local (mode autonome uniquement)',
                        ),
                        if (status?.configured == true) ...[
                          const SizedBox(height: 4),
                          Text('Serveur : ${status!.serverUrl ?? ''}'),
                          Text(
                            'Droits : ${status.canSellOnline ? 'en ligne OK' : 'en ligne bloqué'} · ${status.canSellOffline ? 'hors ligne OK' : 'hors ligne bloqué'}',
                          ),
                          if (status.pendingRevocation)
                            const Text(
                              'Retrait en attente : nouvelles ventes hors ligne bloquées, rapprochement autorisé.',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          if (status.revoked)
                            const Text(
                              'Caisse révoquée par le gérant.',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          if (status.offlineAuthExpired &&
                              status.canSellOffline)
                            const Text(
                              'Autorisation hors ligne expirée : synchronise sur le Wi-Fi.',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          const SizedBox(height: 6),
                          Text(
                            'File locale : ${status.pendingCount} en attente · ${status.conflictCount} conflit(s) · ${status.rejectedCount} rejet(s)',
                          ),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            onPressed: _busy ? null : _syncNow,
                            icon: const Icon(Icons.sync),
                            label: Text(
                              _busy ? 'Synchronisation…' : 'Synchroniser maintenant',
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Enrôler cette caisse (gérant)',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Sur le PC, ouvre « Caisses & quotas », active une nouvelle caisse puis colle ici l\'adresse HTTPS du serveur et le jeton unique.',
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _serverUrlController,
                          keyboardType: TextInputType.url,
                          decoration: const InputDecoration(
                            labelText: 'Adresse du serveur local',
                            hintText: 'https://192.168.0.101:8447',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _tokenController,
                          obscureText: true,
                          decoration: const InputDecoration(
                            labelText: 'Jeton d\'enrôlement unique',
                            hintText: 'Copié depuis Caisses & quotas sur le PC',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 14),
                        FilledButton(
                          onPressed: _busy ? null : _enrollAndSync,
                          child: Text(
                            _busy ? 'Connexion…' : 'Enrôler et synchroniser',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_unacked.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Opérations non acquittées (${_unacked.length})',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ..._unacked.map(
                    (op) => Card(
                      child: ListTile(
                        title: Text(
                          '${op.entityType.toUpperCase()} · ${op.status}',
                        ),
                        subtitle: Text(
                          'Op : ${op.operationId.substring(0, 8)}… · essais : ${op.attempts}${op.lastError != null ? '\n${op.lastError}' : ''}',
                        ),
                        trailing: op.status == 'rejected'
                            ? TextButton(
                                onPressed: _busy
                                    ? null
                                    : () => _requeue(op.operationId),
                                child: const Text('Relancer'),
                              )
                            : null,
                      ),
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}
