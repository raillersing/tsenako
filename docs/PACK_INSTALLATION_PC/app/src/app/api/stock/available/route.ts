import { NextRequest, NextResponse } from 'next/server';
import { prisma } from '@/lib/prisma';
import { businessOwner } from '@/lib/business-auth';

// Disponibilité par produit : lots + mouvements → FEFO (prot EST clié depuis /stock/q/[code])
export async function GET(req: NextRequest) {
  const user = await businessOwner(req);
  if (!user) return NextResponse.json({ error: 'unauthorized' }, { status: 401 });
  try {
    const { searchParams } = new URL(req.url);
    const productId = searchParams.get('productId');
    if (!productId) return NextResponse.json([], { status: 400 });
    if (!(await prisma.product.findFirst({ where: { id: productId, storeId: user.storeId } }))) return NextResponse.json({ error: 'not_found' }, { status: 404 });
    const [batches, movements] = await Promise.all([
      prisma.stockBatch.findMany({ where: { productId, product: { storeId: user.storeId } } }),
      prisma.stockMovement.findMany({ where: { storeId: user.storeId, productId, batchId: { not: null } }, select: { batchId: true, quantitySignedScaled: true } }),
    ]);
    const remaining = new Map<string, number>();
    for (const m of movements) {
      remaining.set(m.batchId!, (remaining.get(m.batchId!) ?? 0) + m.quantitySignedScaled);
    }
    return NextResponse.json(
      batches
        .map((b) => ({ batchId: b.id, expiryDate: b.expiryDate?.toISOString() ?? null, availableScaled: remaining.get(b.id) ?? 0, unitCostMinor: b.unitCostMinor }))
        .sort((a, b) => {
          const ae = a.expiryDate ?? '9999';
          const be = b.expiryDate ?? '9999';
          return ae < be ? -1 : ae > be ? 1 : 0;
        }),
    );
  } catch {
    return NextResponse.json({ error: 'service_unavailable' }, { status: 503 });
  }
}
