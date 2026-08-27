import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/app_strings.dart';
import 'inventory_controller.dart';
import 'inventory_count_screen.dart';

/// Écran de liste des comptages d'inventaire.
class InventoryScreen extends ConsumerStatefulWidget {
  const InventoryScreen({super.key});

  @override
  ConsumerState<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends ConsumerState<InventoryScreen> {
  @override
  void initState() {
    super.initState();
    Future(() => ref.read(inventoryControllerProvider.notifier).loadCounts());
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(inventoryControllerProvider);

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.inventoryTitle)),
      body: _body(context, state),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _createCount(context),
        icon: const Icon(Icons.add),
        label: const Text(AppStrings.inventoryNewCount),
      ),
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
                onPressed: () =>
                    ref.read(inventoryControllerProvider.notifier).loadCounts(),
                child: const Text(AppStrings.retryButton),
              ),
            ],
          ),
        ),
      );
    }

    if (state.counts.isEmpty) {
      return Center(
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
      );
    }

    return RefreshIndicator(
      onRefresh: () =>
          ref.read(inventoryControllerProvider.notifier).loadCounts(),
      child: ListView.builder(
        itemCount: state.counts.length,
        itemBuilder: (context, index) {
          final count = state.counts[index];
          return _CountTile(
            count: count,
            onTap: () => _openCount(context, count.id),
          );
        },
      ),
    );
  }

  Future<void> _createCount(BuildContext context) async {
    final controller = ref.read(inventoryControllerProvider.notifier);
    final count = await controller.createCount();
    if (count != null && context.mounted) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => InventoryCountScreen(countId: count.id),
        ),
      );
      controller.loadCounts();
    }
  }

  Future<void> _openCount(BuildContext context, String countId) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => InventoryCountScreen(countId: countId)),
    );
    ref.read(inventoryControllerProvider.notifier).loadCounts();
  }
}

class _CountTile extends StatelessWidget {
  const _CountTile({required this.count, required this.onTap});

  final InventoryCountView count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isFinalized = count.status == 'finalized';
    final date =
        '${count.countDate.day.toString().padLeft(2, '0')}/'
        '${count.countDate.month.toString().padLeft(2, '0')}/'
        '${count.countDate.year}';

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: ListTile(
        leading: Icon(
          isFinalized ? Icons.check_circle : Icons.edit,
          color: isFinalized
              ? Theme.of(context).colorScheme.primary
              : Theme.of(context).colorScheme.tertiary,
        ),
        title: Text('Comptage du $date'),
        subtitle: Text('${count.lines.length} produit(s)'),
        trailing: Chip(
          label: Text(isFinalized ? 'Finalisé' : 'Brouillon'),
          backgroundColor: isFinalized
              ? Theme.of(context).colorScheme.primaryContainer
              : Theme.of(context).colorScheme.tertiaryContainer,
        ),
        onTap: onTap,
      ),
    );
  }
}
