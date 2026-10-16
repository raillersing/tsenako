import { NextRequest, NextResponse } from 'next/server';
import { prisma } from '@/lib/prisma';
import { verifyPassword, signSession } from '@/lib/auth';

export async function POST(req: NextRequest) {
  try {
    const { pin, storeId } = await req.json();
    const where: any = { role: 'owner' };
    if (storeId) where.storeId = storeId;
    const owner = await prisma.localUser.findFirst({ where });
    if (!owner?.pinHash) return NextResponse.json({ error: 'no-pin' }, { status: 401 });
    const ok = await verifyPassword(`pin:${pin}`, owner.pinHash);
    if (!ok) return NextResponse.json({ error: 'invalid-pin' }, { status: 401 });
    const token = await signSession({ userId: owner.id, storeId: owner.storeId, role: owner.role });
    const res = NextResponse.json({ ok: true, storeId: owner.storeId });
    res.cookies.set('tsenako_session', token, { httpOnly: true, sameSite: 'lax', path: '/', maxAge: 43200 });
    return res;
  } catch (e: any) {
    return NextResponse.json({ error: 'databaseError' }, { status: 500 });
  }
}
