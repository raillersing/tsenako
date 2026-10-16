import { NextRequest, NextResponse } from 'next/server';
import { prisma } from '@/lib/prisma';

// Alertes péremption (3/7/14/30j) + stock critique/faible/épuisé
export async function GET(req: NextRequest) {
  try {
    const { searchParams } = new URL(req.url);
    const storeId = searchParams.get('storeId') ?? (await prisma.store.findFirst())?.id;
    if (!storeId) return NextResponse.json([]);
    const batches = await prisma.stockBatch.findMany({ where: { product: { storeId } }, include: { product: true } });
    const movements = await prisma.stockMovement.findMany({ where: { storeId } });
    const remaining = new Map<string, number>();
    for (const m of movements) {
      if (!m.batchId) continue;
      remaining.set(m.batchId, (remaining.get(m.batchId) ?? 0) + m.quantitySignedScaled);
    }
    const today = new Date(); today.setHours(0, 0, 0, 0);
    const alerts: any[] = [];
    for (const b of batches) {
      const rem = remaining.get(b.id) ?? 0;
      if (rem <= 0) continue;
      if (b.expiryDate) {
        const days = Math.round((b.expiryDate.getTime() - today.getTime()) / 86400000);
        if (days <= 30) alerts.push({ type: days < 0 ? 'expire' : 'peremption', entityId: b.id, productId: b.productId, days });
      }
      const prod = b.product as any;
      if (prod && rem <= (prod.minStockScaled ?? 0)) {
        alerts.push({ type: rem <= 0 ? 'rupture' : 'stock-faible', entityId: b.productId, remaining: rem });
      }
    }
    // Filtre accusés
    const acks = await prisma.alertAcknowledgement.findMany({ where: { storeId } });
    const acked = new Set(acks.map((a) => `${a.alertType}:${a.entityId}`));
    return NextResponse.json(alerts.filter((a) => !acked.has(`${a.type}:${a.entityId}`)).slice(0, 200));
  } catch {
    return NextResponse.json([]);
  }
}
