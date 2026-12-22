import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/widgets/money_text.dart';
import '../../../core/app_strings.dart';

/// Résultat saisi dans le dialogue de clôture de session.
class CloseSessionResult {
  const CloseSessionResult({required this.countedBalanceMinor, this.note});

  final int countedBalanceMinor;
  final String? note;
}

/// Dialogue de clôture d'une session de caisse.
class CloseSessionDialog extends StatefulWidget {
  const CloseSessionDialog({super.key, required this.expectedBalanceMinor});

  final int expectedBalanceMinor;

  @override
  State<CloseSessionDialog> createState() => _CloseSessionDialogState();
}

class _CloseSessionDialogState extends State<CloseSessionDialog> {
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();

  int get _countedMinor {
    final value = int.tryParse(_amountController.text) ?? 0;
    return value * 100;
  }

  int get _differenceMinor => _countedMinor - widget.expectedBalanceMinor;

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AlertDialog(
      title: const Text(AppStrings.cashSessionCloseTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${AppStrings.cashSessionExpectedAmountLabel} '
            '${formatMoneyAr(widget.expectedBalanceMinor)}',
            style: theme.textTheme.titleMedium?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _amountController,
            decoration: const InputDecoration(
              labelText: AppStrings.cashSessionCountedAmountLabel,
              suffixText: 'Ar',
              border: OutlineInputBorder(),
            ),
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            autofocus: true,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          Text(
            '${AppStrings.cashSessionDifferenceLabel} '
            '${formatMoneyAr(_differenceMinor)}',
            style: theme.textTheme.titleSmall?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
              color: _differenceMinor == 0
                  ? theme.colorScheme.primary
                  : theme.colorScheme.error,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _noteController,
            decoration: const InputDecoration(
              labelText: AppStrings.cashSessionClosureNoteLabel,
              border: OutlineInputBorder(),
            ),
            maxLines: 2,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(AppStrings.cancelButton),
        ),
        FilledButton(
          onPressed: () {
            final note = _noteController.text.trim();
            Navigator.of(context).pop(
              CloseSessionResult(
                countedBalanceMinor: _countedMinor,
                note: note.isEmpty ? null : note,
              ),
            );
          },
          child: const Text(AppStrings.cashSessionClose),
        ),
      ],
    );
  }
}
