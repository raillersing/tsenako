import { NextRequest, NextResponse } from 'next/server';
import { createHash, randomUUID } from 'node:crypto';
import { prisma } from '@/lib/prisma';
import { isUuid } from '@/lib/business-auth';
import { lockActorSession, requirePermission } from '@/lib/permissions';

class Invalid extends Error { constructor(public code: string, public status = 400) { super(code); } }
const hash = (value: unknown) => createHash('sha256').update(JSON.stringify(value)).digest('hex');
const json = (data: unknown, status = 200) => NextResponse.json(data, { status, headers: { 'Cache-Control': 'no-store' } });
export async function GET(req: NextRequest) {
  const auth = await requirePermission(req, 'receiving.write');
  if (!auth.ok) return json({ error: auth.error }, auth.status);
  const user = auth.actor;
  try { return json(await prisma.product.findMany({ where: { storeId: user.storeId, archived: false }, select: { id: true, storeId: true, name: true, internalCode: true, quantityScale: true }, orderBy: { name: 'asc' }, take: 500 })); }
  catch { return json({ error: 'service_unavailable' }, 503); }
}
export async function POST(req: NextRequest) {
  const auth = await requirePermission(req, 'receiving.write');
  if (!auth.ok) return json({ error: auth.error }, auth.status);
  const user = auth.actor;
  try {
    const b = await req.json();
    if (!b || !isUuid(b.operationId) || typeof b.productId !== 'string' || b.productId.length > 100 || !Number.isSafeInteger(b.qtyScaled) || b.qtyScaled <= 0 || b.qtyScaled > 2147483647 || !Number.isSafeInteger(b.costMinor) || b.costMinor < 0 || b.costMinor > 2147483647) throw new Invalid('invalid_input');
    if (b.storeId && b.storeId !== user.storeId) throw new Invalid('wrong_store', 403);
    const supplierId = b.supplierId || null;
    if (supplierId && (typeof supplierId !== 'string' || supplierId.length > 100)) throw new Invalid('invalid_input');
    const lot = typeof b.lot === 'string' ? b.lot.trim() || null : null;
    if (lot && lot.length > 100) throw new Invalid('invalid_input');
    const expiry = b.expiry || null;
    if (expiry !== null && (typeof expiry !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(expiry) || Number.isNaN(Date.parse(expiry)) || new Date(expiry).toISOString().slice(0, 10) !== expiry)) throw new Invalid('invalid_expiry');
    const digest = hash({ kind: 'receipt', productId: b.productId, qtyScaled: b.qtyScaled, costMinor: b.costMinor, supplierId, lot, expiry });
    const result = await prisma.$transaction(async tx => {
      await tx.$queryRaw`SELECT id FROM "Store" WHERE id = ${user.storeId} FOR UPDATE`;
      if (!(await lockActorSession(tx, user))) throw new Invalid('unauthorized', 401);
      const previous = await tx.businessOperation.findUnique({ where: { id: b.operationId } });
      if (previous) {
        if (previous.storeId !== user.storeId || previous.kind !== 'receipt' || previous.requestHash !== digest) throw new Invalid('operation_conflict', 409);
        return { id: previous.resultId, duplicate: true };
      }
      if (await tx.stockReceipt.findUnique({ where: { operationId: b.operationId } })) throw new Invalid('operation_conflict', 409);
      const product = await tx.product.findFirst({ where: { id: b.productId, storeId: user.storeId, archived: false }, select: { id: true } });
      if (!product) throw new Invalid('product_not_found', 404);
      if (supplierId && !(await tx.supplier.findFirst({ where: { id: supplierId, storeId: user.storeId } }))) throw new Invalid('supplier_not_found', 404);
      const now = new Date(); const receiptId = randomUUID(); const batchId = randomUUID();
      await tx.stockReceipt.create({ data: { id: receiptId, storeId: user.storeId, supplierId, documentNumber: `R-${receiptId.slice(0, 8).toUpperCase()}`, operationId: b.operationId, receiptDate: now, createdAtUtc: now } });
      await tx.stockBatch.create({ data: { id: batchId, productId: product.id, supplierId, lotNumber: lot, expiryDate: expiry ? new Date(expiry+'T00:00:00.000Z') : null, receivedDate: now, unitCostMinor: b.costMinor, createdAtUtc: now } });
      await tx.stockReceiptLine.create({ data: { id: randomUUID(), receiptId, productId: product.id, batchId, quantityReceivedScaled: b.qtyScaled, unitCostMinor: b.costMinor, createdAtUtc: now } });
      await tx.stockMovement.create({ data: { id: randomUUID(), storeId: user.storeId, productId: product.id, batchId, movementType: 'receipt_in', quantitySignedScaled: b.qtyScaled, unitCostMinor: b.costMinor, operationId: b.operationId, sourceId: receiptId, movementDate: now, createdAtUtc: now } });
      await tx.businessOperation.create({ data: { id: b.operationId, storeId: user.storeId, kind: 'receipt', requestHash: digest, resultId: receiptId } });
      return { id: receiptId, duplicate: false };
    });
    return json(result);
  } catch (e: any) {
    if (e instanceof Invalid) return json({ error: e.code }, e.status);
    if (e?.code === 'P2002') return json({ error: 'operation_conflict' }, 409);
    return json({ error: 'service_unavailable' }, 503);
  }
}
