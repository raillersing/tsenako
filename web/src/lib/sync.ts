export interface SyncResult {
  pushed: number;
  pulled: number;
  errors: string[];
}

// The legacy pull uses a client-clock cursor and silently truncates results;
// its push cannot commit complete stock and sale transactions. Do not advance
// the cursor or consume existing outbox entries until that protocol is replaced.
export async function syncNow(_storeId: string): Promise<SyncResult> {
  return { pushed: 0, pulled: 0, errors: ['business_sync_unavailable'] };
}
