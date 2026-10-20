import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/sales/presentation/payment_dialog.dart';

void main() {
  testWidgets('le montant exact permet de confirmer un paiement sur mobile', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final account = CashAccount(
      id: 'cash-1',
      storeId: 'store-1',
      name: 'Caisse principale',
      accountType: 'cash',
      openingBalanceMinor: 0,
      active: true,
      createdAtUtc: DateTime.utc(2026, 1, 1),
    );
    PaymentResult? result;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.4)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () async {
                result = await showDialog<PaymentResult>(
                  context: context,
                  builder: (_) =>
                      PaymentDialog(totalMinor: 5000, cashAccounts: [account]),
                );
              },
              child: const Text('Payer'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Payer'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Montant exact'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Montant exact'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), equals(null));
    await tester.tap(find.byType(FilledButton).last);
    await tester.pumpAndSettle();
    expect(result?.tenderedMinor, 5000);
    expect(result?.cashAccountId, account.id);
  });
}
