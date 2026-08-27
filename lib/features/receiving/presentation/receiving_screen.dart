import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/providers.dart';
import '../../../core/app_strings.dart';
import '../../../core/money.dart';
import '../../../database/app_database.dart';
import '../../catalog/presentation/products_list_screen.dart';
import '../data/stock_receipt_repository.dart';
import 'receiving_controller.dart';

/// Écran de réception de stock.
class ReceivingScreen extends ConsumerStatefulWidget {
  const ReceivingScreen({super.key});

  @override
  ConsumerState<ReceivingScreen> createState() => _ReceivingScreenState();
}

class _ReceivingScreenState extends ConsumerState<ReceivingScreen> {
  final _documentController = TextEditingController();

  @override
  void dispose() {
    _documentController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(receivingControllerProvider);
    final suppliersAsync = ref.watch(suppliersProvider);

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.receivingTitle)),
      body: suppliersAsync.when(
        data: (suppliers) => _buildBody(context, state, suppliers),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => const Center(child: Text('Erreur de chargement.')),
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'receiving_add_product_fab',
        onPressed: state.saving ? null : () => _pickProduct(context),
        tooltip: AppStrings.receivingAddProduct,
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    ReceivingDraftState state,
    List<Supplier> suppliers,
  ) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SupplierDropdown(
            suppliers: suppliers,
            selectedId: state.supplierId,
            onChanged: (id) =>
                ref.read(receivingControllerProvider.notifier).setSupplier(id),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _documentController,
            decoration: const InputDecoration(
              labelText: AppStrings.receivingDocumentNumberLabel,
              border: OutlineInputBorder(),
            ),
            textInputAction: TextInputAction.next,
            enabled: !state.saving,
            onChanged: (value) => ref
                .read(receivingControllerProvider.notifier)
                .setDocumentNumber(value),
          ),
          const SizedBox(height: 16),
          _DatePickerField(
            value: state.receiptDate,
            onChanged: (date) => ref
                .read(receivingControllerProvider.notifier)
                .setReceiptDate(date),
            enabled: !state.saving,
          ),
          const SizedBox(height: 16),
          if (state.lines.isEmpty)
            const Expanded(
              child: Center(
                child: Text(
                  AppStrings.receivingEmpty,
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else
            Expanded(child: _LinesList(state: state)),
          if (state.error != null) ...[
            Text(
              state.error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            const SizedBox(height: 8),
          ],
          SizedBox(
            height: 56,
            child: FilledButton(
              onPressed: state.saving ? null : () => _validate(context),
              child: state.saving
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text(AppStrings.receivingValidateButton),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickProduct(BuildContext context) async {
    final product = await Navigator.of(context).push<Product?>(
      MaterialPageRoute(
        builder: (_) => const ProductsListScreen(pickerMode: true),
      ),
    );
    if (product == null || !mounted) return;
    ref.read(receivingControllerProvider.notifier).addProduct(product);
  }

  Future<void> _validate(BuildContext context) async {
    final controller = ref.read(receivingControllerProvider.notifier);
    final state = ref.read(receivingControllerProvider);
    final storeAsync = ref.read(currentStoreProvider);
    final store = storeAsync.valueOrNull;
    if (store == null) {
      controller.setError('Magasin non configuré.');
      return;
    }

    if (state.lines.isEmpty) {
      controller.setError(AppStrings.receivingEmpty);
      return;
    }
    if (state.documentNumber == null || state.documentNumber!.isEmpty) {
      controller.setError(AppStrings.receivingDocumentRequired);
      return;
    }
    if (state.receiptDate == null) {
      controller.setError(AppStrings.receivingDateRequired);
      return;
    }

    final input = controller.buildInput(store.id);
    if (input == null) {
      controller.setError(AppStrings.receivingNoProductSelected);
      return;
    }

    controller.setSaving(true);
    final result = await ref
        .read(stockReceiptRepositoryProvider)
        .createReceipt(input);
    if (!context.mounted) return;

    result.when(
      success: (_) {
        controller.clear();
        _documentController.clear();
        _showMessage(context, AppStrings.receivingSuccess);
      },
      failure: (error) {
        controller.setSaving(false);
        final message = switch (error) {
          StockReceiptError.emptyReceipt => AppStrings.receivingEmpty,
          StockReceiptError.documentNumberEmpty =>
            AppStrings.receivingDocumentRequired,
          StockReceiptError.productNotFound => 'Produit introuvable.',
          StockReceiptError.quantityInvalid => 'Quantité invalide.',
          StockReceiptError.expiryRequired =>
            AppStrings.receivingExpiryRequired,
          StockReceiptError.expiryInvalid => AppStrings.receivingExpiryInvalid,
          StockReceiptError.duplicateOperation => 'Opération déjà enregistrée.',
          StockReceiptError.databaseError =>
            'Erreur lors de l\'enregistrement.',
        };
        controller.setError(message);
      },
    );
  }

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

class _SupplierDropdown extends StatelessWidget {
  const _SupplierDropdown({
    required this.suppliers,
    required this.selectedId,
    required this.onChanged,
  });

  final List<Supplier> suppliers;
  final String? selectedId;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final items = [
      const DropdownMenuItem<String?>(value: null, child: Text('Aucun')),
      ...suppliers.map(
        (s) => DropdownMenuItem<String?>(value: s.id, child: Text(s.name)),
      ),
    ];

    return InputDecorator(
      decoration: const InputDecoration(
        labelText: AppStrings.receivingSupplierLabel,
        border: OutlineInputBorder(),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          isExpanded: true,
          value: selectedId,
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }
}

class _DatePickerField extends StatelessWidget {
  const _DatePickerField({
    required this.value,
    required this.onChanged,
    required this.enabled,
  });

  final DateTime? value;
  final ValueChanged<DateTime> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('dd/MM/yyyy');

    return InkWell(
      onTap: enabled
          ? () async {
              final now = DateTime.now();
              final picked = await showDatePicker(
                context: context,
                initialDate: value ?? now,
                firstDate: DateTime(2000),
                lastDate: DateTime(now.year + 5),
              );
              if (picked != null) {
                onChanged(DateTime(picked.year, picked.month, picked.day));
              }
            }
          : null,
      child: InputDecorator(
        decoration: const InputDecoration(
          labelText: AppStrings.receivingDateLabel,
          border: OutlineInputBorder(),
        ),
        child: Text(
          value == null ? 'Sélectionner une date' : dateFormat.format(value!),
        ),
      ),
    );
  }
}

class _LinesList extends ConsumerWidget {
  const _LinesList({required this.state});

  final ReceivingDraftState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(receivingControllerProvider.notifier);

    return ListView.builder(
      itemCount: state.lines.length,
      itemBuilder: (context, index) {
        final line = state.lines[index];
        final product = line.product;

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        product.name,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: state.saving
                          ? null
                          : () => controller.removeLine(index),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _QuantityField(
                        scale: product.quantityScale,
                        value: line.quantityScaled,
                        onChanged: (value) =>
                            controller.setQuantity(index, value),
                        enabled: !state.saving,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _UnitCostField(
                        value: line.unitCostMinor,
                        onChanged: (value) =>
                            controller.setUnitCost(index, value),
                        enabled: !state.saving,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  decoration: const InputDecoration(
                    labelText: AppStrings.receivingLotLabel,
                    border: OutlineInputBorder(),
                  ),
                  enabled: !state.saving,
                  onChanged: (value) => controller.setLotNumber(index, value),
                ),
                if (product.trackExpiry) ...[
                  const SizedBox(height: 8),
                  _DatePickerField(
                    value: line.expiryDate,
                    onChanged: (date) => controller.setExpiryDate(index, date),
                    enabled: !state.saving,
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  'Total ligne : ${Money.formatMinor(line.unitCostMinor * line.quantityScaled ~/ product.quantityScale)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _QuantityField extends StatelessWidget {
  const _QuantityField({
    required this.scale,
    required this.value,
    required this.onChanged,
    required this.enabled,
  });

  final int scale;
  final int value;
  final ValueChanged<int> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final display = QuantityDisplay(scaled: value, scale: scale).displayValue;

    return TextField(
      decoration: InputDecoration(
        labelText: AppStrings.receivingQuantityLabel,
        border: const OutlineInputBorder(),
        helperText: scale == 1
            ? 'Unités'
            : '1 = ${QuantityDisplay(scaled: scale, scale: scale).displayValue}',
      ),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
      enabled: enabled,
      controller: TextEditingController(text: display),
      onChanged: (text) {
        final parsed = double.tryParse(text.replaceAll(',', '.'))?.toDouble();
        if (parsed != null) {
          onChanged((parsed * scale).round());
        }
      },
    );
  }
}

class _UnitCostField extends StatelessWidget {
  const _UnitCostField({
    required this.value,
    required this.onChanged,
    required this.enabled,
  });

  final int value;
  final ValueChanged<int> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return TextField(
      decoration: const InputDecoration(
        labelText: AppStrings.receivingUnitCostLabel,
        prefixText: 'Ar ',
        border: OutlineInputBorder(),
      ),
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      enabled: enabled,
      controller: TextEditingController(text: (value ~/ 100).toString()),
      onChanged: (text) {
        final parsed = int.tryParse(text) ?? 0;
        onChanged(parsed * 100);
      },
    );
  }
}

class QuantityDisplay {
  QuantityDisplay({required this.scaled, required this.scale});

  final int scaled;
  final int scale;

  String get displayValue {
    if (scale == 1) return scaled.toString();
    final value = scaled / scale;
    if (value == value.roundToDouble()) return value.toStringAsFixed(0);
    return value.toStringAsFixed(2);
  }
}
