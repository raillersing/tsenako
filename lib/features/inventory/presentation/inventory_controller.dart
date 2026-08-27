import 'package:flutter_riverpod/flutter_riverpod.dart';

export '../data/inventory_repository.dart';
import '../data/inventory_repository.dart';

/// État du parcours d'inventaire.
class InventoryState {
  InventoryState({
    this.counts = const [],
    this.currentCount,
    this.isLoading = true,
    this.error,
    this.actionSuccess,
  });

  final List<InventoryCountView> counts;
  final InventoryCountView? currentCount;
  final bool isLoading;
  final String? error;
  final String? actionSuccess;

  InventoryState copyWith({
    List<InventoryCountView>? counts,
    InventoryCountView? currentCount,
    bool? isLoading,
    String? error,
    String? actionSuccess,
  }) {
    return InventoryState(
      counts: counts ?? this.counts,
      currentCount: currentCount ?? this.currentCount,
      isLoading: isLoading ?? this.isLoading,
      error: error ?? this.error,
      actionSuccess: actionSuccess ?? this.actionSuccess,
    );
  }
}

/// Controller du parcours d'inventaire physique.
class InventoryController extends StateNotifier<InventoryState> {
  InventoryController(this._repository, this._storeId)
    : super(InventoryState());

  final InventoryRepository _repository;
  final String _storeId;

  /// Charge la liste des comptages du magasin.
  Future<void> loadCounts() async {
    state = state.copyWith(isLoading: true, error: null, actionSuccess: null);
    final result = await _repository.listCounts(_storeId);
    result.when(
      success: (counts) {
        state = state.copyWith(counts: counts, isLoading: false);
      },
      failure: (_) {
        state = state.copyWith(
          isLoading: false,
          error: 'Erreur lors du chargement des comptages.',
        );
      },
    );
  }

  /// Crée un nouveau comptage à la date du jour.
  Future<InventoryCountView?> createCount() async {
    state = state.copyWith(error: null, actionSuccess: null);
    final result = await _repository.createCount(
      storeId: _storeId,
      countDate: DateTime.now(),
    );
    return result.when(
      success: (count) async {
        await loadCounts();
        return count;
      },
      failure: (_) {
        state = state.copyWith(
          error: 'Erreur lors de la création du comptage.',
        );
        return null;
      },
    );
  }

  /// Charge un comptage pour l'écran de saisie.
  Future<void> loadCount(String countId) async {
    state = state.copyWith(isLoading: true, error: null, actionSuccess: null);
    final result = await _repository.getCount(countId);
    result.when(
      success: (count) {
        state = state.copyWith(currentCount: count, isLoading: false);
      },
      failure: (_) {
        state = state.copyWith(
          isLoading: false,
          error: 'Comptage introuvable.',
        );
      },
    );
  }

  /// Ajoute ou met à jour une ligne de comptage.
  Future<void> addLine({
    required String countId,
    required String productId,
    String? batchId,
    required int countedQuantityScaled,
  }) async {
    state = state.copyWith(error: null, actionSuccess: null);
    final result = await _repository.addLine(
      countId: countId,
      productId: productId,
      batchId: batchId,
      countedQuantityScaled: countedQuantityScaled,
    );
    result.when(
      success: (_) async {
        await loadCount(countId);
      },
      failure: (error) {
        final message = switch (error) {
          InventoryError.countNotFound => 'Comptage introuvable.',
          InventoryError.productNotFound => 'Produit introuvable.',
          InventoryError.alreadyFinalized => 'Le comptage est déjà finalisé.',
          _ => 'Erreur lors de l\'ajout de la ligne.',
        };
        state = state.copyWith(error: message);
      },
    );
  }

  /// Finalise le comptage en cours et crée les ajustements.
  Future<void> finalizeCount(
    String countId, {
    String? reason,
    String? operationId,
  }) async {
    state = state.copyWith(error: null, actionSuccess: null);
    final result = await _repository.finalizeCount(
      countId,
      reason: reason,
      operationId: operationId,
    );
    result.when(
      success: (_) async {
        await loadCount(countId);
        state = state.copyWith(
          actionSuccess: 'Comptage finalisé et ajustements enregistrés.',
        );
      },
      failure: (error) {
        final message = switch (error) {
          InventoryError.countNotFound => 'Comptage introuvable.',
          InventoryError.alreadyFinalized => 'Le comptage est déjà finalisé.',
          InventoryError.negativeReasonRequired =>
            'Un écart négatif nécessite un motif.',
          InventoryError.stockNegativeNotAllowed =>
            'Stock négatif interdit sans dérogation propriétaire.',
          _ => 'Erreur lors de la finalisation du comptage.',
        };
        state = state.copyWith(error: message);
      },
    );
  }
}
