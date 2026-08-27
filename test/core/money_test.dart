import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/core/money.dart';

void main() {
  group('Money', () {
    test('fromMinor refuse les montants négatifs', () {
      expect(Money.fromMinor(-1), isNull);
    });

    test('zero retourne 0', () {
      expect(Money.zero().minor, 0);
    });

    test('addition et soustraction entières', () {
      final a = Money.fromMinor(100)!;
      final b = Money.fromMinor(50)!;
      expect((a + b).minor, 150);
      expect((a - b).minor, 50);
    });

    test('multiplie par une quantité entière', () {
      final price = Money.fromMinor(4500)!;
      expect(price.multiply(3).minor, 13500);
    });

    test('format MGA avec séparateur de milliers', () {
      final m = Money.fromMinor(12500)!;
      final formatted = m.format('MGA');
      expect(formatted, startsWith('Ar 12'));
      expect(formatted, endsWith('500'));
      expect(formatted, contains('12'));
      expect(formatted, contains('500'));
    });
  });
}
