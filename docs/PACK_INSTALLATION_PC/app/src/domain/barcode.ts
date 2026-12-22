// Port de lib/features/catalog/data/barcode_utils.dart
export enum BarcodeType {
  unknown = 'unknown',
  numeric = 'numeric',
  ean8 = 'ean8',
  ean13 = 'ean13',
  upcA = 'upcA',
  gtin14 = 'gtin14',
  sscc = 'sscc',
  gs1 = 'gs1',
}

export function normalizeBarcode(raw: string): string {
  return raw.replace(/\s+/g, '').trim().toLowerCase();
}

export function isValidCheckDigit(code: string): boolean {
  if (!/^\d+$/.test(code) || code.length < 8) return false;
  const digits = code.split('').map((c) => parseInt(c, 10));
  let sum = 0;
  for (let i = 0; i < digits.length - 1; i++) {
    const weight = (digits.length - 1 - i) % 2 === 0 ? 1 : 3;
    sum += digits[i] * weight;
  }
  const check = (10 - (sum % 10)) % 10;
  return digits[digits.length - 1] === check;
}

export function classifyBarcode(raw: string): BarcodeType {
  const code = normalizeBarcode(raw);
  if (!code) return BarcodeType.unknown;
  if (/^\d+$/.test(code)) {
    switch (code.length) {
      case 8:
        return BarcodeType.ean8;
      case 12:
        return BarcodeType.upcA;
      case 13:
        return BarcodeType.ean13;
      case 14:
        return BarcodeType.gtin14;
      default:
        if (code.length >= 18) return BarcodeType.sscc;
        return BarcodeType.numeric;
    }
  }
  if (code.startsWith('(') && code.includes(')')) return BarcodeType.gs1;
  return BarcodeType.unknown;
}

export function extractGs1Gtin(raw: string): string | null {
  const normalized = raw.replace(/ /g, '');
  const m = /\(01\)(\d+)/.exec(normalized);
  if (!m) return null;
  const gtin = m[1];
  if (gtin.length !== 14 || !isValidCheckDigit(gtin)) return null;
  return gtin;
}

export function isValidStandardBarcode(raw: string): boolean {
  const code = normalizeBarcode(raw);
  const t = classifyBarcode(code);
  return (
    (t === BarcodeType.ean8 ||
      t === BarcodeType.ean13 ||
      t === BarcodeType.upcA ||
      t === BarcodeType.gtin14) &&
    isValidCheckDigit(code)
  );
}
