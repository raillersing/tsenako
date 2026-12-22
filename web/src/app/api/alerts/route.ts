import { NextRequest, NextResponse } from 'next/server';
import { prisma } from '@/lib/prisma';
import { businessOwner } from '@/lib/business-auth';
import { getStoreTodayIso } from '@/lib/stock-quotas';

// Alertes péremption (3/7/14/30j) + stock critique/faible/épuisé (agrégées par produit).
export async function GET(req: NextRequest) {
  const user = await businessOwner(req);
  if (!user) return NextResponse.json({ error: 'unauthorized' }, { status: 401, headers: { 'Cache-Control': 'no-store' } });
  try {
    const { searchParams } = new URL(req.url);
    const requestedStore = searchParams.get('storeId');
    if (requestedStore && requestedStore !== user.storeId) {
      return NextResponse.json({ error: 'forbidden' }, { status: 403, headers: { 'Cache-Control': 'no-store' } });
    }
    const storeId = user.storeId;

    const [todayIso, products, batches, movements, acks] = await Promise.all([
      prisma.$transaction((tx) => getStoreTodayIso(tx, storeId)),
      prisma.product.findMany({
        where: { storeId, archived: false },
        select: { id: true, name: true, minStockScaled: true },
      }),
      prisma.stockBatch.findMany({
        where: { product: { storeId, archived: false } },
        select: { id: true, productId: true, expiryDate: true, product: { select: { name: true } } },
      }),
      prisma.stockMovement.groupBy({
        by: ['batchId'],
        where: { storeId, batchId: { not: null } },
        _sum: { quantitySignedScaled: true },
      }),
      prisma.alertAcknowledgement.findMany({
        where: { storeId },
        select: { alertType: true, entityId: true },
      }),
    ]);

    const todayMs = Date.parse(`${todayIso}T00:00:00.000Z`);
    const remainingByBatch = new Map<string, number>(
      movements.map((m) => [m.batchId ?? '', m._sum.quantitySignedScaled ?? 0])
    );

    const alerts: Array<{
      type: 'expire' | 'peremption' | 'rupture' | 'stock-faible';
      entityId: string;
      productId: string;
      productName: string;
      days?: number;
      remaining?: number;
    }> = [];

    const validStockByProduct = new Map<string, number>();

    for (const b of batches) {
      const rem = Math.max(0, remainingByBatch.get(b.id) ?? 0);
      if (rem <= 0) continue;

      let expired = false;
      if (b.expiryDate) {
        const expiryIso = b.expiryDate.toISOString().slice(0, 10);
        const days = Math.round((Date.parse(`${expiryIso}T00:00:00.000Z`) - todayMs) / 86400000);
        if (days < 0) expired = true;
        if (days <= 30) {
          alerts.push({
            type: days < 0 ? 'expire' : 'peremption',
            entityId: b.id,
            productId: b.productId,
            productName: b.product.name,
            days,
          });
        }
      }

      if (!expired) {
        validStockByProduct.set(b.productId, (validStockByProduct.get(b.productId) ?? 0) + rem);
      }
    }

    for (const p of products) {
      const total = validStockByProduct.get(p.id) ?? 0;
      if (total <= 0) {
        alerts.push({
          type: 'rupture',
          entityId: p.id,
          productId: p.id,
          productName: p.name,
          remaining: 0,
        });
      } else if (p.minStockScaled > 0 && total <= p.minStockScaled) {
        alerts.push({
          type: 'stock-faible',
          entityId: p.id,
          productId: p.id,
          productName: p.name,
          remaining: total,
        });
      }
    }

    const acked = new Set(acks.map((a) => `${a.alertType}:${a.entityId}`));
    return NextResponse.json(
      alerts.filter((a) => !acked.has(`${a.type}:${a.entityId}`)).slice(0, 200),
      { headers: { 'Cache-Control': 'no-store' } }
    );
  } catch {
    return NextResponse.json({ error: 'service_unavailable' }, { status: 503, headers: { 'Cache-Control': 'no-store' } });
  }
}
