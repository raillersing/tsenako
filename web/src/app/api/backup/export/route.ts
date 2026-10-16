import { NextResponse } from 'next/server';
import { prisma } from '@/lib/prisma';
import { createHash } from 'crypto';

export async function GET() {
  try {
    const counts: Record<string, number> = {
      products: await prisma.product.count(),
      sales: await prisma.sale.count(),
      movements: await prisma.stockMovement.count(),
    };
    const store = await prisma.store.findFirst();
    const payload = JSON.stringify({ counts, at: new Date().toISOString(), storeId: store?.id });
    const sha256 = createHash('sha256').update(payload).digest('hex');
    return NextResponse.json({ schemaVersion: 2, appVersion: '0.1.0', counts, sha256, encrypted: false, storeId: store?.id });
  } catch (e: any) {
    return NextResponse.json({ error: 'databaseError' }, { status: 500 });
  }
}
