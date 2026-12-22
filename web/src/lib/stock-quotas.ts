import type { Prisma } from '@prisma/client';

export interface BatchStockInfo {
  batchId: string;
  remainingScaled: number;
  unitCostMinor: number | null;
  expiryDate: Date | null;
  receivedDate: Date;
}

export async function getStoreTodayIso(
  tx: Prisma.TransactionClient,
  storeId: string
): Promise<string> {
  const store = await tx.store.findUniqueOrThrow({
    where: { id: storeId },
    select: { timezone: true },
  });
  const parts = new Intl.DateTimeFormat('en-CA', {
    timeZone: store.timezone,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).formatToParts(new Date());
  const val = (type: string) => parts.find((p) => p.type === type)?.value;
  return `${val('year')}-${val('month')}-${val('day')}`;
}

export async function getProductFefoStock(
  tx: Prisma.TransactionClient,
  storeId: string,
  productId: string,
  todayIso: string
): Promise<{ totalAvailableScaled: number; batches: BatchStockInfo[] }> {
  const batches = await tx.stockBatch.findMany({
    where: { productId, product: { storeId } },
    orderBy: [
      { expiryDate: { sort: 'asc', nulls: 'last' } },
      { receivedDate: 'asc' },
      { id: 'asc' },
    ],
  });
  if (!batches.length) return { totalAvailableScaled: 0, batches: [] };

  const movements = await tx.stockMovement.groupBy({
    by: ['batchId'],
    where: {
      storeId,
      productId,
      batchId: { in: batches.map((b) => b.id) },
    },
    _sum: { quantitySignedScaled: true },
  });
  const byBatch = new Map(
    movements.map((m) => [m.batchId ?? '', m._sum.quantitySignedScaled ?? 0])
  );

  const valid: BatchStockInfo[] = [];
  let totalAvailableScaled = 0;
  for (const batch of batches) {
    if (batch.expiryDate && batch.expiryDate.toISOString().slice(0, 10) < todayIso) {
      continue;
    }
    const remainingScaled = Math.max(0, byBatch.get(batch.id) ?? 0);
    if (remainingScaled <= 0) continue;
    valid.push({
      batchId: batch.id,
      remainingScaled,
      unitCostMinor: batch.unitCostMinor,
      expiryDate: batch.expiryDate,
      receivedDate: batch.receivedDate,
    });
    totalAvailableScaled += remainingScaled;
  }

  return { totalAvailableScaled, batches: valid };
}

/**
 * Computes active offline reservations held by all non-revoked registers.
 * Expiration or pendingRevocation does NOT release reserved quota automatically,
 * because a disconnected register may already have consumed it offline.
 */
export async function getProductReservedOfflineScaled(
  tx: Prisma.TransactionClient,
  storeId: string,
  productId: string,
  excludeRegisterId?: string
): Promise<number> {
  const quotas = await tx.offlineQuota.findMany({
    where: {
      storeId,
      productId,
      ...(excludeRegisterId ? { registerId: { not: excludeRegisterId } } : {}),
      register: { revokedAt: null },
    },
    select: { allocatedScaled: true, consumedOfflineScaled: true },
  });
  return quotas.reduce(
    (sum, q) => sum + Math.max(0, q.allocatedScaled - q.consumedOfflineScaled),
    0
  );
}

export async function getProductOnlineAvailableScaled(
  tx: Prisma.TransactionClient,
  storeId: string,
  productId: string,
  todayIso: string
): Promise<{
  physicalStockScaled: number;
  reservedOfflineScaled: number;
  onlineAvailableScaled: number;
  batches: BatchStockInfo[];
}> {
  const fefo = await getProductFefoStock(tx, storeId, productId, todayIso);
  const reservedOfflineScaled = await getProductReservedOfflineScaled(tx, storeId, productId);
  return {
    physicalStockScaled: fefo.totalAvailableScaled,
    reservedOfflineScaled,
    onlineAvailableScaled: Math.max(0, fefo.totalAvailableScaled - reservedOfflineScaled),
    batches: fefo.batches,
  };
}

export function allocateFromFefoBatches(
  batches: BatchStockInfo[],
  qtyScaled: number
): { batchId: string; qty: number; cost: number | null }[] | null {
  let rest = qtyScaled;
  const selected: { batchId: string; qty: number; cost: number | null }[] = [];
  for (const batch of batches) {
    const take = Math.min(rest, batch.remainingScaled);
    if (take > 0) {
      selected.push({ batchId: batch.batchId, qty: take, cost: batch.unitCostMinor });
      rest -= take;
    }
    if (rest === 0) break;
  }
  return rest === 0 ? selected : null;
}

/**
 * Pure helper for default offline quota distribution across offline-enabled registers.
 * Splits integer whole units (multiples of quantityScale) fairly without ever exceeding
 * availableStockScaled.
 */
export function computeDefaultQuotaDistribution(
  availableStockScaled: number,
  quantityScale: number,
  registerIds: string[]
): Map<string, number> {
  const result = new Map<string, number>();
  for (const id of registerIds) result.set(id, 0);
  if (registerIds.length === 0 || availableStockScaled <= 0 || quantityScale <= 0) {
    return result;
  }
  const wholeUnits = Math.floor(availableStockScaled / quantityScale);
  if (wholeUnits <= 0) return result;

  const baseUnits = Math.floor(wholeUnits / registerIds.length);
  let remainderUnits = wholeUnits % registerIds.length;
  for (const id of registerIds) {
    const extra = remainderUnits > 0 ? 1 : 0;
    if (remainderUnits > 0) remainderUnits--;
    result.set(id, (baseUnits + extra) * quantityScale);
  }
  return result;
}
