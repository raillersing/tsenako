import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/core/time_utils.dart';

void main() {
  group('TimeUtils', () {
    test('civilToIso formate YYYY-MM-DD', () {
      final date = DateTime(2026, 8, 26);
      expect(TimeUtils.civilToIso(date), '2026-08-26');
    });

    test('parseCivilIso valide', () {
      expect(TimeUtils.parseCivilIso('2026-08-26'), DateTime(2026, 8, 26));
      expect(TimeUtils.parseCivilIso('invalid'), isNull);
    });

    test('daysUntilExpiry calcule les jours civils', () {
      final today = DateTime.now();
      final expiry = today.add(const Duration(days: 5));
      final expiryIso = TimeUtils.civilToIso(expiry);
      expect(
        TimeUtils.daysUntilExpiry(expiryIso, 'UTC'),
        inInclusiveRange(4, 6),
      );
    });

    test('daysUntilExpiry négatif si expiré', () {
      final today = DateTime.now();
      final expiry = today.subtract(const Duration(days: 2));
      final expiryIso = TimeUtils.civilToIso(expiry);
      expect(TimeUtils.daysUntilExpiry(expiryIso, 'UTC'), lessThan(0));
    });
  });
}
