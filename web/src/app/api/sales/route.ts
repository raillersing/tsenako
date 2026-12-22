import { NextRequest, NextResponse } from 'next/server';
import { createHash, randomUUID } from 'node:crypto';
import { prisma } from '@/lib/prisma';
import { isUuid } from '@/lib/business-auth';
import { authenticateBusinessActor, lockActorSession } from '@/lib/permissions';
import { getProductReservedOfflineScaled } from '@/lib/stock-quotas';

class Invalid extends Error { constructor(public code: string, public status = 400) { super(code); } }
const json = (data: unknown, status = 200) => NextResponse.json(data, { status, headers: { 'Cache-Control': 'no-store' } });
const maxInt = 2147483647;
export async function GET(req: NextRequest) {
  const user = await authenticateBusinessActor(req);
  if (!user) return json({ error: 'unauthorized' }, 401);
  try {
    const params = new URL(req.url).searchParams;
    const limitRaw = Number(params.get('limit') ?? '100');
    const limit = Number.isSafeInteger(limitRaw) && limitRaw > 0 ? Math.min(limitRaw, 200) : 100;
    const cursorId = params.get('cursor')?.trim() || undefined;
    const sales = await prisma.sale.findMany({
      where: { storeId: user.storeId },
      include: {
        lines: { include: { returnLines: true } },
        payments: true,
        returns: { include: { lines: true } },
        register: { select: { id: true, name: true } },
      },
      orderBy: [{ saleDate: 'desc' }, { id: 'desc' }],
      ...(cursorId ? { cursor: { id: cursorId }, skip: 1 } : {}),
      take: limit + 1,
    });
    const hasMore = sales.length > limit;
    const page = hasMore ? sales.slice(0, limit) : sales;
    const nextCursor = hasMore && page.length > 0 ? page[page.length - 1].id : null;
    const sanitized =
      user.role === 'cashier'
        ? page.map((s) => ({
            ...s,
            lines: s.lines.map(({ unitCostSnapshotMinor: _cost, ...rest }) => rest),
          }))
        : page;
    return json({ sales: sanitized, nextCursor, hasMore });
  } catch {
    return json({ error: 'service_unavailable' }, 503);
  }
}
export async function POST(req: NextRequest) {
  const user = await authenticateBusinessActor(req);
  if (!user) return json({ error: 'unauthorized' }, 401);
  try {
    const b = await req.json();
    if (!b || !isUuid(b.operationId) || !Array.isArray(b.lines) || b.lines.length < 1 || b.lines.length > 100) throw new Invalid('invalid_input');
    if (b.storeId && b.storeId !== user.storeId) throw new Invalid('wrong_store', 403);
    if (b.cashAccountId != null && (typeof b.cashAccountId !== 'string' || b.cashAccountId.length > 100)) throw new Invalid('invalid_input');
    const quantities = new Map<string, number>();
    const expectedPrices = new Map<string, number>();
    for (const line of b.lines) {
      const id = line?.product?.id;
      if (typeof id !== 'string' || !id || id.length > 100 || !Number.isSafeInteger(line.qty) || line.qty <= 0 || line.qty > maxInt || !Number.isSafeInteger(line.product.salePriceMinor) || line.product.salePriceMinor < 0 || line.product.salePriceMinor > maxInt) throw new Invalid('invalid_input');
      if (expectedPrices.has(id) && expectedPrices.get(id) !== line.product.salePriceMinor) throw new Invalid('invalid_input');
      expectedPrices.set(id, line.product.salePriceMinor);
      const sum = (quantities.get(id) ?? 0) + line.qty;
      if (!Number.isSafeInteger(sum) || sum > maxInt) throw new Invalid('invalid_input');
      quantities.set(id, sum);
    }
    const lines = [...quantities].sort(([a], [b]) => a.localeCompare(b)).map(([id, qty]) => ({ id, qty, expectedPrice: expectedPrices.get(id)! }));
    const accountId = b.cashAccountId || null;
    const digest = createHash('sha256').update(JSON.stringify({ kind: 'sale', lines, accountId })).digest('hex');
    const result = await prisma.$transaction(async tx => {
      await tx.$queryRaw`SELECT id FROM "Store" WHERE id = ${user.storeId} FOR UPDATE`;
      if (!(await lockActorSession(tx, user))) throw new Invalid('unauthorized', 401);
      const previous = await tx.businessOperation.findUnique({ where: { id: b.operationId } });
      if (previous) {
        if (previous.storeId !== user.storeId || previous.kind !== 'sale' || previous.requestHash !== digest) throw new Invalid('operation_conflict', 409);
        return { id: previous.resultId, duplicate: true };
      }
      if (await tx.sale.findUnique({ where: { operationId: b.operationId } })) throw new Invalid('operation_conflict', 409);
      const store = await tx.store.findUniqueOrThrow({ where: { id: user.storeId }, select: { timezone: true } });
      let today: string;
      try { const parts = new Intl.DateTimeFormat('en-CA', { timeZone: store.timezone, year: 'numeric', month: '2-digit', day: '2-digit' }).formatToParts(new Date()); const val = (type: string) => parts.find(p => p.type === type)?.value; today = `${val('year')}-${val('month')}-${val('day')}`; }
      catch { throw new Invalid('invalid_store_timezone', 409); }
      const products = await tx.product.findMany({ where: { id: { in: lines.map(l => l.id) }, storeId: user.storeId, archived: false } });
      if (products.length !== lines.length) throw new Invalid('product_not_found', 404);
      const byId = new Map(products.map(p => [p.id, p]));
      const cash = await tx.cashAccount.findFirst({ where: { storeId: user.storeId, active: true, ...(accountId ? { id: accountId } : { accountType: 'cash' }) }, orderBy: { createdAtUtc: 'asc' } });
      if (!cash) throw new Invalid('cash_account_not_found', 409);
      const allocations = new Map<string, { batchId: string; qty: number; cost: number | null }[]>();
      let total = 0;
      for (const line of lines) {
        const product = byId.get(line.id)!;
        if (line.expectedPrice !== product.salePriceMinor) throw new Invalid('price_changed', 409);
        const qtyScaled = line.qty * product.quantityScale;
        const lineTotal = line.qty * product.salePriceMinor;
        if (!Number.isSafeInteger(qtyScaled) || qtyScaled > maxInt || product.quantityScale <= 0 || product.salePriceMinor < 0 || !Number.isSafeInteger(lineTotal) || lineTotal > maxInt || total + lineTotal > maxInt) throw new Invalid('amount_out_of_range');
        total += lineTotal;
        const batches = await tx.stockBatch.findMany({ where: { productId: product.id, product: { storeId: user.storeId } }, orderBy: [{ expiryDate: { sort: 'asc', nulls: 'last' } }, { receivedDate: 'asc' }, { id: 'asc' }] });
        const movements = await tx.stockMovement.groupBy({ by: ['batchId'], where: { storeId: user.storeId, productId: product.id, batchId: { in: batches.map(b => b.id) } }, _sum: { quantitySignedScaled: true } });
        const remaining = new Map(movements.map(m => [m.batchId, m._sum.quantitySignedScaled ?? 0]));
        const reservedOffline = await getProductReservedOfflineScaled(tx, user.storeId, product.id);
        let physicalTotal = 0;
        for (const batch of batches) {
          if (batch.expiryDate && batch.expiryDate.toISOString().slice(0, 10) < today) continue;
          physicalTotal += Math.max(0, remaining.get(batch.id) ?? 0);
        }
        if (physicalTotal - reservedOffline < qtyScaled) throw new Invalid('insufficient_stock', 409);
        let rest = qtyScaled; const selected: { batchId: string; qty: number; cost: number | null }[] = [];
        for (const batch of batches) {
          if (batch.expiryDate && batch.expiryDate.toISOString().slice(0, 10) < today) continue;
          const take = Math.min(rest, Math.max(0, remaining.get(batch.id) ?? 0));
          if (take > 0) { selected.push({ batchId: batch.id, qty: take, cost: batch.unitCostMinor }); rest -= take; }
          if (!rest) break;
        }
        if (rest) throw new Invalid('insufficient_stock', 409);
        allocations.set(product.id, selected);
      }
      const now = new Date(); const saleId = randomUUID();
      await tx.sale.create({ data: { id: saleId, storeId: user.storeId, documentNumber: `V-${saleId.slice(0, 8).toUpperCase()}`, operationId: b.operationId, totalMinor: total, netAmountMinor: total, status: 'final', saleDate: now, createdAtUtc: now } });
      for (const line of lines) {
        const product = byId.get(line.id)!; const selected = allocations.get(line.id)!; const qtyScaled = line.qty * product.quantityScale; const lineId = randomUUID();
        const costSum = selected.reduce((sum, allocation) => sum + BigInt(allocation.cost ?? 0) * BigInt(allocation.qty), 0n);
        const unitCost = selected.some(allocation => allocation.cost == null) ? null : Number((costSum + BigInt(Math.floor(qtyScaled / 2))) / BigInt(qtyScaled));
        await tx.saleLine.create({ data: { id: lineId, saleId, productId: product.id, productNameSnapshot: product.name, quantityScaled: qtyScaled, unitPriceMinor: product.salePriceMinor, lineTotalMinor: line.qty * product.salePriceMinor, unitCostSnapshotMinor: unitCost, createdAtUtc: now } });
        for (const allocation of selected) {
          await tx.saleBatchAllocation.create({ data: { id: randomUUID(), saleLineId: lineId, batchId: allocation.batchId, quantityAllocatedScaled: allocation.qty, unitCostMinor: allocation.cost, createdAtUtc: now } });
          await tx.stockMovement.create({ data: { id: randomUUID(), storeId: user.storeId, productId: product.id, batchId: allocation.batchId, movementType: 'sale_out', quantitySignedScaled: -allocation.qty, unitCostMinor: allocation.cost, operationId: b.operationId, sourceId: lineId, movementDate: now, createdAtUtc: now } });
        }
      }
      await tx.payment.create({ data: { id: randomUUID(), saleId, cashAccountId: cash.id, paymentType: 'cash', amountMinor: total, paymentDate: now, createdAtUtc: now } });
      await tx.cashLedgerEntry.create({ data: { id: randomUUID(), cashAccountId: cash.id, entryType: 'sale_in', amountSignedMinor: total, sourceType: 'sale', sourceId: saleId, operationId: b.operationId, entryDate: now, createdAtUtc: now } });
      await tx.businessOperation.create({ data: { id: b.operationId, storeId: user.storeId, kind: 'sale', requestHash: digest, resultId: saleId } });
      return { id: saleId, duplicate: false };
    }, { timeout: 30000 });
    return json(result);
  } catch (e: any) {
    if (e instanceof Invalid) return json({ error: e.code }, e.status);
    if (e?.code === 'P2002') return json({ error: 'operation_conflict' }, 409);
    return json({ error: 'service_unavailable' }, 503);
  }
}
