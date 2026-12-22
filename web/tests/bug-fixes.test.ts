import { createHash, randomBytes } from 'node:crypto';
import { describe, expect, it } from 'vitest';
import { escapeCsvCell } from '../src/lib/csv';
import { weightedUnitCost } from '../src/domain/fefo';
import { analyzeImportRows, type ExistingProductRef } from '../src/lib/excel-import';
import { loadPendingSale, pendingSaleStorageKey, savePendingSale } from '../src/lib/sell-cart';
import { verifyPassword } from '../src/lib/auth';

function createMemoryStorage(): Storage {
  const data = new Map<string, string>();
  return {
    get length() {
      return data.size;
    },
    clear: () => data.clear(),
    getItem: (k: string) => data.get(k) ?? null,
    key: (i: number) => [...data.keys()][i] ?? null,
    removeItem: (k: string) => {
      data.delete(k);
    },
    setItem: (k: string, v: string) => {
      data.set(k, v);
    },
  };
}

describe('Regression tests — bug fixes', () => {
  it('escapes CSV delimiters, quotes, newlines, and formula injection prefixes', () => {
    expect(escapeCsvCell('=CMD|"/C calc"!A0', ';')).toBe('"\'=CMD|""/C calc""!A0"');
    expect(escapeCsvCell('+SUM(A1:A2)', ';')).toBe("'+SUM(A1:A2)");
    expect(escapeCsvCell('-100', ';')).toBe("'-100");
    expect(escapeCsvCell('@foo', ';')).toBe("'@foo");
    expect(escapeCsvCell('a;b\nc', ';')).toBe('"a;b\nc"');
    expect(escapeCsvCell('Riz 1kg', ';')).toBe('Riz 1kg');
  });

  it('preserves null cost in weightedUnitCost instead of silently defaulting to 0', () => {
    expect(
      weightedUnitCost([
        { batchId: 'b1', quantityAllocatedScaled: 1000, unitCostMinor: 500 },
        { batchId: 'b2', quantityAllocatedScaled: 1000, unitCostMinor: null },
      ])
    ).toBeNull();

    expect(
      weightedUnitCost([
        { batchId: 'b1', quantityAllocatedScaled: 1000, unitCostMinor: 400 },
        { batchId: 'b2', quantityAllocatedScaled: 1000, unitCostMinor: 600 },
      ])
    ).toBe(500);
  });

  it('handles corrupted JSON and storage write failures safely in sell-cart', () => {
    const storage = createMemoryStorage();
    storage.setItem(pendingSaleStorageKey('store-1'), '{bad-json');
    expect(loadPendingSale(storage, 'store-1')).toBeNull();

    const throwingStorage: Storage = {
      ...storage,
      setItem: () => {
        throw new Error('QuotaExceededError');
      },
    };
    expect(() =>
      savePendingSale(throwingStorage, 'store-1', {
        operationId: 'op-1',
        lines: [{ product: { id: 'p1', name: 'Riz', internalCode: 'R1', salePriceMinor: 1000 }, qty: 1 }],
      })
    ).not.toThrow();
  });

  it('detects internalCode/barcode conflicts and unit/scale changes during catalog import', () => {
    const existing: ExistingProductRef[] = [
      {
        id: 'p1',
        internalCode: 'RIZ-01',
        name: 'Riz',
        salePriceMinor: 4500,
        unit: 'kg',
        quantityScale: 1000,
        barcodes: ['11111111'],
        hasInitialStock: false,
      },
    ];

    const report = analyzeImportRows({
      importKind: 'catalog',
      matchKey: 'barcode',
      mapping: {
        internalCode: 'Code',
        barcode: 'EAN',
        name: 'Nom',
        salePriceMinor: 'Prix',
        unit: 'Unite',
        quantityScale: 'Scale',
      },
      rawRows: [
        // Same barcode matches p1, unit changed -> update
        { Code: 'RIZ-01', EAN: '11111111', Nom: 'Riz', Prix: '4500', Unite: 'sac', Scale: '1000' },
        // Different barcode, collides with existing internalCode RIZ-01 -> rejected
        { Code: 'RIZ-01', EAN: '22222222', Nom: 'Riz bis', Prix: '4500', Unite: 'kg', Scale: '1000' },
        // New valid item
        { Code: 'EAU-01', EAN: '33333333', Nom: 'Eau', Prix: '1500', Unite: 'bouteille', Scale: '1000' },
        // New item duplicating EAU-01 internalCode with a different barcode -> duplicate
        { Code: 'EAU-01', EAN: '44444444', Nom: 'Eau 2', Prix: '1500', Unite: 'bouteille', Scale: '1000' },
      ],
      existingProducts: existing,
    });

    expect(report.rows.map((r) => r.action)).toEqual(['update', 'rejected', 'create', 'duplicate']);
  });

  it('verifies legacy SHA-256 hashes safely and rejects malformed hashes', async () => {
    const salt = randomBytes(16);
    const digest = createHash('sha256').update(Buffer.concat([salt, Buffer.from('pin:1234', 'utf8')])).digest('hex');
    const legacyHash = `${salt.toString('base64')}:${digest}`;

    expect(await verifyPassword('pin:1234', legacyHash)).toBe(true);
    expect(await verifyPassword('pin:9999', legacyHash)).toBe(false);
    expect(await verifyPassword('pin:1234', 'bad:hash')).toBe(false);
    expect(await verifyPassword('pin:1234', 'only:too:many:colons')).toBe(false);
  });
});
