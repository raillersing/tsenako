import { NextRequest, NextResponse } from 'next/server';
import { prisma } from '@/lib/prisma';
import { randomUUID } from 'crypto';

export async function POST(req: NextRequest) {
  try {
    const { type, entityId, storeId, userId } = await req.json();
    const store = storeId ?? (await prisma.store.findFirst())?.id;
    const user = userId ?? (await prisma.localUser.findFirst({ where: { storeId: store } }))?.id;
    if (!store || !user) return NextResponse.json({ error: 'no-store' }, { status: 400 });
    await prisma.alertAcknowledgement.create({
      data: { id: randomUUID(), storeId: store, alertType: type, entityId, userId: user, acknowledgedAtUtc: new Date() },
    });
    return NextResponse.json({ ok: true });
  } catch (e: any) {
    return NextResponse.json({ error: 'databaseError' }, { status: 500 });
  }
}
