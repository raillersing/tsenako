import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/features/catalog/data/barcode_utils.dart';

void main() {
  group('BarcodeUtils', () {
    test('normalize retire espaces', () {
      expect(BarcodeUtils.normalize(' 1 234 567 890 128 '), '1234567890128');
    });

    test('classifie EAN-13, UPC-A, EAN-8, GTIN-14', () {
      expect(BarcodeUtils.classify('1234567890128'), BarcodeType.ean13);
      expect(BarcodeUtils.classify('123456789012'), BarcodeType.upcA);
      expect(BarcodeUtils.classify('12345670'), BarcodeType.ean8);
      expect(BarcodeUtils.classify('12345678901234'), BarcodeType.gtin14);
    });

    test('valide checksum EAN-13 correct', () {
      expect(BarcodeUtils.isValidCheckDigit('5901234123457'), isTrue);
    });

    test('rejette checksum EAN-13 incorrect', () {
      expect(BarcodeUtils.isValidCheckDigit('5901234123450'), isFalse);
    });

    test('valide checksum EAN-8 correct', () {
      expect(BarcodeUtils.isValidCheckDigit('12345670'), isTrue);
    });

    test('valide checksum GTIN-14 correct', () {
      // 14 chiffres avec checksum valide.
      expect(BarcodeUtils.isValidCheckDigit('10012345678902'), isTrue);
    });

    test('isValidStandardBarcode valide EAN-13', () {
      expect(BarcodeUtils.isValidStandardBarcode('5901234123457'), isTrue);
    });

    test('isValidStandardBarcode rejette inconnue', () {
      expect(BarcodeUtils.isValidStandardBarcode('ABC123'), isFalse);
    });

    test('extractGs1Gtin extrait GTIN de message GS1', () {
      expect(
        BarcodeUtils.extractGs1Gtin('(01)10012345678902'),
        '10012345678902',
      );
    });

    test('extractGs1Gtin retourne null si checksum invalide', () {
      expect(BarcodeUtils.extractGs1Gtin('(01)10012345678903'), isNull);
    });
  });
}
