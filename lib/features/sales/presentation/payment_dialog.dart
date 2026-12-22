import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/tokens.dart';
import '../../../app/widgets/tsenako_widgets.dart';
import '../../../core/app_strings.dart';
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

/// Dialogue d'encaissement comptant (billets rapides + rendu monnaie géant).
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

/// Formate les chiffres entiers avec séparateur de milliers (espace fine `\u202F`).
class _ThousandsSeparatorFormatter extends TextInputFormatter {
  const _ThousandsSeparatorFormatter();

  static String formatDigits(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return '';
    final normalized = digits.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    final buffer = StringBuffer();
    for (var i = 0; i < normalized.length; i++) {
      if (i > 0 && (normalized.length - i) % 3 == 0) {
        buffer.write('\u202F');
      }
      buffer.write(normalized[i]);
    }
    return buffer.toString();
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final formatted = formatDigits(newValue.text);
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

class _PaymentDialogState extends State<PaymentDialog> {
  static const _quickBills = <int>[5000, 10000, 20000];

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
    final cleaned = _amountController.text.replaceAll(
      RegExp(r'[\s\u00A0\u202F]+'),
      '',
    );
    return int.tryParse(cleaned);
  }

  bool get _isValid {
    final amount = _parsedAmount;
    if (_selectedAccount == null) return false;
    if (amount == null) return false;
    return amount >= widget.totalMinor;
  }

  void _setAmount(int amountMinor) {
    setState(() {
      final formatted = formatMoneyAr(amountMinor, showCurrency: false);
      _amountController.value = TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? TColors.nightCard : TColors.paper;
    final ink = isDark ? TColors.nightInk : TColors.ink;
    final inkSoft = isDark ? TColors.nightInkSoft : TColors.inkSoft;
    final sand = isDark ? TColors.nightSand : TColors.sand;

    final amount = _parsedAmount;
    final delta = amount == null ? null : amount - widget.totalMinor;

    return Dialog(
      backgroundColor: cardColor,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(TRadius.sheet),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // En-tête fixe
              Row(
                children: [
                  Expanded(
                    child: Text(
                      AppStrings.paymentTitle,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ),
                  IconButton(
                    tooltip: MaterialLocalizations.of(context).cancelButtonLabel,
                    icon: Icon(Icons.close_rounded, color: inkSoft),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Zone défilable (compacte, ne masque jamais le bouton Encaisser)
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Total à encaisser
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: sand,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            Text(
                              AppStrings.paymentTotalLabel,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: inkSoft,
                              ),
                            ),
                            MoneyText(
                              widget.totalMinor,
                              size: 26,
                              color: ink,
                              useDisplayFont: true,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Compte de caisse
                      _buildAccountDropdown(),
                      const SizedBox(height: 12),

                      // Montant reçu
                      TextField(
                        controller: _amountController,
                        decoration: const InputDecoration(
                          labelText: AppStrings.paymentAmountTenderedLabel,
                          prefixIcon: Icon(Icons.payments_outlined),
                          suffixText: 'Ar',
                        ),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: ink,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                        keyboardType: TextInputType.number,
                        inputFormatters: const [
                          _ThousandsSeparatorFormatter(),
                        ],
                        autofocus: true,
                        onChanged: (_) => setState(() => _error = null),
                        onSubmitted: (_) {
                          if (_isValid) _confirm();
                        },
                      ),
                      const SizedBox(height: 10),

                      // Billets rapides : 5 000 / 10 000 / 20 000 / Montant exact
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          ..._quickBills.map(
                            (bill) => ActionChip(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 4,
                              ),
                              labelPadding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              label: Text(
                                formatMoneyAr(bill, showCurrency: false),
                                style: TextStyle(
                                  fontFamily: TFonts.body,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: ink,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              backgroundColor: sand,
                              side: BorderSide.none,
                              onPressed: () => _setAmount(bill),
                            ),
                          ),
                          ActionChip(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 4,
                            ),
                            labelPadding: const EdgeInsets.symmetric(
                              horizontal: 4,
                            ),
                            avatar: Icon(
                              Icons.check_circle_outline,
                              size: 17,
                              color: isDark ? TColors.lime : TColors.green900,
                            ),
                            label: Text(
                              'Montant exact',
                              style: TextStyle(
                                fontFamily: TFonts.body,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: isDark ? TColors.lime : TColors.green900,
                              ),
                            ),
                            backgroundColor: isDark
                                ? TColors.nightSand
                                : TColors.okBg,
                            side: BorderSide.none,
                            onPressed: () => _setAmount(widget.totalMinor),
                          ),
                        ],
                      ),

                      if (_error != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _error!,
                          style: const TextStyle(
                            color: TColors.danger,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),

                      // Rendu monnaie géant (ou montant manquant)
                      _ChangeBanner(delta: delta, isDark: isDark),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Action principale toujours visible : green600 (dernier FilledButton)
              FilledButton(
                onPressed: _isValid ? _confirm : null,
                style: FilledButton.styleFrom(
                  backgroundColor: TColors.green600,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: sand,
                  disabledForegroundColor: inkSoft,
                  minimumSize: const Size.fromHeight(60),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(TRadius.button),
                  ),
                ),
                child: const Text(
                  AppStrings.paymentConfirmButton,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(height: 2),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                style: TextButton.styleFrom(foregroundColor: inkSoft),
                child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
              ),
            ],
          ),
        ),
      ),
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

class _ChangeBanner extends StatelessWidget {
  const _ChangeBanner({required this.delta, required this.isDark});

  final int? delta;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final isShortage = delta != null && delta! < 0;
    final hasChange = delta != null && delta! >= 0;

    final Color bg;
    final Color labelColor;
    final String label;
    final Widget value;

    if (isShortage) {
      bg = isDark ? TColors.nightDangerBg : TColors.dangerBg;
      labelColor = isDark ? TColors.nightDanger : TColors.danger;
      label = 'Il manque';
      value = Text(
        formatMoneyAr(delta!.abs()),
        style: TextStyle(
          fontFamily: TFonts.display,
          fontSize: 30,
          fontWeight: FontWeight.w800,
          height: 1.15,
          color: labelColor,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      );
    } else if (hasChange) {
      bg = isDark ? TColors.nightSand : TColors.okBg;
      labelColor = isDark ? TColors.lime : TColors.green700;
      label = AppStrings.paymentChangeLabel;
      value = MoneyText(
        delta!,
        size: 32,
        color: labelColor,
        useDisplayFont: true,
      );
    } else {
      bg = isDark ? TColors.nightSand : TColors.sand;
      labelColor = isDark ? TColors.nightInkSoft : TColors.inkSoft;
      label = AppStrings.paymentChangeLabel;
      value = MoneyText(
        0,
        size: 28,
        color: labelColor,
        useDisplayFont: true,
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: labelColor,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: value,
          ),
        ],
      ),
    );
  }
}
