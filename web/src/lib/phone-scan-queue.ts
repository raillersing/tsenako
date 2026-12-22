import Dexie, { type Table } from 'dexie';

export type PendingPhoneScan = { id: string; sessionId: string; barcode: string; createdAt: number };
class PhoneScanQueue extends Dexie {
  pending!: Table<PendingPhoneScan, string>;
  constructor() {
    super('tsenako-phone-scan');
    this.version(1).stores({ pending: 'id, sessionId, createdAt' });
  }
}
export const phoneScanQueue = new PhoneScanQueue();

// Delete only after the server has acknowledged this exact id. On a failure,
// the current item and all later items remain available for the next retry.
export async function drainPhoneScans<T>(
  sessionId: string,
  send: (item: PendingPhoneScan) => Promise<T>,
  onConfirmed: (value: T) => void,
): Promise<void> {
  const pending = await phoneScanQueue.pending.where('sessionId').equals(sessionId).sortBy('createdAt');
  for (const item of pending) {
    const result = await send(item);
    await phoneScanQueue.pending.delete(item.id);
    onConfirmed(result);
  }
}
