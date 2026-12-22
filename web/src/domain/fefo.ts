// Port de StockRepository.getAvailableBatches + allocateFefo (FEFO strict).
export interface Batch {
  id: string;
  productId: string;
  lotNumber?: string | null;
  expiryDate?: string | null; // civil ISO YYYY-MM-DD
  receivedDate: string; // ISO datetime
  unitCostMinor?: number | null;
}

export interface Movement {
  batchId?: string | null;
  productId: string;
  quantitySignedScaled: number;
}

export interface BatchAvailability {
  batchId: string;
  productId: string;
  lotNumber?: string | null;
  expiryDate?: string | null;
  availableScaled: number;
  unitCostMinor: number | null;
}

export interface Allocation {
  batchId: string;
  quantityAllocatedScaled: number;
  unitCostMinor: number | null;
}

function civilToTime(iso: string | null | undefined): number | null {
  if (!iso) return null;
  const t = Date.parse(iso.length === 10 ? `${iso}T00:00:00Z` : iso);
  return Number.isNaN(t) ? null : t;
}

export function getAvailableBatches(
  productId: string,
  batches: Batch[],
  movements: Movement[],
  todayIso: string,
): BatchAvailability[] {
  const today = civilToTime(todayIso) ?? 0;
  const remaining = new Map<string, number>();
  for (const m of movements) {
    if (m.productId !== productId || !m.batchId) continue;
    remaining.set(m.batchId, (remaining.get(m.batchId) ?? 0) + m.quantitySignedScaled);
  }
  const out: BatchAvailability[] = [];
  for (const b of batches) {
    if (b.productId !== productId) continue;
    const rem = remaining.get(b.id) ?? 0;
    if (rem <= 0) continue;
    const exp = civilToTime(b.expiryDate ?? null);
    if (exp !== null && exp < today) continue; // lot expiré exclu
    out.push({
      batchId: b.id,
      productId: b.productId,
      lotNumber: b.lotNumber,
      expiryDate: b.expiryDate,
      availableScaled: rem,
      unitCostMinor: b.unitCostMinor ?? null,
    });
  }
  // FEFO : expiration la plus proche d'abord, sans date en dernier, puis receivedDate.
  const byReceived = new Map(batches.map((b) => [b.id, b.receivedDate] as const));
  out.sort((a, b) => {
    const ae = civilToTime(a.expiryDate ?? null);
    const be = civilToTime(b.expiryDate ?? null);
    if (ae !== null && be !== null && ae !== be) return ae - be;
    if (ae !== null && be === null) return -1;
    if (ae === null && be !== null) return 1;
    const ar = byReceived.get(a.batchId) ?? '';
    const br = byReceived.get(b.batchId) ?? '';
    if (ar !== br) return ar < br ? -1 : 1;
    return a.batchId.localeCompare(b.batchId);
  });
  return out;
}

export function allocateFefo(
  productId: string,
  quantityScaled: number,
  batches: Batch[],
  movements: Movement[],
  todayIso: string,
): Allocation[] | null {
  if (quantityScaled <= 0) return null;
  const avail = getAvailableBatches(productId, batches, movements, todayIso);
  let rest = quantityScaled;
  const allocs: Allocation[] = [];
  for (const a of avail) {
    if (rest <= 0) break;
    const take = Math.min(rest, a.availableScaled);
    allocs.push({ batchId: a.batchId, quantityAllocatedScaled: take, unitCostMinor: a.unitCostMinor });
    rest -= take;
  }
  if (rest > 0) return null; // stock insuffisant → blocage vente
  return allocs;
}

export function weightedUnitCost(allocs: Allocation[]): number | null {
  if (!allocs.length) return null;
  if (allocs.some((a) => a.unitCostMinor == null)) return null;
  let qty = 0;
  let cost = 0;
  for (const a of allocs) {
    qty += a.quantityAllocatedScaled;
    cost += a.unitCostMinor! * a.quantityAllocatedScaled;
  }
  if (qty <= 0) return null;
  return Math.round(cost / qty);
}
