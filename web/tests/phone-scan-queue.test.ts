import 'fake-indexeddb/auto';
import { afterAll, beforeEach, describe, expect, it } from 'vitest';
import { drainPhoneScans, phoneScanQueue } from '../src/lib/phone-scan-queue';

describe('phone scan queue', () => {
  beforeEach(async () => { await phoneScanQueue.pending.clear(); });
  afterAll(async () => { await phoneScanQueue.delete(); });

  it('keeps the failed item and subsequent scans, retries with the same IDs and isolates sessions', async () => {
    await phoneScanQueue.pending.bulkAdd([
      { id: 'one', sessionId: 'a', barcode: '1', createdAt: 1 },
      { id: 'two', sessionId: 'a', barcode: '2', createdAt: 2 },
      { id: 'three', sessionId: 'a', barcode: '3', createdAt: 3 },
      { id: 'other', sessionId: 'b', barcode: '4', createdAt: 4 },
    ]);
    const confirmed: string[] = [];
    await expect(drainPhoneScans('a', async (item) => {
      if (item.id === 'two') throw new Error('connection lost');
      return item.id;
    }, value => confirmed.push(value))).rejects.toThrow('connection lost');
    expect(confirmed).toEqual(['one']);
    expect((await phoneScanQueue.pending.toArray()).map(item => item.id).sort()).toEqual(['other', 'three', 'two']);
    const retried: string[] = [];
    await drainPhoneScans('a', async item => { retried.push(item.id); return item.id; }, () => {});
    expect(retried).toEqual(['two', 'three']);
    expect((await phoneScanQueue.pending.toArray()).map(item => item.id)).toEqual(['other']);
  });
});
