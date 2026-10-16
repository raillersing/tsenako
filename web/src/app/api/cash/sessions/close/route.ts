import { NextRequest, NextResponse } from 'next/server';
import { prisma } from '@/lib/prisma';

export async function POST(req: NextRequest) {
  try {
    const { cashAccountId, countedBalanceMinor, closureNote } = await req.json();
    const open = await prisma.cashSession.findFirst({ where: { cashAccountId, closedAtUtc: null }, orderBy: { openedAtUtc: 'desc' } });
    if (!open) return NextResponse.json({ error: 'no-open-session' }, { status: 409 });
    const entries = await prisma.cashLedgerEntry.findMany({ where: { cashAccountId } });
    const expected = entries.reduce((s, e) => s + e.amountSignedMinor, 0);
    const counted = Number(countedBalanceMinor ?? expected);
    const closed = await prisma.cashSession.update({
      where: { id: open.id },
      data: { closedAtUtc: new Date(), expectedBalanceMinor: expected, countedBalanceMinor: counted, differenceMinor: counted - expected, closureNote: closureNote ?? null },
    });
    return NextResponse.json(closed);
  } catch {
    return NextResponse.json({ error: 'databaseError' }, { status: 500 });
  }
}
