import Dexie, { type Table } from 'dexie';

export interface OutboxEntry {
  id: string;
  operationId: string;
  type: string;
  payload: string;
  storeId: string;
  createdAt: string;
  attempts: number;
}

export interface LocalStore {
  id: string;
  name: string;
  currencyCode: string;
  locale: string;
  timezone: string;
  updatedAtUtc: string;
}

export interface LocalProduct {
  id: string;
  storeId: string;
  categoryId?: string | null;
  internalCode: string;
  name: string;
  unit: string;
  quantityScale: number;
  salePriceMinor: number;
  minStockScaled: number;
  trackExpiry: boolean;
  archived: boolean;
  updatedAtUtc: string;
  _dirty?: number;
  _deleted?: number;
}

export class TsenakoDB extends Dexie {
  outbox!: Table<OutboxEntry, string>;
  stores!: Table<LocalStore, string>;
  products!: Table<LocalProduct, string>;
  categories!: Table<any, string>;
  barcodes!: Table<any, string>;
  batches!: Table<any, string>;
  movements!: Table<any, string>;
  sales!: Table<any, string>;
  saleLines!: Table<any, string>;
  allocations!: Table<any, string>;
  payments!: Table<any, string>;
  ledger!: Table<any, string>;
  receipts!: Table<any, string>;
  receiptLines!: Table<any, string>;
  cashAccounts!: Table<any, string>;
  cashSessions!: Table<any, string>;
  suppliers!: Table<any, string>;
  inventoryCounts!: Table<any, string>;
  inventoryLines!: Table<any, string>;
  alertsAck!: Table<any, string>;
  auditEvents!: Table<any, string>;
  syncState!: Table<{ storeId: string; lastPulledAt: string }, string>;

  constructor() {
    super('tsenako');
    this.version(1).stores({
      outbox: 'id, operationId, storeId, createdAt',
      stores: 'id',
      products: 'id, storeId, internalCode, name, updatedAtUtc',
      categories: 'id, storeId, name',
      barcodes: 'id, productId, normalizedCode',
      batches: 'id, productId, expiryDate',
      movements: 'id, productId, batchId, movementDate',
      sales: 'id, storeId, operationId, saleDate',
      saleLines: 'id, saleId, productId',
      allocations: 'id, saleLineId, batchId',
      payments: 'id, saleId, cashAccountId',
      ledger: 'id, cashAccountId, sourceType, operationId',
      receipts: 'id, storeId, operationId',
      receiptLines: 'id, receiptId, productId',
      cashAccounts: 'id, storeId',
      cashSessions: 'id, cashAccountId',
      suppliers: 'id, storeId, name',
      inventoryCounts: 'id, storeId, status',
      inventoryLines: 'id, inventoryCountId, productId',
      alertsAck: 'id, storeId, entityId',
      auditEvents: 'id, storeId, operationId',
      syncState: 'storeId',
    });
  }
}

export const db = new TsenakoDB();

// File d'écriture offline-first : toute mutation crée une entrée outbox.
export async function enqueueOutbox(entry: Omit<OutboxEntry, 'attempts'>) {
  await db.outbox.add({ ...entry, attempts: 0 });
}
