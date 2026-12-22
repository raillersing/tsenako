import { NextRequest, NextResponse } from 'next/server';
import { prisma } from '@/lib/prisma';
import { lockActorSession, requirePermission } from '@/lib/permissions';
export async function POST(req: NextRequest) {
  const auth = await requirePermission(req, 'cash.session.close');
  if (!auth.ok) return NextResponse.json({ error: auth.error }, { status: auth.status });
  const user = auth.actor;
  try {
    const { cashAccountId, countedBalanceMinor, closureNote } = await req.json();
    if (typeof cashAccountId !== 'string' || !cashAccountId || cashAccountId.length > 100 || !Number.isSafeInteger(countedBalanceMinor) || countedBalanceMinor < 0 || countedBalanceMinor > 2147483647 || (closureNote != null && (typeof closureNote !== 'string' || closureNote.length > 500))) return NextResponse.json({ error: 'invalid_input' }, { status: 400 });
    const result = await prisma.$transaction(async tx => {
      await tx.$queryRaw`SELECT id FROM "Store" WHERE id = ${user.storeId} FOR UPDATE`;
      if (!(await lockActorSession(tx, user))) return { error: 'unauthorized', status: 401 };
      const account = await tx.cashAccount.findFirst({ where: { id: cashAccountId, storeId: user.storeId } });
      if (!account) return { error: 'not_found', status: 404 };
      const open = await tx.cashSession.findFirst({ where: { cashAccountId, closedAtUtc: null }, orderBy: { openedAtUtc: 'desc' } });
      if (!open) return { error: 'no_open_session', status: 409 };
      const aggregate = await tx.cashLedgerEntry.aggregate({ where: { cashAccountId }, _sum: { amountSignedMinor: true } });
      const expected = account.openingBalanceMinor + (aggregate._sum.amountSignedMinor ?? 0); const difference = countedBalanceMinor - expected;
      if (!Number.isSafeInteger(expected) || Math.abs(expected) > 2147483647 || Math.abs(difference) > 2147483647) return { error: 'amount_out_of_range', status: 409 };
      const session = await tx.cashSession.update({ where: { id: open.id }, data: { closedAtUtc: new Date(), expectedBalanceMinor: expected, countedBalanceMinor, differenceMinor: difference, closureNote: closureNote ?? null } });
      return { session, status: 200 };
    });
    return NextResponse.json(result.error ? { error: result.error } : result.session, { status: result.status });
  } catch { return NextResponse.json({ error: 'service_unavailable' }, { status: 503 }); }
}
