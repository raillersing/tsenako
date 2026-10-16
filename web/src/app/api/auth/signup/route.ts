import { NextRequest, NextResponse } from 'next/server';
import { prisma } from '@/lib/prisma';
import { hashPassword } from '@/lib/auth';
import { randomUUID } from 'crypto';

export async function POST(req: NextRequest) {
  try {
    const { storeName, pin, timezone } = await req.json();
    if (!storeName || String(storeName).length < 2) {
      return NextResponse.json({ error: 'storeNameTooShort' }, { status: 400 });
    }
    const storeId = randomUUID();
    const now = new Date();
    const store = await prisma.store.create({
      data: {
        id: storeId,
        name: String(storeName).slice(0, 120),
        currencyCode: 'MGA',
        locale: 'fr',
        timezone: timezone ?? 'Indian/Antananarivo',
        createdAtUtc: now,
        updatedAtUtc: now,
      },
    });
    const ownerId = randomUUID();
    let pinHash: string | null = null;
    if (pin) {
      pinHash = await hashPassword(`pin:${pin}`);
    }
    await prisma.localUser.create({
      data: { id: ownerId, storeId: store.id, displayName: 'Propriétaire', role: 'owner', pinHash, createdAtUtc: now, updatedAtUtc: now },
    });
    // Comptes de trésorerie par défaut
    for (const [name, type] of [['Caisse', 'cash'], ['Mobile Money', 'mobile']]) {
      await prisma.cashAccount.create({
        data: { id: randomUUID(), storeId: store.id, name, accountType: type, openingBalanceMinor: 0, createdAtUtc: now },
      });
    }
    return NextResponse.json({ storeId: store.id, ownerId });
  } catch (e: any) {
    return NextResponse.json({ error: 'databaseError', details: String(e?.message ?? e).slice(0, 500) }, { status: 500 });
  }
}
