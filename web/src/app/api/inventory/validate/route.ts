import { NextRequest, NextResponse } from 'next/server';
import { prisma } from '@/lib/prisma';
import { randomUUID } from 'crypto';

export async function POST(req: NextRequest) {
  try {
    const { lines, storeId } = await req.json();
    const store = storeId ?? (await prisma.store.findFirst())?.id;
    if (!store) return NextResponse.json({ error: 'no-store' }, { status: 400 });
    const now = new Date();
    const countId = randomUUID();
    const opId = randomUUID();
    await prisma.$transaction(async (tx) => {
      await tx.inventoryCount.create({ data: { id: countId, storeId: store, status: 'validated', countDate: now, operationId: opId, createdAtUtc: now } });
      for (const l of lines ?? []) {
        await tx.inventoryCountLine.create({
          data: { id: randomUUID(), inventoryCountId: countId, productId: l.productId, countedQuantityScaled: Math.round(Number(l.counted) * 1000), createdAtUtc: now },
        });
        // Mouvement d'ajustement (écart calculé serveur en V2 — ici ajustement simple)
        await tx.stockMovement.create({
          data: { id: randomUUID(), storeId: store, productId: l.productId, movementType: 'adjustment', quantitySignedScaled: 0, operationId: opId, sourceId: countId, movementDate: now, createdAtUtc: now },
        });
      }
    });
    return NextResponse.json({ id: countId });
  } catch (e: any) {
    return NextResponse.json({ error: 'databaseError' }, { status: 500 });
  }
}
