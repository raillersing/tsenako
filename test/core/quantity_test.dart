import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/core/quantity.dart';

void main() {
  group('Quantity', () {
    test('fromScaled refuse zéro et négatif', () {
      expect(Quantity.fromScaled(0), isNull);
      expect(Quantity.fromScaled(-1), isNull);
    });

    test('fromDisplay avec échelle kg', () {
      final q = Quantity.fromDisplay(value: 1.5, scale: 1000)!;
      expect(q.scaled, 1500);
      expect(q.toDisplay(1000), 1.5);
    });

    test('format sans décimale pour scale 1', () {
      final q = Quantity.fromScaled(5)!;
      expect(q.format(1), '5');
    });

    test('format avec décimales pour scale 1000', () {
      final q = Quantity.fromScaled(1500)!;
      expect(q.format(1000, fractionDigits: 2), '1.50');
    });

    test('addition et soustraction scaled', () {
      final a = Quantity.fromScaled(1000)!;
      final b = Quantity.fromScaled(250)!;
      expect(a.add(b).scaled, 1250);
      expect(a.subtract(b).scaled, 750);
    });
  });
}
