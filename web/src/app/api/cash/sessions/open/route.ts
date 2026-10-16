import { NextRequest, NextResponse } from 'next/server';
import { prisma } from '@/lib/prisma';
import { randomUUID } from 'crypto';

export async function POST(req: NextRequest) {
  try {
    const { cashAccountId } = await req.json();
    const session = await prisma.cashSession.create({
      data: { id: randomUUID(), cashAccountId, openedAtUtc: new Date(), createdAtUtc: new Date() },
    });
    return NextResponse.json(session);
  } catch (e: any) {
    return NextResponse.json({ error: 'databaseError' }, { status: 500 });
  }
}
