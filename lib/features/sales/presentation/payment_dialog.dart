import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/app_strings.dart';
import '../../../core/money.dart';
import '../../../database/app_database.dart';

/// Résultat d'un paiement.
class PaymentResult {
  const PaymentResult({
    required this.cashAccountId,
    required this.tenderedMinor,
  });

  final String cashAccountId;
  final int tenderedMinor;
}

/// Dialogue de paiement comptant.
class PaymentDialog extends StatefulWidget {
  const PaymentDialog({
    super.key,
    required this.totalMinor,
    required this.cashAccounts,
  });

  final int totalMinor;
  final List<CashAccount> cashAccounts;

  @override
  State<PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<PaymentDialog> {
  late CashAccount? _selectedAccount;
  final _amountController = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    _selectedAccount = widget.cashAccounts.isNotEmpty
        ? widget.cashAccounts.first
        : null;
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  int? get _parsedAmount {
    final cleaned = _amountController.text.replaceAll(RegExp(r'\s+'), '');
    return int.tryParse(cleaned);
  }

  bool get _isValid {
    final amount = _parsedAmount;
    if (_selectedAccount == null) return false;
    if (amount == null) return false;
    return amount >= widget.totalMinor;
  }

  @override
  Widget build(BuildContext context) {
    final total = Money.fromMinor(widget.totalMinor)!.format('MGA');
    final change = _parsedAmount != null
        ? _parsedAmount! - widget.totalMinor
        : 0;
    final changeMoney = Money.fromMinor(change < 0 ? 0 : change)!;

    return AlertDialog(
      title: const Text(AppStrings.paymentTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildTotalRow(total),
            const SizedBox(height: 16),
            _buildAccountDropdown(),
            const SizedBox(height: 16),
            TextField(
              controller: _amountController,
              decoration: const InputDecoration(
                labelText: AppStrings.paymentAmountTenderedLabel,
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.payments_outlined),
              ),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              autofocus: true,
              onChanged: (_) => setState(() {
                _error = null;
              }),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: ActionChip(
                avatar: const Icon(Icons.check_circle_outline, size: 18),
                label: const Text('Montant exact'),
                onPressed: () => setState(() {
                  _amountController.text = widget.totalMinor.toString();
                  _error = null;
                }),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontSize: 12,
                ),
              ),
            ],
            const SizedBox(height: 16),
            _buildChangeRow(changeMoney),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          onPressed: _isValid ? _confirm : null,
          child: const Text(AppStrings.paymentConfirmButton),
        ),
      ],
    );
  }

  Widget _buildTotalRow(String total) {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 4,
      children: [
        Text(
          AppStrings.paymentTotalLabel,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Text(
          total,
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    );
  }

  Widget _buildAccountDropdown() {
    if (widget.cashAccounts.isEmpty) {
      return const Text('Aucun compte de caisse configuré.');
    }

    return DropdownButtonFormField<CashAccount>(
      isExpanded: true,
      initialValue: _selectedAccount,
      decoration: const InputDecoration(
        labelText: AppStrings.paymentCashAccountLabel,
        border: OutlineInputBorder(),
      ),
      items: widget.cashAccounts.map((account) {
        return DropdownMenuItem(
          value: account,
          child: Text(
            account.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        );
      }).toList(),
      onChanged: (account) => setState(() => _selectedAccount = account),
    );
  }

  Widget _buildChangeRow(Money change) {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 4,
      children: [
        Text(
          AppStrings.paymentChangeLabel,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Text(
          change.format('MGA'),
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    );
  }

  void _confirm() {
    final amount = _parsedAmount;
    if (amount == null ||
        amount < widget.totalMinor ||
        _selectedAccount == null) {
      setState(() => _error = AppStrings.paymentInsufficientAmount);
      return;
    }
    Navigator.of(context).pop(
      PaymentResult(cashAccountId: _selectedAccount!.id, tenderedMinor: amount),
    );
  }
}
