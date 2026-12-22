import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/providers.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/app_strings.dart';
import '../../../database/app_database.dart';
import '../../catalog/presentation/barcode_scanner_screen.dart';
import '../../catalog/presentation/product_form_screen.dart';
import '../../catalog/presentation/products_list_screen.dart';
import '../data/stock_receipt_repository.dart';
import 'receiving_controller.dart';

class ReceivingScreen extends ConsumerStatefulWidget {
  const ReceivingScreen({super.key});
  @override
  ConsumerState<ReceivingScreen> createState() => _ReceivingScreenState();
}

class _ReceivingScreenState extends ConsumerState<ReceivingScreen> {
  final _doc = TextEditingController();
  @override
  void initState() {
    super.initState();
    // Suggestion de n° de document : le caissier n'a pas à inventer une
    // référence, il peut la laisser telle quelle ou la corriger.
    _doc.text = _suggestDocNumber();
  }

  String _suggestDocNumber() {
    final now = DateTime.now();
    final mm = now.month.toString().padLeft(2, '0');
    final dd = now.day.toString().padLeft(2, '0');
    return 'REC-${now.year}$mm$dd';
  }

  @override
  void dispose() {
    _doc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(receivingControllerProvider);
    final suppliersAsync = ref.watch(suppliersProvider);
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: suppliersAsync.when(
          data: (suppliers) => _body(context, state, suppliers),
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => const Center(child: Text('Erreur de chargement.')),
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(14, 8, 14, 12),
        child: SizedBox(
          height: 52,
          child: FilledButton(
            onPressed: state.saving ? null : () => _validate(context),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.primary,
              foregroundColor: Theme.of(context).colorScheme.onPrimary,
            ),
            child: state.saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(
                    'Valider la réception${state.lines.isEmpty ? '' : ' (${state.lines.length})'}',
                  ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'receiving_add_product_fab',
        backgroundColor: TColors.mango,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        onPressed: state.saving ? null : () => _pickProduct(context),
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _body(
    BuildContext context,
    ReceivingDraftState state,
    List<Supplier> suppliers,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final line = isDark ? TColors.nightLine : TColors.line;
    final inkSoft = isDark ? TColors.nightInkSoft : TColors.inkSoft;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: line),
          ),
          child: Row(
            children: [
              IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                tooltip: 'Retour',
                icon: const Icon(Icons.chevron_left),
              ),
              const SizedBox(width: 8),
              const Text(
                'Réception',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
        _label(context, 'Fournisseur'),
        _SupplierProto(
          suppliers: suppliers,
          selectedId: state.supplierId,
          onChanged: (id) =>
              ref.read(receivingControllerProvider.notifier).setSupplier(id),
        ),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _label(context, 'N° doc'),
                  TextField(
                    controller: _doc,
                    decoration: _dec(context, 'REC-012'),
                    onChanged: (v) => ref
                        .read(receivingControllerProvider.notifier)
                        .setDocumentNumber(v),
                    enabled: !state.saving,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _label(context, 'Date'),
                  _DateProto(
                    value: state.receiptDate,
                    onChanged: (d) => ref
                        .read(receivingControllerProvider.notifier)
                        .setReceiptDate(d),
                    enabled: !state.saving,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (state.lines.isEmpty)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              border: Border.all(color: line, style: BorderStyle.solid),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'Aucune ligne',
              textAlign: TextAlign.center,
              style: TextStyle(color: inkSoft, fontSize: 12),
            ),
          )
        else
          ...state.lines.asMap().entries.map(
            (e) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _LineProto(index: e.key),
            ),
          ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            final scan = OutlinedButton.icon(
              onPressed: state.saving ? null : () => _scanProduct(context),
              icon: const Icon(Icons.qr_code_scanner, size: 20),
              label: const Text('Scanner'),
            );
            final add = OutlinedButton.icon(
              onPressed: state.saving ? null : () => _pickProduct(context),
              icon: const Icon(Icons.add),
              label: const Text('Ajouter un produit'),
            );
            if (constraints.maxWidth < 380 ||
                MediaQuery.textScalerOf(context).scale(14) > 19) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [scan, const SizedBox(height: 8), add],
              );
            }
            return Row(
              children: [
                Expanded(child: scan),
                const SizedBox(width: 8),
                Expanded(child: add),
              ],
            );
          },
        ),
        const SizedBox(height: 10),
        if (state.error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              state.error!,
              style: TextStyle(
                color: isDark ? TColors.nightDanger : TColors.danger,
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _pickProduct(BuildContext context) async {
    final p = await Navigator.of(context).push<Product?>(
      MaterialPageRoute(
        builder: (_) => const ProductsListScreen(pickerMode: true),
      ),
    );
    if (p == null || !mounted) return;
    ref.read(receivingControllerProvider.notifier).addProduct(p);
  }

  /// Scan en réception : le code-barres retrouve le produit, la ligne
  /// entre dans le brouillon et il ne reste que la quantité à saisir.
  /// Code inconnu : on ouvre la fiche produit avec le code pré-rattaché,
  /// puis le produit créé rejoint la réception automatiquement.
  Future<void> _scanProduct(BuildContext context) async {
    final result = await Navigator.of(context).push<ScanResult>(
      MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
    );
    if (result == null || !context.mounted) return;

    switch (result) {
      case ScanFoundProduct(:final productId):
        final product = await ref
            .read(productRepositoryProvider)
            .getById(productId);
        if (!context.mounted) return;
        if (product == null || product.archived) {
          _toast(context, 'Produit introuvable ou archivé.');
          return;
        }
        final already = ref
            .read(receivingControllerProvider)
            .lines
            .any((l) => l.product.id == product.id);
        if (already) {
          _toast(context, '${product.name} est déjà dans la réception.');
          return;
        }
        ref.read(receivingControllerProvider.notifier).addProduct(product);
      case ScanUnknownBarcode(:final rawValue):
        // Code inconnu : créer la fiche, le code est déjà rempli.
        final saved = await Navigator.of(context).push<bool>(
          MaterialPageRoute(
            builder: (_) => ProductFormScreen(initialBarcode: rawValue),
          ),
        );
        if (saved != true || !context.mounted) return;
        // Le formulaire ne renvoie pas le produit : on le retrouve par
        // le code qui vient d'être rattaché.
        final store = await ref.read(currentStoreProvider.future);
        if (store == null || !context.mounted) return;
        final created = await ref
            .read(productRepositoryProvider)
            .findByBarcode(store.id, rawValue);
        if (!context.mounted) return;
        if (created != null) {
          ref.read(receivingControllerProvider.notifier).addProduct(created);
        }
      case ScanInvalidBarcode(:final rawValue):
        _toast(
          context,
          rawValue.isEmpty
              ? 'Code-barre invalide ou non standard.'
              : 'Code-barre invalide : $rawValue',
        );
    }
  }

  void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _validate(BuildContext context) async {
    final c = ref.read(receivingControllerProvider.notifier);
    final s = ref.read(receivingControllerProvider);
    final store = ref.read(currentStoreProvider).valueOrNull;
    if (store == null) {
      c.setError('Magasin non configuré.');
      return;
    }
    if (s.lines.isEmpty) {
      c.setError(AppStrings.receivingEmpty);
      return;
    }
    if (s.documentNumber == null || s.documentNumber!.isEmpty) {
      // Champ laissé vide : on génère une référence au lieu de bloquer.
      final generated = _suggestDocNumber();
      _doc.text = generated;
      c.setDocumentNumber(generated);
    }
    if (s.receiptDate == null) {
      c.setError(AppStrings.receivingDateRequired);
      return;
    }
    final input = c.buildInput(store.id);
    if (input == null) {
      c.setError(AppStrings.receivingNoProductSelected);
      return;
    }
    c.setSaving(true);
    final result = await ref
        .read(stockReceiptRepositoryProvider)
        .createReceipt(input);
    if (!context.mounted) return;
    result.when(
      success: (_) {
        c.clear();
        _doc.text = _suggestDocNumber();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(AppStrings.receivingSuccess)),
        );
      },
      failure: (e) {
        c.setSaving(false);
        final msg = switch (e) {
          StockReceiptError.emptyReceipt => AppStrings.receivingEmpty,
          StockReceiptError.documentNumberEmpty =>
            AppStrings.receivingDocumentRequired,
          StockReceiptError.productNotFound => 'Produit introuvable.',
          StockReceiptError.quantityInvalid => 'Quantité invalide.',
          StockReceiptError.expiryRequired =>
            AppStrings.receivingExpiryRequired,
          StockReceiptError.expiryInvalid => AppStrings.receivingExpiryInvalid,
          StockReceiptError.duplicateOperation => 'Opération déjà enregistrée.',
          StockReceiptError.databaseError => 'Erreur enregistrement.',
        };
        c.setError(msg);
      },
    );
  }
}

Widget _label(BuildContext context, String t) => Padding(
  padding: const EdgeInsets.only(top: 12, bottom: 6),
  child: Text(
    t,
    style: TextStyle(
      fontSize: 11,
      letterSpacing: 0.8,
      fontWeight: FontWeight.w700,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  ),
);
InputDecoration _dec(BuildContext context, String hint) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final line = isDark ? TColors.nightLine : TColors.line;
  return InputDecoration(
    hintText: hint,
    filled: true,
    fillColor: Theme.of(context).colorScheme.surface,
    contentPadding: const EdgeInsets.all(11),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: line),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: line),
    ),
  );
}

