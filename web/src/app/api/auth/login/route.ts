import { NextRequest, NextResponse } from 'next/server';
import { prisma } from '@/lib/prisma';
import { verifyPassword, signSession } from '@/lib/auth';

export async function GET() {
  try { return NextResponse.json(await prisma.store.findMany({ select: { id: true, name: true }, orderBy: { name: 'asc' } }), { headers: { 'Cache-Control': 'no-store' } }); }
  catch { return NextResponse.json({ error: 'service_unavailable' }, { status: 503 }); }
}
export async function POST(req: NextRequest) {
  try {
    const origin = req.headers.get('origin');
    let originHost = '';
    try {
      if (origin) originHost = new URL(origin).host;
    } catch {
      return NextResponse.json({ error: 'unauthorized' }, { status: 403 });
    }
    if (
      !origin ||
      originHost !== req.headers.get('host') ||
      !req.headers.get('content-type')?.toLowerCase().startsWith('application/json') ||
      !process.env.AUTH_SECRET ||
      process.env.AUTH_SECRET.length < 32
    ) {
      return NextResponse.json({ error: 'unauthorized' }, { status: 403 });
    }
    const { pin, storeId } = await req.json();
    if (typeof pin !== 'string' || !/^\d{4,12}$/.test(pin)) return NextResponse.json({ error: 'invalid-pin' }, { status: 401 });
    if (typeof storeId !== 'string' || !storeId || storeId.length > 100) return NextResponse.json({ error: 'store_required' }, { status: 400 });

    const preStore = await prisma.store.findUnique({ where: { id: storeId }, select: { id: true } });
    if (!preStore) return NextResponse.json({ error: 'invalid-pin' }, { status: 401 });

    const nowCheck = new Date();
    const preThrottle = await prisma.loginThrottle.findUnique({ where: { storeId } });
    if (preThrottle?.lockedUntil && preThrottle.lockedUntil > nowCheck) {
      return NextResponse.json({ error: 'try_later' }, { status: 429 });
    }

    // Perform slow bcrypt checks OUTSIDE the LoginThrottle FOR UPDATE lock.
    const users = await prisma.localUser.findMany({
      where: { storeId, active: true },
      orderBy: [{ role: 'desc' }, { createdAtUtc: 'asc' }],
    });
    const matchedUsers: (typeof users)[number][] = [];
    for (const candidate of users) {
      if (candidate.pinHash && (await verifyPassword(`pin:${pin}`, candidate.pinHash))) {
        matchedUsers.push(candidate);
      }
    }
    if (matchedUsers.length > 1) {
      return NextResponse.json({ error: 'ambiguous_pin' }, { status: 409 });
    }
    const matchedUser = matchedUsers.length === 1 ? matchedUsers[0] : null;

    const result = await prisma.$transaction(async tx => {
      await tx.$executeRaw`INSERT INTO "LoginThrottle" ("storeId", "failures") VALUES (${storeId}, 0) ON CONFLICT ("storeId") DO NOTHING`;
      await tx.$queryRaw`SELECT "storeId" FROM "LoginThrottle" WHERE "storeId" = ${storeId} FOR UPDATE`;
      const throttle = await tx.loginThrottle.findUniqueOrThrow({ where: { storeId } });
      const now = new Date();
      if (throttle.lockedUntil && throttle.lockedUntil > now) return { error: 'try_later', status: 429 } as const;
      if (!matchedUser) {
        const attempts = (throttle.lockedUntil && throttle.lockedUntil <= now ? 0 : throttle.failures) + 1;
        await tx.loginThrottle.update({ where: { storeId }, data: { failures: attempts, lockedUntil: attempts >= 5 ? new Date(now.getTime() + 5 * 60_000) : null } });
        return { error: 'invalid-pin', status: 401 } as const;
      }
      const liveUser = await tx.localUser.findFirst({ where: { id: matchedUser.id, storeId, active: true } });
      if (!liveUser) return { error: 'invalid-pin', status: 401 } as const;
      await tx.loginThrottle.update({ where: { storeId }, data: { failures: 0, lockedUntil: null } });
      const session = await tx.authSession.create({ data: { id: crypto.randomUUID(), userId: liveUser.id, storeId: liveUser.storeId, expiresAt: new Date(now.getTime() + 12 * 60 * 60_000) } });
      return { owner: liveUser, session, status: 200 } as const;
    }, { timeout: 15000 });
    if ('error' in result) return NextResponse.json({ error: result.error }, { status: result.status });
    const owner = result.owner;
    const token = await signSession({ userId: owner.id, storeId: owner.storeId, role: owner.role, sessionId: result.session.id });
    const res = NextResponse.json({ ok: true, storeId: owner.storeId, role: owner.role });
    res.cookies.set('tsenako_session', token, { httpOnly: true, sameSite: 'lax', secure: req.nextUrl.protocol === 'https:', path: '/', maxAge: 43200 });
    return res;
  } catch {
    return NextResponse.json({ error: 'databaseError' }, { status: 500 });
  }
}
