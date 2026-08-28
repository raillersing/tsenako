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
      backgroundColor: const Color(0xFFFCFCF9),
      appBar: AppBar(backgroundColor: Colors.white, surfaceTintColor: Colors.white, title: const Text('Inventaire', style: TextStyle(fontFamily: 'Fraunces', fontWeight: FontWeight.w900)), centerTitle: false),
      body: _body(context, state),
      floatingActionButton: FloatingActionButton.extended(backgroundColor: const Color(0xFF0A0F1E), foregroundColor: Colors.white, onPressed: () => _createCount(context), icon: const Icon(Icons.add), label: const Text('Nouveau comptage')),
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

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFEAE8E0))),
      child: ListTile(
        leading: Container(width: 36, height: 36, decoration: BoxDecoration(color: isFinalized ? const Color(0xFFEAF7EF) : const Color(0xFFFFF7ED), borderRadius: BorderRadius.circular(10)), child: Icon(isFinalized ? Icons.check_circle : Icons.edit, color: isFinalized ? const Color(0xFF0B6B4D) : const Color(0xFF9A5A0A), size: 18)),
        title: Text('Comptage du $date', style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text('${count.lines.length} produit(s)', style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
        trailing: Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: isFinalized ? const Color(0xFFEAF7EF) : const Color(0xFFFFF7ED), borderRadius: BorderRadius.circular(999)), child: Text(isFinalized ? 'Finalisé' : 'Brouillon', style: TextStyle(fontSize: 11, color: isFinalized ? const Color(0xFF0B6B4D) : const Color(0xFF9A5A0A), fontWeight: FontWeight.w700))),
        onTap: onTap,
      ),
    );
  }
}
