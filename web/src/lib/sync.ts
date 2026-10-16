import { db } from './db';

export interface SyncResult {
  pushed: number;
  pulled: number;
  errors: string[];
}

// Push outbox vers /api/sync/push, puis pull /api/sync/pull?since=
// Idempotence garantie par operation_id côté serveur (UNIQUE).
export async function syncNow(storeId: string): Promise<SyncResult> {
  const errors: string[] = [];
  let pushed = 0;
  let pulled = 0;

  if (typeof navigator !== 'undefined' && !navigator.onLine) {
    return { pushed: 0, pulled: 0, errors: ['offline'] };
  }

  try {
    const pending = await db.outbox.where('storeId').equals(storeId).sortBy('createdAt');
    if (pending.length) {
      const res = await fetch('/api/sync/push', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ storeId, ops: pending.map((p) => ({ operationId: p.operationId, type: p.type, payload: JSON.parse(p.payload) })) }),
      });
      if (!res.ok) {
        errors.push(`push:${res.status}`);
      } else {
        const json = await res.json();
        const accepted: string[] = json.accepted ?? [];
        await db.transaction('rw', db.outbox, async () => {
          for (const opId of accepted) {
            await db.outbox.where('operationId').equals(opId).delete();
          }
        });
        pushed = accepted.length;
      }
    }

    const state = await db.syncState.get(storeId);
    const since = state?.lastPulledAt ?? new Date(0).toISOString();
    const pull = await fetch(`/api/sync/pull?storeId=${encodeURIComponent(storeId)}&since=${encodeURIComponent(since)}`);
    if (pull.ok) {
      const json = await pull.json();
      // Applique LWW simple : upsert par updatedAtUtc
      await applyPull(json);
      await db.syncState.put({ storeId, lastPulledAt: new Date().toISOString() });
      pulled = (json.products?.length ?? 0) + (json.categories?.length ?? 0);
    } else {
      errors.push(`pull:${pull.status}`);
    }
  } catch (e: any) {
    errors.push(e?.message ?? 'sync-failed');
  }

  return { pushed, pulled, errors };
}

async function applyPull(json: any) {
  await db.transaction(
    'rw',
    [db.products, db.categories, db.stores, db.barcodes, db.batches, db.movements, db.sales],
    async () => {
      if (json.products?.length) await db.products.bulkPut(json.products);
      if (json.categories?.length) await db.categories.bulkPut(json.categories);
      if (json.barcodes?.length) await db.barcodes.bulkPut(json.barcodes);
      if (json.batches?.length) await db.batches.bulkPut(json.batches);
      if (json.movements?.length) await db.movements.bulkPut(json.movements);
      if (json.sales?.length) await db.sales.bulkPut(json.sales);
    },
  );
}
