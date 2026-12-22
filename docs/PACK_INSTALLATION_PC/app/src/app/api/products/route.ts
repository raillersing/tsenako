import { NextRequest, NextResponse } from 'next/server';
import { prisma } from '@/lib/prisma';
import { businessOwner, lockOwnerSession } from '@/lib/business-auth';
import { authenticateBusinessActor } from '@/lib/permissions';
import { normalizeBarcode } from '@/domain/barcode';

const json = (data: unknown, status = 200) => NextResponse.json(data, { status, headers: { 'Cache-Control': 'no-store' } });
export async function GET(req: NextRequest) {
  const user = await authenticateBusinessActor(req);
  if (!user) return json({ error: 'unauthorized' }, 401);
  try {
    const params = new URL(req.url).searchParams;
    const requestedLimit = Number(params.get('limit') ?? 100);
    const limit = Number.isInteger(requestedLimit) && requestedLimit > 0 ? Math.min(requestedLimit, 500) : 100;
    const q = (params.get('q') ?? '').slice(0, 150);
    const barcode = normalizeBarcode((params.get('barcode') ?? '').slice(0, 128));
    const products = await prisma.product.findMany({
      where: { storeId: user.storeId, archived: false, ...(barcode ? { barcodes: { some: { normalizedCode: barcode, active: true } } } : q ? { OR: [{ name: { contains: q, mode: 'insensitive' } }, { internalCode: { contains: q, mode: 'insensitive' } }, { barcodes: { some: { normalizedCode: { contains: q, mode: 'insensitive' }, active: true } } }] } : {}) },
      take: limit, orderBy: { updatedAtUtc: 'desc' },
    });
    return json(products);
  } catch { return json({ error: 'service_unavailable' }, 503); }
}
export async function POST(req: NextRequest) {
  const user = await businessOwner(req);
  if (!user) return json({ error: 'unauthorized' }, 401);
  try {
    const b = await req.json();
    if (!b || typeof b.name !== 'string' || !b.name.trim() || b.name.trim().length > 150 || typeof b.internalCode !== 'string' || !b.internalCode.trim() || b.internalCode.trim().length > 100 || !Number.isSafeInteger(b.salePriceMinor) || b.salePriceMinor < 0 || b.salePriceMinor > 2147483647) return json({ error: 'invalid_input' }, 400);
    if (b.storeId && b.storeId !== user.storeId) return json({ error: 'wrong_store' }, 403);
    if (b.quantityScale != null && (!Number.isSafeInteger(b.quantityScale) || b.quantityScale <= 0 || b.quantityScale > 1000000)) return json({ error: 'invalid_input' }, 400);
    const barcode = typeof b.barcode === 'string' ? normalizeBarcode(b.barcode) : '';
    if (barcode.length > 128) return json({ error: 'invalid_input' }, 400);
    const product = await prisma.$transaction(async tx => {
      await tx.$queryRaw`SELECT id FROM "Store" WHERE id = ${user.storeId} FOR UPDATE`;
      if (!(await lockOwnerSession(tx, user))) throw new Error('unauthorized');
      if (barcode && await tx.productBarcode.findFirst({ where: { normalizedCode: barcode, active: true, product: { storeId: user.storeId } } })) throw new Error('barcode_exists');
      const store = await tx.store.update({ where: { id: user.storeId }, data: { catalogVersion: { increment: 1 } }, select: { catalogVersion: true } });
      return tx.product.create({ data: {
        id: crypto.randomUUID(), storeId: user.storeId, internalCode: b.internalCode.trim(), name: b.name.trim(), unit: 'pcs', quantityScale: b.quantityScale ?? 1000, salePriceMinor: b.salePriceMinor, syncVersion: store.catalogVersion,
        ...(barcode ? { barcodes: { create: { id: crypto.randomUUID(), rawCode: b.barcode, normalizedCode: barcode } } } : {}),
      } });
    });
    return json(product);
  } catch (e: any) {
    if (e?.message === 'unauthorized') return json({ error: 'unauthorized' }, 401);
    if (e?.message === 'barcode_exists' || e?.code === 'P2002') return json({ error: 'duplicate_code' }, 409);
    return json({ error: 'service_unavailable' }, 503);
  }
}
