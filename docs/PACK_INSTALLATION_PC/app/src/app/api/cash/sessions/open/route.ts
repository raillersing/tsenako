import { NextRequest, NextResponse } from 'next/server';
import { prisma } from '@/lib/prisma';
import { businessOwner, lockOwnerSession } from '@/lib/business-auth';
export async function POST(req: NextRequest) {
  const user = await businessOwner(req);
  if (!user) return NextResponse.json({ error: 'unauthorized' }, { status: 401 });
  try {
    const { cashAccountId } = await req.json();
    if (typeof cashAccountId !== 'string' || !cashAccountId || cashAccountId.length > 100) return NextResponse.json({ error: 'invalid_input' }, { status: 400 });
    const result = await prisma.$transaction(async tx => {
      await tx.$queryRaw`SELECT id FROM "Store" WHERE id = ${user.storeId} FOR UPDATE`;
      if (!(await lockOwnerSession(tx, user))) return { error: 'unauthorized', status: 401 };
      const account = await tx.cashAccount.findFirst({ where: { id: cashAccountId, storeId: user.storeId, active: true } });
      if (!account) return { error: 'not_found', status: 404 };
      if (await tx.cashSession.findFirst({ where: { cashAccountId, closedAtUtc: null } })) return { error: 'already_open', status: 409 };
      const session = await tx.cashSession.create({ data: { id: crypto.randomUUID(), cashAccountId, openedAtUtc: new Date() } });
      return { session, status: 200 };
    });
    return NextResponse.json(result.error ? { error: result.error } : result.session, { status: result.status });
  } catch { return NextResponse.json({ error: 'service_unavailable' }, { status: 503 }); }
}
