import { NextRequest, NextResponse } from 'next/server';
import { prisma } from '@/lib/prisma';
import { randomUUID } from 'crypto';

export async function POST(req: NextRequest) {
  try {
    const { rows, storeId } = await req.json();
    const store = storeId ?? (await prisma.store.findFirst())?.id;
    if (!store) return NextResponse.json({ error: 'no-store' }, { status: 400 });
    const now = new Date();
    let created = 0;
    for (const r of (rows ?? []).slice(0, 2000)) {
      const name = String(r.name ?? r.Nom ?? '').slice(0, 150);
      if (!name) continue;
      const code = String(r.code ?? r.internalCode ?? `IMP-${created + 1}`).slice(0, 40);
      const price = Number(r.price ?? r.salePriceMinor ?? 0);
      await prisma.product.upsert({
        where: { storeId_internalCode: { storeId: store, internalCode: code } },
        create: { id: randomUUID(), storeId: store, internalCode: code, name, unit: 'pcs', salePriceMinor: price, createdAtUtc: now, updatedAtUtc: now },
        update: { name, salePriceMinor: price, updatedAtUtc: now },
      });
      created++;
    }
    return NextResponse.json({ imported: created });
  } catch (e: any) {
    return NextResponse.json({ error: 'databaseError' }, { status: 500 });
  }
}
