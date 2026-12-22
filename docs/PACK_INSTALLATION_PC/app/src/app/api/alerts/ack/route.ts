import { NextRequest, NextResponse } from 'next/server';
import { prisma } from '@/lib/prisma';
import { businessOwner, lockOwnerSession } from '@/lib/business-auth';
export async function POST(req: NextRequest) {
  const user = await businessOwner(req);
  if (!user) return NextResponse.json({ error: 'unauthorized' }, { status: 401 });
  try {
    const { type, entityId } = await req.json();
    if (!['expire', 'peremption', 'rupture', 'stock-faible'].includes(type) || typeof entityId !== 'string') return NextResponse.json({ error: 'invalid_input' }, { status: 400 });
    const outcome = await prisma.$transaction(async tx => {
      await tx.$queryRaw`SELECT id FROM "Store" WHERE id = ${user.storeId} FOR UPDATE`;
      if (!(await lockOwnerSession(tx, user))) return 'unauthorized';
      const exists = ['expire', 'peremption'].includes(type) ? await tx.stockBatch.findFirst({ where: { id: entityId, product: { storeId: user.storeId } }, select: { id: true } }) : await tx.product.findFirst({ where: { id: entityId, storeId: user.storeId }, select: { id: true } });
      if (!exists) return 'not_found';
      await tx.alertAcknowledgement.create({ data: { id: crypto.randomUUID(), storeId: user.storeId, alertType: type, entityId, userId: user.id, acknowledgedAtUtc: new Date() } });
      return 'ok';
    });
    if (outcome !== 'ok') return NextResponse.json({ error: outcome }, { status: outcome === 'unauthorized' ? 401 : 404 });
    return NextResponse.json({ ok: true });
  } catch { return NextResponse.json({ error: 'service_unavailable' }, { status: 503 }); }
}
