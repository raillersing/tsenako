import { NextRequest, NextResponse } from 'next/server';
import { prisma } from '@/lib/prisma';
import { hashPassword } from '@/lib/auth';

const json = (data: unknown, status = 200) =>
  NextResponse.json(data, { status, headers: { 'Cache-Control': 'no-store' } });

export async function POST(req: NextRequest) {
  try {
    if (process.env.ALLOW_SIGNUP === 'false') {
      return json({ error: 'signup_disabled' }, 403);
    }
    const origin = req.headers.get('origin');
    let originHost = '';
    try {
      if (origin) originHost = new URL(origin).host;
    } catch {
      return json({ error: 'unauthorized' }, 403);
    }
    if (!origin || originHost !== req.headers.get('host') || !req.headers.get('content-type')?.toLowerCase().startsWith('application/json')) return json({ error: 'unauthorized' }, 403);
    const { storeName, pin, timezone } = await req.json();
    if (typeof storeName !== 'string' || storeName.trim().length < 2 || storeName.trim().length > 120 || typeof pin !== 'string' || !/^\d{4,12}$/.test(pin)) return json({ error: 'invalid_input' }, 400);
    const zone = timezone ?? 'Indian/Antananarivo';
    try { new Intl.DateTimeFormat('en', { timeZone: zone }); } catch { return json({ error: 'invalid_timezone' }, 400); }
    const allowMultiple = process.env.ALLOW_SIGNUP === 'true';
    const pinHash = await hashPassword(`pin:${pin}`); const storeId = crypto.randomUUID(); const ownerId = crypto.randomUUID();
    const created = await prisma.$transaction(async tx => {
      if (!allowMultiple) {
        // Serialize first-store initialization so concurrent requests cannot create multiple stores.
        await tx.$executeRaw`SELECT pg_advisory_xact_lock(73910421)`;
        const existingStores = await tx.store.count();
        if (existingStores > 0) return false;
      }
      await tx.store.create({ data: { id: storeId, name: storeName.trim(), currencyCode: 'MGA', locale: 'fr', timezone: zone } });
      await tx.localUser.create({ data: { id: ownerId, storeId, displayName: 'Propriétaire', role: 'owner', pinHash } });
      await tx.cashAccount.createMany({ data: [{ id: crypto.randomUUID(), storeId, name: 'Caisse', accountType: 'cash', openingBalanceMinor: 0 }, { id: crypto.randomUUID(), storeId, name: 'Mobile Money', accountType: 'mobile', openingBalanceMinor: 0 }] });
      return true;
    });
    if (!created) return json({ error: 'signup_disabled' }, 403);
    return json({ storeId, ownerId });
  } catch { return json({ error: 'service_unavailable' }, 503); }
}
