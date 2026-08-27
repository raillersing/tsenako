import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/app_strings.dart';
import '../../../database/app_database.dart';
import 'inventory_controller.dart';

/// Écran de saisie d'un comptage d'inventaire.
class InventoryCountScreen extends ConsumerStatefulWidget {
  const InventoryCountScreen({required this.countId, super.key});

  final String countId;

  @override
  ConsumerState<InventoryCountScreen> createState() =>
      _InventoryCountScreenState();
}

class _InventoryCountScreenState extends ConsumerState<InventoryCountScreen> {
  @override
  void initState() {
    super.initState();
    Future(
      () => ref
          .read(inventoryControllerProvider.notifier)
          .loadCount(widget.countId),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(inventoryControllerProvider);

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.inventoryCountTitle)),
      body: _body(context, state),
      floatingActionButton: state.currentCount?.status == 'draft'
          ? FloatingActionButton(
              onPressed: () => _addLine(context),
              child: const Icon(Icons.add),
            )
          : null,
    );
  }

  Widget _body(BuildContext context, InventoryState state) {
    if (state.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (state.error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
              const SizedBox(height: 16),
              Text(state.error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => ref
                    .read(inventoryControllerProvider.notifier)
                    .loadCount(widget.countId),
                child: const Text(AppStrings.retryButton),
              ),
            ],
          ),
        ),
      );
    }

    final count = state.currentCount;
    if (count == null) {
      return const Center(child: Text('Comptage introuvable.'));
    }

    final isDraft = count.status == 'draft';

    return Column(
      children: [
        if (state.actionSuccess != null)
          MaterialBanner(
            content: Text(state.actionSuccess!),
            actions: [
              TextButton(
                onPressed: () {
                  ref
                      .read(inventoryControllerProvider.notifier)
                      .loadCount(widget.countId);
                },
                child: const Text('OK'),
              ),
            ],
          ),
        Expanded(
          child: count.lines.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.inventory_2_outlined,
                          size: 56,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          AppStrings.inventoryEmpty,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          AppStrings.inventoryEmptySubtitle,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: count.lines.length,
                  itemBuilder: (context, index) {
                    final line = count.lines[index];
                    return _LineTile(line: line, isDraft: isDraft);
                  },
                ),
        ),
        if (isDraft && count.lines.isNotEmpty)
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton.icon(
                onPressed: () => _finalize(context),
                icon: const Icon(Icons.check),
                label: const Text(AppStrings.inventoryFinalize),
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _addLine(BuildContext context) async {
    final product = await showDialog<Product>(
      context: context,
      builder: (_) => const _ProductPickerDialog(),
    );
    if (product == null || !context.mounted) return;

    final quantity = await showDialog<double>(
      context: context,
      builder: (_) => _QuantityDialog(product: product),
    );
    if (quantity == null || !context.mounted) return;

    await ref
        .read(inventoryControllerProvider.notifier)
        .addLine(
          countId: widget.countId,
          productId: product.id,
          countedQuantityScaled: (quantity * product.quantityScale).toInt(),
        );
  }

  Future<void> _finalize(BuildContext context) async {
    final count = ref.read(inventoryControllerProvider).currentCount;
    final hasNegative =
        count?.lines.any((l) => (l.differenceScaled ?? 0) < 0) ?? false;

    String? reason;
    if (hasNegative) {
      reason = await showDialog<String>(
        context: context,
        builder: (_) => const _ReasonDialog(),
      );
      if (reason == null) return;
      if (reason.trim().isEmpty) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(AppStrings.inventoryNegativeReasonRequired),
            ),
          );
        }
        return;
      }
    } else {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text(AppStrings.inventoryFinalize),
          content: const Text(AppStrings.inventoryFinalizeConfirm),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Finaliser'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    if (context.mounted) {
      await ref
          .read(inventoryControllerProvider.notifier)
          .finalizeCount(widget.countId, reason: reason);
    }
  }
}

class _LineTile extends StatelessWidget {
  const _LineTile({required this.line, required this.isDraft});

  final InventoryLineView line;
  final bool isDraft;

  @override
  Widget build(BuildContext context) {
    final expected = line.expectedQuantityScaled ?? 0;
    final counted = line.countedQuantityScaled;
    final diff = line.differenceScaled ?? 0;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: ListTile(
        title: Text(line.productName),
        subtitle: Text(
          'Attendu : ${_display(expected)} — Compté : ${_display(counted)}',
        ),
        trailing: diff == 0
            ? Icon(Icons.check, color: Theme.of(context).colorScheme.primary)
            : Chip(
                label: Text(_signed(diff)),
                backgroundColor: diff > 0
                    ? Theme.of(context).colorScheme.primaryContainer
                    : Theme.of(context).colorScheme.errorContainer,
              ),
      ),
    );
  }

  String _display(int scaled) {
    return scaled.toString();
  }

  String _signed(int value) {
    if (value > 0) return '+$value';
    return value.toString();
  }
}

class _ProductPickerDialog extends ConsumerWidget {
  const _ProductPickerDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final productsState = ref.watch(productsListControllerProvider);

    return AlertDialog(
      title: const Text(AppStrings.inventorySelectProduct),
      content: SizedBox(
        width: double.maxFinite,
        child: productsState.loading
            ? const Center(child: CircularProgressIndicator())
            : productsState.products.isEmpty
            ? const Text('Aucun produit disponible.')
            : ListView.builder(
                shrinkWrap: true,
                itemCount: productsState.products.length,
                itemBuilder: (context, index) {
                  final product = productsState.products[index];
                  return ListTile(
                    title: Text(product.name),
                    subtitle: Text(product.unit),
                    onTap: () => Navigator.of(context).pop(product),
                  );
                },
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
      ],
    );
  }
}

class _QuantityDialog extends StatefulWidget {
  const _QuantityDialog({required this.product});

  final Product product;

  @override
  State<_QuantityDialog> createState() => _QuantityDialogState();
}

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog();

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _controller = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(AppStrings.inventoryReasonTitle),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: const InputDecoration(
          hintText: AppStrings.inventoryReasonHint,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text('Finaliser'),
        ),
      ],
    );
  }
}

class _QuantityDialogState extends State<_QuantityDialog> {
  final _controller = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Quantité comptée (${widget.product.unit})'),
      content: TextField(
        controller: _controller,
        keyboardType: TextInputType.number,
        autofocus: true,
        decoration: const InputDecoration(
          hintText: AppStrings.inventoryQuantityHint,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () {
            final value = double.tryParse(
              _controller.text.replaceAll(',', '.'),
            );
            if (value != null && value >= 0) {
              Navigator.of(context).pop(value);
            }
          },
          child: const Text('OK'),
        ),
      ],
    );
  }
}
