import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/money.dart';
import '../../../core/quantity.dart';
import '../../../database/app_database.dart';
import '../domain/receiving_model.dart';

/// Ligne de brouillon d'une réception.
class ReceivingDraftLine {
  ReceivingDraftLine({
    required this.product,
    required this.quantityScaled,
    required this.unitCostMinor,
    this.lotNumber,
    this.expiryDate,
  });

  final Product product;
  final int quantityScaled;
  final int unitCostMinor;
  final String? lotNumber;
  final DateTime? expiryDate;
}

/// État du brouillon de réception.
class ReceivingDraftState {
  const ReceivingDraftState({
    this.lines = const [],
    this.supplierId,
    this.documentNumber,
    this.receiptDate,
    this.saving = false,
    this.error,
  });

  final List<ReceivingDraftLine> lines;
  final String? supplierId;
  final String? documentNumber;
  final DateTime? receiptDate;
  final bool saving;
  final String? error;

  bool get isEmpty => lines.isEmpty;

  int get totalLinesMinor {
    return lines.fold(0, (sum, line) {
      final lineTotal =
          line.unitCostMinor *
          line.quantityScaled ~/
          line.product.quantityScale;
      return sum + lineTotal;
    });
  }

  ReceivingDraftState copyWith({
    List<ReceivingDraftLine>? lines,
    String? supplierId,
    String? documentNumber,
    DateTime? receiptDate,
    bool? saving,
    String? error,
    bool clearError = false,
  }) {
    return ReceivingDraftState(
      lines: lines ?? this.lines,
      supplierId: supplierId ?? this.supplierId,
      documentNumber: documentNumber ?? this.documentNumber,
      receiptDate: receiptDate ?? this.receiptDate,
      saving: saving ?? this.saving,
      error: clearError ? null : error ?? this.error,
    );
  }
}

/// Controller du brouillon de réception de stock.
class ReceivingController extends StateNotifier<ReceivingDraftState> {
  ReceivingController() : super(const ReceivingDraftState());

  /// Définit le fournisseur.
  void setSupplier(String? supplierId) {
    state = state.copyWith(supplierId: supplierId, clearError: true);
  }

  /// Définit le numéro de document.
  void setDocumentNumber(String value) {
    state = state.copyWith(
      documentNumber: value.trim().isEmpty ? null : value.trim(),
      clearError: true,
    );
  }

  /// Définit la date de réception.
  void setReceiptDate(DateTime value) {
    state = state.copyWith(receiptDate: value, clearError: true);
  }

  /// Ajoute une ligne de produit au brouillon.
  void addProduct(Product product) {
    if (product.archived) return;
    final existingIndex = state.lines.indexWhere(
      (line) => line.product.id == product.id,
    );
    if (existingIndex == -1) {
      final newLines = List<ReceivingDraftLine>.from(state.lines)
        ..add(
          ReceivingDraftLine(
            product: product,
            quantityScaled: product.quantityScale,
            unitCostMinor: 0,
          ),
        );
      state = state.copyWith(lines: newLines, clearError: true);
    }
  }

  /// Supprime une ligne.
  void removeLine(int index) {
    if (!_validIndex(index)) return;
    final newLines = List<ReceivingDraftLine>.from(state.lines)
      ..removeAt(index);
    state = state.copyWith(lines: newLines, clearError: true);
  }

  /// Met à jour la quantité d'une ligne (en unité mineure).
  void setQuantity(int index, int quantityScaled) {
    if (!_validIndex(index)) return;
    if (quantityScaled <= 0) {
      removeLine(index);
      return;
    }
    final newLines = List<ReceivingDraftLine>.from(state.lines);
    final updated = ReceivingDraftLine(
      product: newLines[index].product,
      quantityScaled: quantityScaled,
      unitCostMinor: newLines[index].unitCostMinor,
      lotNumber: newLines[index].lotNumber,
      expiryDate: newLines[index].expiryDate,
    );
    newLines[index] = updated;
    state = state.copyWith(lines: newLines, clearError: true);
  }

