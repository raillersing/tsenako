import { describe, it, expect } from 'vitest';
import { Money } from '../src/domain/money';
import { Quantity } from '../src/domain/quantity';
import { daysUntilExpiry, parseCivilIso } from '../src/domain/time';
import { normalizeBarcode, isValidCheckDigit, classifyBarcode } from '../src/domain/barcode';
import { allocateFefo } from '../src/domain/fefo';

describe('money (port money_test.dart)', () => {
  it('refuse négatif', () => {
    expect(Money.fromMinor(-1)).toBeNull();
    expect(Money.zero().minor).toBe(0);
  });
  it('format MGA', () => {
    expect(Money.formatMinor(5000)).toContain('5');
  });
});

describe('quantity (port quantity_test.dart)', () => {
  it('1,5kg scale 1000 = 1500', () => {
    expect(Quantity.fromDisplay(1.5, 1000)?.scaled).toBe(1500);
  });
  it('refuse 0', () => {
    expect(Quantity.fromScaled(0)).toBeNull();
  });
});

describe('time (port time_utils_test.dart)', () => {
  it('parse civil ISO', () => {
    expect(parseCivilIso('2026-01-15')?.getDate()).toBe(15);
    expect(parseCivilIso('bad')).toBeNull();
  });
  it('expiry aujourd hui = 0', () => {
    const today = new Date();
    const iso = `${today.getFullYear()}-${String(today.getMonth() + 1).padStart(2, '0')}-${String(today.getDate()).padStart(2, '0')}`;
    expect(daysUntilExpiry(iso, 'UTC')).toBe(0);
  });
});

describe('barcode (port barcode_utils_test.dart)', () => {
  it('normalize retire espaces', () => {
    expect(normalizeBarcode('  123  ')).toBe('123');
  });
  it('EAN-13 valide', () => {
    expect(isValidCheckDigit('5901234123457')).toBe(true);
    expect(classifyBarcode('5901234123457')).toBe('ean13' as any);
  });
});

describe('FEFO (port stock_repository_test.dart)', () => {
  it('alloue expiration proche d abord, exclut expires', () => {
    const batches = [
      { id: 'b1', productId: 'p', expiryDate: '2026-12-01', receivedDate: '2026-01-01T00:00:00Z', unitCostMinor: 100 },
      { id: 'b2', productId: 'p', expiryDate: '2026-02-01', receivedDate: '2026-01-02T00:00:00Z', unitCostMinor: 90 },
      { id: 'b3', productId: 'p', expiryDate: '2025-01-01', receivedDate: '2025-01-01T00:00:00Z', unitCostMinor: 80 },
    ];
    const movements = [
      { productId: 'p', batchId: 'b1', quantitySignedScaled: 1000 },
      { productId: 'p', batchId: 'b2', quantitySignedScaled: 1000 },
      { productId: 'p', batchId: 'b3', quantitySignedScaled: 1000 },
    ];
    const alloc = allocateFefo('p', 1500, batches, movements, '2026-01-15');
    expect(alloc?.[0].batchId).toBe('b2');
    expect(alloc?.reduce((s, a) => s + a.quantityAllocatedScaled, 0)).toBe(1500);
  });
  it('stock insuffisant = null', () => {
    const alloc = allocateFefo('p', 9999, [], [], '2026-01-15');
    expect(alloc).toBeNull();
  });
});
