import { NextRequest, NextResponse } from 'next/server';
import { authenticateBusinessActor } from '@/lib/permissions';
import { prisma } from '@/lib/prisma';
export async function POST(req: NextRequest) {
  const user = await authenticateBusinessActor(req);
  if (!user) return NextResponse.json({ error: 'unauthorized' }, { status: 401 });
  try {
    await prisma.$transaction(async tx => {
      await tx.$queryRaw`SELECT id FROM "LocalUser" WHERE id = ${user.id} FOR UPDATE`;
      await tx.authSession.updateMany({ where: { id: user.sessionId, userId: user.id, storeId: user.storeId, revokedAt: null }, data: { revokedAt: new Date() } });
      await tx.scanSession.updateMany({ where: { ownerId: user.id, storeId: user.storeId, revokedAt: null }, data: { revokedAt: new Date() } });
    });
    const res = NextResponse.json({ ok: true });
    res.cookies.set('tsenako_session', '', { httpOnly: true, sameSite: 'lax', secure: req.nextUrl.protocol === 'https:', path: '/', maxAge: 0 });
    return res;
  } catch { return NextResponse.json({ error: 'service_unavailable' }, { status: 503 }); }
}
