import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/app/theme/app_theme.dart';
import 'package:tsenako/app/theme/tokens.dart';
import 'package:tsenako/app/widgets/tsenako_widgets.dart';

Widget _wrap(Widget child, {ThemeData? theme}) {
  return MaterialApp(
    theme: theme ?? AppTheme.lightTheme(),
    home: Scaffold(body: Center(child: child)),
  );
}

void main() {
  group('MoneyText', () {
    test('formatMoneyAr formate avec espace fine et devise en suffixe', () {
      expect(formatMoneyAr(0), '0 Ar');
      expect(formatMoneyAr(284500), '284\u202F500 Ar');
      expect(formatMoneyAr(4850000), '4\u202F850\u202F000 Ar');
      expect(formatMoneyAr(-1500), '-1\u202F500 Ar');
    });

    testWidgets('affiche un montant positif et un montant négatif en danger', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(const MoneyText(-3200, size: 20)));
      final text = tester.widget<Text>(find.text('-3\u202F200 Ar'));
      expect(text.style?.color, TColors.danger);
      expect(
        text.style?.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
    });
  });

  group('StockBadge & ExpiryBadge', () {
    testWidgets('StockBadge affiche Épuisé, Plus que X et X en stock', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const Column(
            children: [
              StockBadge(quantity: 0, threshold: 5),
              StockBadge(quantity: 3, threshold: 5),
              StockBadge(quantity: 12, threshold: 5),
            ],
          ),
        ),
      );
      expect(find.text('Épuisé'), findsOneWidget);
      expect(find.text('Plus que 3'), findsOneWidget);
      expect(find.text('12 en stock'), findsOneWidget);
    });

    testWidgets('ExpiryBadge masque au-delà de 14 jours', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const Column(
            children: [
              ExpiryBadge(daysLeft: 0),
              ExpiryBadge(daysLeft: 2),
              ExpiryBadge(daysLeft: 20),
            ],
          ),
        ),
      );
      expect(find.text("Expire aujourd'hui"), findsOneWidget);
      expect(find.text('Expire dans 2 j'), findsOneWidget);
      expect(find.text('20 j'), findsNothing);
    });
  });

  group('SyncStatusPill', () {
    testWidgets('affiche les 3 états réels de synchronisation', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const Column(
            children: [
              SyncStatusPill(state: SyncBadgeState.standalone),
              SyncStatusPill(state: SyncBadgeState.synced),
              SyncStatusPill(
                state: SyncBadgeState.pendingOffline,
                pendingCount: 3,
              ),
            ],
          ),
        ),
      );
      expect(find.text("Autonome • sur l'appareil"), findsOneWidget);
      expect(find.text('Reliée • synchro OK'), findsOneWidget);
      expect(find.text('Hors ligne • 3 ventes en attente'), findsOneWidget);
    });
  });

  group('ProductTile', () {
    test('productMonogram retourne 1 à 2 lettres majuscules', () {
      expect(productMonogram('Riz 1kg'), 'RI');
      expect(productMonogram('Huile'), 'HU');
      expect(productMonogram('Lait concentré'), 'LC');
      expect(productMonogram('S'), 'S');
    });

    testWidgets('sans photo : monogramme vert profond, prix ink 800, badge panier', (
      tester,
    ) async {
      var tapped = 0;
      await tester.pumpWidget(
        _wrap(
          SizedBox(
            width: 180,
            height: 210,
            child: ProductTile(
              name: 'Lait concentré',
              priceMinor: 3500,
              stockLabel: 'Stock : 12',
              isOutOfStock: false,
              cartQuantity: 2,
              onTap: () => tapped++,
            ),
          ),
        ),
      );

      final monogram = tester.widget<Text>(find.text('LC'));
      expect(monogram.style?.color, TColors.green900);

      final price = tester.widget<Text>(find.text('3\u202F500 Ar'));
      expect(price.style?.color, TColors.ink);
      expect(price.style?.fontWeight, FontWeight.w800);

      expect(find.text('2'), findsOneWidget);

      await tester.tap(find.text('Lait concentré'));
      expect(tapped, 1);
    });

    testWidgets('épuisé : non tappable et libellé Épuisé', (tester) async {
      var tapped = 0;
      await tester.pumpWidget(
        _wrap(
          SizedBox(
            width: 180,
            height: 210,
            child: ProductTile(
              name: 'Sucre 1 kg',
              priceMinor: 4200,
              stockLabel: 'Stock : 0',
              isOutOfStock: true,
              onTap: () => tapped++,
            ),
          ),
        ),
      );

      expect(find.text('Épuisé'), findsOneWidget);
      await tester.tap(find.text('Sucre 1 kg'), warnIfMissed: false);
      expect(tapped, 0);
    });
  });
}
