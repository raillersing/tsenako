import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/theme/tokens.dart';
import '../../../app/widgets/money_text.dart';
import '../data/excel_inventory_parser.dart';
import '../data/inventory_import_service.dart';

/// Point d'entrée de l'import : choix du fichier, puis aperçu.
/// Tout le parcours vit dans un seul écran (machine à états simple) :
/// sélection → aperçu → import → résultat.
class ImportInventoryScreen extends ConsumerStatefulWidget {
  const ImportInventoryScreen({super.key, this.initialResult});

  /// Résultat de parsing pré-chargé : utilisé par les tests pour sauter
  /// le sélecteur de fichiers système, non simulable en widget test.
  final InventoryParseResult? initialResult;

  @override
  ConsumerState<ImportInventoryScreen> createState() =>
      _ImportInventoryScreenState();
}

class _ImportInventoryScreenState extends ConsumerState<ImportInventoryScreen> {
  InventoryParseResult? _result;
  String? _error;
  bool _parsing = false;
  bool _importing = false;
  InventoryImportResult? _imported;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialResult;
    if (initial != null) {
      _result = initial;
      if (initial.isEmpty) {
        _error =
            'Aucune donnée trouvée. Vérifiez que le fichier contient un '
            'tableau avec une ligne d\'en-tête (Nom, Prix de vente…).';
      }
    }
  }

  Future<void> _pickAndParse() async {
    setState(() {
      _parsing = true;
      _error = null;
      _result = null;
      _imported = null;
    });

    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['xlsx'],
      );
      if (file == null) {
        // Sélection annulée : retour à l'écran d'accueil de l'import.
        setState(() => _parsing = false);
        return;
      }

      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        setState(() {
          _parsing = false;
          _error = 'Fichier illisible.';
        });
        return;
      }

      // Le parsing est du pur calcul : en dehors du thread UI pour ne pas
      // figer l'app sur un gros classeur.
      final result = await compute(parseInventoryWorkbook, bytes);
      if (!mounted) return;
      setState(() {
        _parsing = false;
        _result = result;
        if (result.isEmpty) {
          _error =
              'Aucune donnée trouvée. Vérifiez que le fichier contient un '
              'tableau avec une ligne d\'en-tête (Nom, Prix de vente…).';
        }
      });
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _parsing = false;
        _error = 'Impossible de lire ce fichier : $e';
      });
    }
  }

  Future<void> _runImport() async {
    final result = _result;
    if (result == null || _importing) return;
    // On attend la résolution du magasin plutôt que de lire une valeur
    // potentiellement en cours de rechargement (provider autoDispose).
    final store = await ref.read(currentStoreProvider.future);
    if (store == null) {
      setState(() => _error = 'Aucun magasin configuré.');
      return;
    }

    setState(() {
      _importing = true;
      _error = null;
    });

    final service = ref.read(inventoryImportServiceProvider);
    final imported = await service.import(
      storeId: store.id,
      rows: result.rows,
    );
    if (!mounted) return;
    setState(() {
      _importing = false;
      _imported = imported;
      _result = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final imported = _imported;
    return Scaffold(
      appBar: AppBar(title: const Text('Importer un inventaire')),
      body: SafeArea(
        child: _parsing
            ? const Center(child: CircularProgressIndicator())
            : imported != null
            ? _ResultView(
                imported: imported,
                onFinish: () => Navigator.of(context).pop(),
              )
            : _result != null && _result!.isNotEmpty
            ? _PreviewView(
                result: _result!,
                importing: _importing,
                onConfirm: _runImport,
                onCancel: () => setState(() => _result = null),
              )
            : _StartView(error: _error, onPick: _pickAndParse),
      ),
    );
  }
}

/// Écran 1 : explication du format + bouton de sélection.
class _StartView extends StatelessWidget {
  const _StartView({required this.error, required this.onPick});

  final String? error;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? TColors.nightCard : TColors.paper;
    final line = isDark ? TColors.nightLine : TColors.line;
    final inkSoft = isDark ? TColors.nightInkSoft : TColors.inkSoft;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(TRadius.card),
            border: Border.all(color: line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Votre fichier Excel',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
              ),
              const SizedBox(height: 8),
              Text(
                "Choisissez un fichier .xlsx dont la première ligne contient "
                "les titres de colonnes. L'ordre des colonnes est libre.",
                style: TextStyle(color: inkSoft, height: 1.4),
              ),
              const SizedBox(height: 12),
              const _ColumnHelp(
                icon: Icons.check_circle_outline,
                label: 'Nom du produit',
                required: true,
              ),
              const _ColumnHelp(
                icon: Icons.check_circle_outline,
                label: 'Prix de vente (Ar)',
                required: true,
              ),
              const _ColumnHelp(
                icon: Icons.radio_button_unchecked,
                label: 'Code • Catégorie • Unité (kg, L, bte…)',
              ),
              const _ColumnHelp(
                icon: Icons.radio_button_unchecked,
                label: 'Code-barres (EAN) — pour vendre au scan',
              ),
              const _ColumnHelp(
                icon: Icons.radio_button_unchecked,
                label:
                    "Prix d'achat • Quantité • Stock minimum • Date de péremption (DLC)",
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        if (error != null) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? TColors.nightDangerBg : TColors.dangerBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: (isDark ? TColors.nightDanger : TColors.danger)
                    .withValues(alpha: 0.4),
              ),
            ),
            child: Text(
              error!,
              style: TextStyle(
                color: isDark ? TColors.nightDanger : TColors.danger,
                height: 1.4,
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
        FilledButton.icon(
          onPressed: onPick,
          style: FilledButton.styleFrom(
            backgroundColor: TColors.green900,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(56),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(TRadius.button),
            ),
          ),
          icon: const Icon(Icons.upload_file),
          label: const Text('Choisir un fichier Excel'),
        ),
      ],
    );
  }
}

