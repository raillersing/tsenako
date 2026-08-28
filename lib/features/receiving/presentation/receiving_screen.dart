// ignore_for_file: type=lint
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/prototype_widgets.dart';
import '../../../core/app_strings.dart';
import '../../../database/app_database.dart';
import '../../catalog/presentation/products_list_screen.dart';
import '../data/stock_receipt_repository.dart';
import 'receiving_controller.dart';
import '../../../app/providers.dart';

class ReceivingScreen extends ConsumerStatefulWidget {
  const ReceivingScreen({super.key});
  @override
  ConsumerState<ReceivingScreen> createState() => _ReceivingScreenState();
}

class _ReceivingScreenState extends ConsumerState<ReceivingScreen> {
  final _doc = TextEditingController();
  @override
  void dispose() { _doc.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(receivingControllerProvider);
    final suppliersAsync = ref.watch(suppliersProvider);
    return Scaffold(
      backgroundColor: ProtoColors.bg,
      body: SafeArea(
        child: suppliersAsync.when(
          data: (suppliers) => _body(context, state, suppliers),
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => const Center(child: Text('Erreur de chargement.')),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'receiving_add_product_fab',
        backgroundColor: ProtoColors.ink,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        onPressed: state.saving ? null : () => _pickProduct(context),
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _body(BuildContext context, ReceivingDraftState state, List<Supplier> suppliers) {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // subnav prototype
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.9), borderRadius: BorderRadius.circular(12), border: Border.all(color: ProtoColors.line)),
          child: Row(children: [GestureDetector(onTap: () => Navigator.of(context).maybePop(), child: Container(width: 32, height: 32, decoration: BoxDecoration(border: Border.all(color: ProtoColors.line), borderRadius: BorderRadius.circular(10)), child: const Icon(Icons.chevron_left, size: 18))), const SizedBox(width: 8), const Text('Réception', style: TextStyle(fontWeight: FontWeight.w700))]),
        ),
        _label('Fournisseur'),
        _SupplierProto(suppliers: suppliers, selectedId: state.supplierId, onChanged: (id) => ref.read(receivingControllerProvider.notifier).setSupplier(id)),
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [_label('N° doc'), TextField(controller: _doc, decoration: _dec('REC-012'), onChanged: (v) => ref.read(receivingControllerProvider.notifier).setDocumentNumber(v), enabled: !state.saving)])),
          const SizedBox(width: 8),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [_label('Date'), _DateProto(value: state.receiptDate, onChanged: (d) => ref.read(receivingControllerProvider.notifier).setReceiptDate(d), enabled: !state.saving)])),
        ]),
        const SizedBox(height: 10),
        if (state.lines.isEmpty)
          Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(border: Border.all(color: ProtoColors.line, style: BorderStyle.solid), borderRadius: BorderRadius.circular(12)), child: const Text('Aucune ligne', textAlign: TextAlign.center, style: TextStyle(color: ProtoColors.muted, fontSize: 12)))
        else
          ...state.lines.asMap().entries.map((e) => Padding(padding: const EdgeInsets.only(bottom: 8), child: _LineProto(index: e.key, line: e.value, state: state))),
        const SizedBox(height: 8),
        SizedBox(width: double.infinity, child: OutlinedButton(onPressed: state.saving ? null : () => _pickProduct(context), style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)), side: const BorderSide(color: ProtoColors.line)), child: const Text('+ Ajouter produit'))),
        const SizedBox(height: 10),
        if (state.error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(state.error!, style: const TextStyle(color: ProtoColors.crit))),
        SizedBox(width: double.infinity, child: FilledButton(onPressed: state.saving ? null : () => _validate(context), style: FilledButton.styleFrom(backgroundColor: ProtoColors.accent, padding: const EdgeInsets.all(14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))), child: state.saving ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Text('Valider →', style: TextStyle(fontWeight: FontWeight.w800)))),
      ],
    );
  }

  Future<void> _pickProduct(BuildContext context) async {
    final p = await Navigator.of(context).push<Product?>(MaterialPageRoute(builder: (_) => const ProductsListScreen(pickerMode: true)));
    if (p == null || !mounted) return;
    ref.read(receivingControllerProvider.notifier).addProduct(p);
  }

  Future<void> _validate(BuildContext context) async {
    final c = ref.read(receivingControllerProvider.notifier);
    final s = ref.read(receivingControllerProvider);
    final store = ref.read(currentStoreProvider).valueOrNull;
    if (store == null) { c.setError('Magasin non configuré.'); return; }
    if (s.lines.isEmpty) { c.setError(AppStrings.receivingEmpty); return; }
    if (s.documentNumber == null || s.documentNumber!.isEmpty) { c.setError(AppStrings.receivingDocumentRequired); return; }
    if (s.receiptDate == null) { c.setError(AppStrings.receivingDateRequired); return; }
    final input = c.buildInput(store.id);
    if (input == null) { c.setError(AppStrings.receivingNoProductSelected); return; }
    c.setSaving(true);
    final result = await ref.read(stockReceiptRepositoryProvider).createReceipt(input);
    if (!context.mounted) return;
    result.when(success: (_) { c.clear(); _doc.clear(); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(AppStrings.receivingSuccess))); }, failure: (e) { c.setSaving(false); final msg = switch (e) { StockReceiptError.emptyReceipt => AppStrings.receivingEmpty, StockReceiptError.documentNumberEmpty => AppStrings.receivingDocumentRequired, StockReceiptError.productNotFound => 'Produit introuvable.', StockReceiptError.quantityInvalid => 'Quantité invalide.', StockReceiptError.expiryRequired => AppStrings.receivingExpiryRequired, StockReceiptError.expiryInvalid => AppStrings.receivingExpiryInvalid, StockReceiptError.duplicateOperation => 'Opération déjà enregistrée.', StockReceiptError.databaseError => 'Erreur enregistrement.' }; c.setError(msg); });
  }
}