  /// Met à jour le coût unitaire d'une ligne (en unité mineure).
  void setUnitCost(int index, int unitCostMinor) {
    if (!_validIndex(index)) return;
    final newLines = List<ReceivingDraftLine>.from(state.lines);
    final updated = ReceivingDraftLine(
      product: newLines[index].product,
      quantityScaled: newLines[index].quantityScaled,
      unitCostMinor: unitCostMinor,
      lotNumber: newLines[index].lotNumber,
      expiryDate: newLines[index].expiryDate,
    );
    newLines[index] = updated;
    state = state.copyWith(lines: newLines, clearError: true);
  }

  /// Met à jour le numéro de lot d'une ligne.
  void setLotNumber(int index, String? value) {
    if (!_validIndex(index)) return;
    final newLines = List<ReceivingDraftLine>.from(state.lines);
    final updated = ReceivingDraftLine(
      product: newLines[index].product,
      quantityScaled: newLines[index].quantityScaled,
      unitCostMinor: newLines[index].unitCostMinor,
      lotNumber: value?.trim().isEmpty == true ? null : value?.trim(),
      expiryDate: newLines[index].expiryDate,
    );
    newLines[index] = updated;
    state = state.copyWith(lines: newLines, clearError: true);
  }

  /// Met à jour la date de péremption d'une ligne.
  void setExpiryDate(int index, DateTime? value) {
    if (!_validIndex(index)) return;
    final newLines = List<ReceivingDraftLine>.from(state.lines);
    final updated = ReceivingDraftLine(
      product: newLines[index].product,
      quantityScaled: newLines[index].quantityScaled,
      unitCostMinor: newLines[index].unitCostMinor,
      lotNumber: newLines[index].lotNumber,
      expiryDate: value,
    );
    newLines[index] = updated;
    state = state.copyWith(lines: newLines, clearError: true);
  }

  /// Incrémente la quantité d'une ligne d'une unité de référence produit.
  void incrementQuantity(int index) {
    if (!_validIndex(index)) return;
    final line = state.lines[index];
    setQuantity(index, line.quantityScaled + line.product.quantityScale);
  }

  /// Décrémente la quantité d'une ligne d'une unité de référence produit.
  void decrementQuantity(int index) {
    if (!_validIndex(index)) return;
    final line = state.lines[index];
    final newQuantity = line.quantityScaled - line.product.quantityScale;
    if (newQuantity <= 0) {
      removeLine(index);
    } else {
      setQuantity(index, newQuantity);
    }
  }

  /// Vide le brouillon.
  void clear() {
    state = const ReceivingDraftState();
  }

  /// Définit un message d'erreur.
  void setError(String message) {
    state = state.copyWith(error: message);
  }

  /// Active ou désactive l'état de sauvegarde.
  void setSaving(bool saving) {
    state = state.copyWith(saving: saving);
  }

  /// Renvoie un [ReceivingInput] si le brouillon est valide, sinon null.
  ReceivingInput? buildInput(String storeId) {
    if (state.lines.isEmpty) return null;
    final documentNumber = state.documentNumber;
    if (documentNumber == null || documentNumber.isEmpty) return null;
    final receiptDate = state.receiptDate;
    if (receiptDate == null) return null;

    final lines = state.lines.map((draft) {
      final quantity = Quantity.fromScaled(draft.quantityScaled);
      final unitCost = Money.fromMinor(draft.unitCostMinor);
      if (quantity == null || unitCost == null) return null;
      return ReceivingLineInput(
        product: draft.product,
        quantity: quantity,
        unitCost: unitCost,
        lotNumber: draft.lotNumber,
        expiryDate: draft.expiryDate,
      );
    }).toList();

    if (lines.any((line) => line == null)) return null;

    return ReceivingInput(
      storeId: storeId,
      supplierId: state.supplierId,
      documentNumber: documentNumber,
      receiptDate: receiptDate,
      lines: lines.cast<ReceivingLineInput>(),
    );
  }

  bool _validIndex(int index) => index >= 0 && index < state.lines.length;
}