class _ColumnHelp extends StatelessWidget {
  const _ColumnHelp({required this.icon, required this.label, this.required = false});

  final IconData icon;
  final String label;
  final bool required;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(
            icon,
            size: 16,
            color: isDark ? TColors.lime : TColors.green700,
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(label, style: const TextStyle(fontSize: 13))),
          if (required)
            Text(
              'obligatoire',
              style: TextStyle(
                fontSize: 12,
                color: isDark ? TColors.nightInkSoft : TColors.inkSoft,
              ),
            ),
        ],
      ),
    );
  }
}

/// Écran 2 : aperçu ligne par ligne avant d'écrire quoi que ce soit.
class _PreviewView extends StatelessWidget {
  const _PreviewView({
    required this.result,
    required this.importing,
    required this.onConfirm,
    required this.onCancel,
  });

  final InventoryParseResult result;
  final bool importing;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${result.validCount} produits valides'
                  '${result.errorCount > 0 ? ', ${result.errorCount} à corriger' : ''}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
              TextButton(
                onPressed: importing ? null : onCancel,
                child: const Text('Changer de fichier'),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: result.rows.length,
            itemBuilder: (context, index) {
              final row = result.rows[index];
              return _RowTile(row: row);
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            onPressed: (importing || result.validCount == 0) ? null : onConfirm,
            style: FilledButton.styleFrom(
              backgroundColor: TColors.green700,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(56),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(TRadius.button),
              ),
            ),
            child: importing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(
                    result.errorCount == 0
                        ? 'Importer ${result.validCount} produits'
                        : 'Importer ${result.validCount} produits (ignorer '
                              '${result.errorCount} erreurs)',
                  ),
          ),
        ),
      ],
    );
  }
}

class _RowTile extends StatelessWidget {
  const _RowTile({required this.row});

  final InventoryRow row;

  @override
  Widget build(BuildContext context) {
    final error = row.error;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dangerColor = isDark ? TColors.nightDanger : TColors.danger;
    final okColor = isDark ? TColors.lime : TColors.green700;
    final line = isDark ? TColors.nightLine : TColors.line;
    final inkSoft = isDark ? TColors.nightInkSoft : TColors.inkSoft;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: error != null ? dangerColor.withValues(alpha: 0.5) : line,
        ),
      ),
      child: Row(
        children: [
          Icon(
            error != null ? Icons.error_outline : Icons.check_circle_outline,
            size: 20,
            color: error != null ? dangerColor : okColor,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.name.isEmpty ? 'Ligne ${row.lineNumber}' : row.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                if (error != null)
                  Text(
                    error,
                    style: TextStyle(color: dangerColor, fontSize: 12),
                  )
                else
                  Text(
                    [
                      formatMoneyAr(row.salePriceMinor),
                      if (row.quantity > 0)
                        '${row.quantity.toStringAsFixed(row.quantity.truncateToDouble() == row.quantity ? 0 : 2)} ${row.unit.isEmpty ? 'pc' : row.unit}',
                      if (row.categoryName != null) row.categoryName!,
                      if (row.expiryDate != null)
                        'DLC ${DateFormat('dd/MM/yyyy').format(row.expiryDate!)}',
                      if (row.barcodes.isNotEmpty) row.barcodes.join(' / '),
                    ].join(' • '),
                    style: TextStyle(
                      fontSize: 12,
                      color: inkSoft,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Écran 3 : bilan de l'import.
class _ResultView extends StatelessWidget {
  const _ResultView({required this.imported, required this.onFinish});

  final InventoryImportResult imported;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final line = isDark ? TColors.nightLine : TColors.line;
    final cardBg = isDark ? TColors.nightCard : TColors.paper;
    final inkSoft = isDark ? TColors.nightInkSoft : TColors.inkSoft;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Icon(
          Icons.check_circle_rounded,
          size: 56,
          color: isDark ? TColors.lime : TColors.green600,
        ),
        const SizedBox(height: 12),
        Text(
          'Import terminé',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${imported.productsCreated} produits créés'
          '${imported.categoriesCreated > 0 ? ', ${imported.categoriesCreated} catégories créées' : ''}'
          '${imported.stockLinesCreated > 0 ? ', ${imported.stockLinesCreated} stocks initiaux enregistrés' : ''}',
          textAlign: TextAlign.center,
          style: TextStyle(color: inkSoft),
        ),
        const SizedBox(height: 24),
        if (imported.skipped.isNotEmpty) ...[
          Text(
            'Lignes non importées (${imported.skipped.length})',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final message in imported.skipped.take(20))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      message,
                      style: const TextStyle(fontSize: 12, height: 1.3),
                    ),
                  ),
                if (imported.skipped.length > 20)
                  Text(
                    '… et ${imported.skipped.length - 20} autres.',
                    style: TextStyle(fontSize: 12, color: inkSoft),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 24),
        ],
        FilledButton(
          onPressed: onFinish,
          style: FilledButton.styleFrom(
            backgroundColor: TColors.green900,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(56),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(TRadius.button),
            ),
          ),
          child: const Text('Terminé'),
        ),
      ],
    );
  }
}