class _SupplierProto extends StatelessWidget {
  const _SupplierProto({
    required this.suppliers,
    required this.selectedId,
    required this.onChanged,
  });
  final List<Supplier> suppliers;
  final String? selectedId;
  final ValueChanged<String?> onChanged;
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border.all(color: isDark ? TColors.nightLine : TColors.line),
        borderRadius: BorderRadius.circular(12),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          isExpanded: true,
          value: selectedId,
          items: [
            const DropdownMenuItem<String?>(value: null, child: Text('Aucun')),
            ...suppliers.map(
              (s) =>
                  DropdownMenuItem<String?>(value: s.id, child: Text(s.name)),
            ),
          ],
          onChanged: onChanged,
        ),
      ),
    );
  }
}

class _DateProto extends StatelessWidget {
  const _DateProto({
    required this.value,
    required this.onChanged,
    required this.enabled,
  });
  final DateTime? value;
  final ValueChanged<DateTime> onChanged;
  final bool enabled;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: !enabled
          ? null
          : () async {
              final now = DateTime.now();
              final p = await showDatePicker(
                context: context,
                initialDate: value ?? now,
                firstDate: DateTime(2000),
                lastDate: DateTime(now.year + 5),
              );
              if (p != null) onChanged(DateTime(p.year, p.month, p.day));
            },
      child: Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          border: Border.all(
            color: Theme.of(context).brightness == Brightness.dark
                ? TColors.nightLine
                : TColors.line,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          value == null
              ? 'Sélectionner une date'
              : DateFormat('dd/MM/yyyy').format(value!),
          style: const TextStyle(fontSize: 13),
        ),
      ),
    );
  }
}

