import { NextRequest, NextResponse } from 'next/server';
import { prisma } from '@/lib/prisma';
import { businessOwner, lockOwnerSession } from '@/lib/business-auth';
import { normalizeBarcode } from '@/domain/barcode';

const json = (data: unknown, status = 200) =>
  NextResponse.json(data, { status, headers: { 'Cache-Control': 'no-store' } });

export async function PATCH(
  req: NextRequest,
  context: { params: Promise<{ id: string }> }
) {
  const user = await businessOwner(req);
  if (!user) return json({ error: 'unauthorized' }, 401);

  try {
    const { id } = await context.params;
    if (!id || id.length > 100) return json({ error: 'invalid_id' }, 400);
    const b = await req.json();

    const updated = await prisma.$transaction(async (tx) => {
      await tx.$queryRaw`SELECT id FROM "Store" WHERE id = ${user.storeId} FOR UPDATE`;
      if (!(await lockOwnerSession(tx, user))) throw new Error('unauthorized');

      const existing = await tx.product.findFirst({
        where: { id, storeId: user.storeId },
      });
      if (!existing) throw new Error('not_found');

      const data: any = {};
      if (typeof b.name === 'string') {
        const trimmed = b.name.trim();
        if (!trimmed || trimmed.length > 150) throw new Error('invalid_input');
        data.name = trimmed;
      }
      if (b.salePriceMinor !== undefined) {
        if (!Number.isSafeInteger(b.salePriceMinor) || b.salePriceMinor < 0 || b.salePriceMinor > 2147483647) {
          throw new Error('invalid_input');
        }
        data.salePriceMinor = b.salePriceMinor;
      }
      if (b.minStockScaled !== undefined) {
        if (!Number.isSafeInteger(b.minStockScaled) || b.minStockScaled < 0 || b.minStockScaled > 2147483647) {
          throw new Error('invalid_input');
        }
        data.minStockScaled = b.minStockScaled;
      }
      if (typeof b.archived === 'boolean') {
        data.archived = b.archived;
      }

      const barcode = typeof b.barcode === 'string' ? normalizeBarcode(b.barcode) : '';
      if (barcode.length > 128) throw new Error('invalid_input');
      if (barcode) {
        const conflict = await tx.productBarcode.findFirst({
          where: {
            normalizedCode: barcode,
            active: true,
            productId: { not: existing.id },
            product: { storeId: user.storeId },
          },
        });
        if (conflict) throw new Error('duplicate_code');
      }

      const store = await tx.store.update({
        where: { id: user.storeId },
        data: { catalogVersion: { increment: 1 } },
        select: { catalogVersion: true },
      });

      data.syncVersion = store.catalogVersion;

      if (barcode) {
        const alreadyOnProduct = await tx.productBarcode.findFirst({
          where: { productId: existing.id, normalizedCode: barcode, active: true },
        });
        if (!alreadyOnProduct) {
          await tx.productBarcode.create({
            data: {
              id: crypto.randomUUID(),
              productId: existing.id,
              rawCode: b.barcode,
              normalizedCode: barcode,
            },
          });
        }
      }

      return tx.product.update({
        where: { id: existing.id },
        data,
        include: { barcodes: { where: { active: true } } },
      });
    });

    return json(updated);
  } catch (e: any) {
    if (e?.message === 'unauthorized') return json({ error: 'unauthorized' }, 401);
    if (e?.message === 'not_found') return json({ error: 'not_found' }, 404);
    if (e?.message === 'invalid_input') return json({ error: 'invalid_input' }, 400);
    if (e?.message === 'duplicate_code') return json({ error: 'duplicate_code' }, 409);
    return json({ error: 'service_unavailable' }, 503);
  }
}
