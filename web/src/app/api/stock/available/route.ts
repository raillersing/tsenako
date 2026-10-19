import { NextRequest, NextResponse } from 'next/server';
import { prisma } from '@/lib/prisma';

// Disponibilité par produit : lots + mouvements → FEFO (prot EST clié depuis /stock/q/[code])
export async function GET(req: NextRequest) {
  try {
    const { searchParams } = new URL(req.url);
    const productId = searchParams.get('productId');
    if (!productId) return NextResponse.json([], { status: 400 });
    const [batches, movements] = await Promise.all([
      prisma.stockBatch.findMany({ where: { productId } }),
      prisma.stockMovement.findMany({ where: { productId, batchId: { not: null } }, select: { batchId: true, quantitySignedScaled: true } }),
    ]);
    const remaining = new Map<string, number>();
    for (const m of movements) {
      remaining.set(m.batchId!, (remaining.get(m.batchId!) ?? 0) + m.quantitySignedScaled);
    }
    return NextResponse.json(
      batches
        .map((b) => ({ batchId: b.id, expiryDate: b.expiryDate?.toISOString() ?? null, availableScaled: remaining.get(b.id) ?? 0, unitCostMinor: b.unitCostMinor }))
        .sort((a, b) => (a.expiryDate ?? '9999') < (b.expiryDate ?? '9999') ? -1 : 1),
    );
  } catch {
    return NextResponse.json([]);
  }
}