Widget _label(String t) => Padding(padding: const EdgeInsets.only(top: 12, bottom: 6), child: Text(t, style: const TextStyle(fontSize: 11, letterSpacing: 0.8, fontWeight: FontWeight.w700, color: ProtoColors.muted)));
InputDecoration _dec(String hint) => InputDecoration(hintText: hint, filled: true, fillColor: Colors.white, contentPadding: const EdgeInsets.all(11), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: ProtoColors.line)), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: ProtoColors.line)));

class _SupplierProto extends StatelessWidget {
  const _SupplierProto({required this.suppliers, required this.selectedId, required this.onChanged});
  final List<Supplier> suppliers;
  final String? selectedId;
  final ValueChanged<String?> onChanged;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(color: Colors.white, border: Border.all(color: ProtoColors.line), borderRadius: BorderRadius.circular(12)),
      child: DropdownButtonHideUnderline(child: DropdownButton<String?>(isExpanded: true, value: selectedId, items: [const DropdownMenuItem<String?>(value: null, child: Text('Aucun')), ...suppliers.map((s) => DropdownMenuItem<String?>(value: s.id, child: Text(s.name)))], onChanged: onChanged)),
    );
  }
}

class _DateProto extends StatelessWidget {
  const _DateProto({required this.value, required this.onChanged, required this.enabled});
  final DateTime? value;
  final ValueChanged<DateTime> onChanged;
  final bool enabled;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: !enabled ? null : () async { final now = DateTime.now(); final p = await showDatePicker(context: context, initialDate: value ?? now, firstDate: DateTime(2000), lastDate: DateTime(now.year + 5)); if (p != null) onChanged(DateTime(p.year, p.month, p.day)); },
      child: Container(padding: const EdgeInsets.all(11), decoration: BoxDecoration(color: Colors.white, border: Border.all(color: ProtoColors.line), borderRadius: BorderRadius.circular(12)), child: Text(value == null ? 'Sélectionner une date' : DateFormat('dd/MM/yyyy').format(value!), style: const TextStyle(fontSize: 13))),
    );
  }
}

class _LineProto extends ConsumerWidget {
  const _LineProto({required this.index, required this.line, required this.state});
  final int index;
  final dynamic line;
  final ReceivingDraftState state;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = line.product as Product;
    final c = ref.read(receivingControllerProvider.notifier);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: ProtoColors.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network('https://picsum.photos/seed/${p.id}/80/80', width: 40, height: 40, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(width: 40, height: 40, color: ProtoColors.lime))), const SizedBox(width: 8), Expanded(child: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700))), GestureDetector(onTap: state.saving ? null : () => c.removeLine(index), child: Container(padding: const EdgeInsets.all(6), decoration: BoxDecoration(border: Border.all(color: ProtoColors.line), shape: BoxShape.circle), child: const Text('✕', style: TextStyle(fontSize: 11))))]),
        const SizedBox(height: 8),
        Row(children: [Expanded(child: TextField(decoration: InputDecoration(labelText: 'Qté', prefixText: '', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), contentPadding: const EdgeInsets.all(10)), controller: TextEditingController(text: (line.quantityScaled / p.quantityScale).toString()), enabled: !state.saving, onChanged: (t) { final v = double.tryParse(t.replaceAll(',', '.')); if (v != null) c.setQuantity(index, (v * p.quantityScale).round()); })), const SizedBox(width: 8), Expanded(child: TextField(decoration: InputDecoration(labelText: 'Coût Ar', prefixText: 'Ar ', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), contentPadding: const EdgeInsets.all(10)), controller: TextEditingController(text: (line.unitCostMinor ~/ 100).toString()), enabled: !state.saving, onChanged: (t) { final v = int.tryParse(t) ?? 0; c.setUnitCost(index, v * 100); }))]),
      ]),
    );
  }
}
