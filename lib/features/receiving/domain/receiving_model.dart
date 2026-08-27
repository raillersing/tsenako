import '../../../core/money.dart';
import '../../../core/quantity.dart';
import '../../../database/app_database.dart';

/// Ligne de saisie d'une réception.
class ReceivingLineInput {
  ReceivingLineInput({
    required this.product,
    required this.quantity,
    required this.unitCost,
    this.lotNumber,
    this.expiryDate,
  });

  final Product product;
  final Quantity quantity;
  final Money unitCost;
  final String? lotNumber;
  final DateTime? expiryDate;

  int get quantityScaled => quantity.scaled;

  int get lineTotalMinor =>
      unitCost.minor * quantityScaled ~/ product.quantityScale;
}

/// Saisie complète d'une réception de stock.
class ReceivingInput {
  ReceivingInput({
    required this.storeId,
    this.supplierId,
    this.documentNumber,
    required this.lines,
    required this.receiptDate,
  });

  final String storeId;
  final String? supplierId;
  final String? documentNumber;
  final DateTime receiptDate;
  final List<ReceivingLineInput> lines;
}
