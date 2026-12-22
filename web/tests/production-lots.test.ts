import { describe, expect, it } from 'vitest';
import { computeDefaultQuotaDistribution } from '../src/lib/stock-quotas';
import { analyzeImportRows, type ExistingProductRef } from '../src/lib/excel-import';
import { roleHasPermission } from '../src/lib/permissions';

describe('Lot 3 — default offline quota distribution', () => {
  it('distributes whole units evenly with remainder without overselling', () => {
    const dist = computeDefaultQuotaDistribution(3000, 1000, ['reg-1', 'reg-2']);
    expect(dist.get('reg-1')).toBe(2000);
    expect(dist.get('reg-2')).toBe(1000);
    expect((dist.get('reg-1') ?? 0) + (dist.get('reg-2') ?? 0)).toBe(3000);
  });

  it('handles low stock below register count safely', () => {
    const dist = computeDefaultQuotaDistribution(1000, 1000, ['reg-1', 'reg-2', 'reg-3']);
    expect(dist.get('reg-1')).toBe(1000);
    expect(dist.get('reg-2')).toBe(0);
    expect(dist.get('reg-3')).toBe(0);
  });
});

describe('Lot 5 — role permission matrix', () => {
  it('restricts corrective and admin operations to owner while allowing cashier to sell', () => {
    expect(roleHasPermission('cashier', 'catalog.read')).toBe(true);
    expect(roleHasPermission('cashier', 'sale.create')).toBe(true);
    expect(roleHasPermission('cashier', 'sale.return')).toBe(false);
    expect(roleHasPermission('cashier', 'sale.cancel')).toBe(false);
    expect(roleHasPermission('cashier', 'receiving.write')).toBe(false);
    expect(roleHasPermission('cashier', 'inventory.validate')).toBe(false);
    expect(roleHasPermission('cashier', 'registers.manage')).toBe(false);
    expect(roleHasPermission('cashier', 'import.excel')).toBe(false);

    expect(roleHasPermission('owner', 'sale.return')).toBe(true);
    expect(roleHasPermission('owner', 'registers.manage')).toBe(true);
    expect(roleHasPermission('owner', 'import.excel')).toBe(true);
  });
});

describe('Lot 6 — guided Excel import analysis', () => {
  const existing: ExistingProductRef[] = [
    {
      id: 'p1',
      internalCode: 'RIZ-01',
      name: 'Riz 1kg',
      salePriceMinor: 4500,
      quantityScale: 1000,
      barcodes: ['12345678'],
      hasInitialStock: true,
    },
    {
      id: 'p2',
      internalCode: 'HUI-01',
      name: 'Huile 1L',
      salePriceMinor: 9000,
      quantityScale: 1000,
      barcodes: ['87654321'],
      hasInitialStock: false,
    },
  ];

  it('separates creations, updates, duplicates, ambiguous rows, and rejections in catalog mode', () => {
    const report = analyzeImportRows({
      importKind: 'catalog',
      matchKey: 'internalCode',
      mapping: {
        internalCode: 'Code',
        name: 'Designation',
        salePriceMinor: 'Prix',
        barcode: 'EAN',
      },
      rawRows: [
        { Code: 'SAV-01', Designation: 'Savon', Prix: '1500', EAN: '11112222' }, // create
        { Code: 'HUI-01', Designation: 'Huile 1L Premium', Prix: '9500', EAN: '87654321' }, // update
        { Code: 'RIZ-01', Designation: 'Riz 1kg', Prix: '4500', EAN: '12345678' }, // duplicate (unchanged)
        { Code: 'SAV-01', Designation: 'Savon bis', Prix: '1500', EAN: '' }, // duplicate in file
        { Code: '', Designation: 'Sans code', Prix: '1000', EAN: '' }, // ambiguous (missing key)
        { Code: 'BAD-01', Designation: 'Prix KO', Prix: '-50', EAN: '' }, // rejected
      ],
      existingProducts: existing,
    });

    expect(report.summary).toEqual({
      total: 6,
      create: 1,
      update: 1,
      duplicate: 2,
      ambiguous: 1,
      rejected: 1,
    });
  });

  it('prevents duplicating initial stock and rejects unknown catalog products in initial_stock mode', () => {
    const report = analyzeImportRows({
      importKind: 'initial_stock',
      matchKey: 'internalCode',
      mapping: {
        internalCode: 'Code',
        initialQuantity: 'Qte',
        unitCostMinor: 'Cout',
      },
      rawRows: [
        { Code: 'RIZ-01', Qte: '10', Cout: '3000' }, // duplicate (already hasInitialStock)
        { Code: 'HUI-01', Qte: '5', Cout: '7000' }, // create
        { Code: 'INCONNU', Qte: '3', Cout: '1000' }, // rejected (not in catalog)
      ],
      existingProducts: existing,
    });

    expect(report.summary).toEqual({
      total: 3,
      create: 1,
      update: 0,
      duplicate: 1,
      ambiguous: 0,
      rejected: 1,
    });
  });
});