/// Ligne de réception : les contrôleurs vivent dans un widget stateful (et
/// non dans build) pour que la frappe ne perde ni le focus ni le curseur.
class _LineProto extends ConsumerStatefulWidget {
  const _LineProto({required this.index});
  final int index;
  @override
  ConsumerState<_LineProto> createState() => _LineProtoState();
}

class _LineProtoState extends ConsumerState<_LineProto> {
  late final TextEditingController _qty = TextEditingController();
  late final TextEditingController _cost = TextEditingController();

  @override
  void dispose() {
    _qty.dispose();
    _cost.dispose();
    super.dispose();
  }

  /// Ne réécrit le texte que si la valeur du brouillon a changé au clavier
  /// (ajout/retrait de ligne, reset) : on ne casse jamais la frappe en cours.
  void _syncFromDraft(dynamic line) {
    final p = line.product;
    final qtyText = (line.quantityScaled / p.quantityScale).toString();
    final costText = line.unitCostMinor.toString();
    if (double.tryParse(_qty.text.replaceAll(',', '.')) !=
        double.tryParse(qtyText)) {
      _qty.text = qtyText;
    }
    if ((int.tryParse(_cost.text) ?? 0) != line.unitCostMinor) {
      _cost.text = costText;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(receivingControllerProvider);
    if (widget.index >= state.lines.length) return const SizedBox.shrink();
    final line = state.lines[widget.index];
    _syncFromDraft(line);
    final p = line.product;
    final c = ref.read(receivingControllerProvider.notifier);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: isDark ? TColors.nightLine : TColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: isDark ? TColors.nightSand : TColors.sand,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Text(
                  p.name.isNotEmpty ? p.name[0].toUpperCase() : '·',
                  style: TextStyle(
                    color: isDark ? TColors.lime : TColors.green900,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  p.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                tooltip: 'Retirer cette ligne',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                onPressed: state.saving
                    ? null
                    : () => c.removeLine(widget.index),
                icon: Icon(
                  Icons.close,
                  size: 18,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  readOnly: state.saving,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Qté (${p.unit})',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    contentPadding: const EdgeInsets.all(10),
                  ),
                  controller: _qty,
                  onChanged: (t) {
                    final v = double.tryParse(t.replaceAll(',', '.'));
                    if (v != null) {
                      c.setQuantity(
                        widget.index,
                        (v * p.quantityScale).round(),
                      );
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  readOnly: state.saving,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Coût (Ar)',
                    suffixText: 'Ar',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    contentPadding: const EdgeInsets.all(10),
                  ),
                  controller: _cost,
                  onChanged: (t) {
                    final v = int.tryParse(t.replaceAll(' ', '')) ?? 0;
                    c.setUnitCost(widget.index, v);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
