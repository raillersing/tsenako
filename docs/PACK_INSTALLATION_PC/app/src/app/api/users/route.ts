import { NextRequest, NextResponse } from 'next/server';
import { randomUUID } from 'node:crypto';
import { prisma } from '@/lib/prisma';
import { hashPassword, verifyPassword } from '@/lib/auth';
import { lockActorSession, requirePermission } from '@/lib/permissions';

const json = (data: unknown, status = 200) =>
  NextResponse.json(data, { status, headers: { 'Cache-Control': 'no-store' } });

export async function GET(req: NextRequest) {
  const auth = await requirePermission(req, 'users.manage');
  if (!auth.ok) return json({ error: auth.error }, auth.status);
  try {
    const users = await prisma.localUser.findMany({
      where: { storeId: auth.actor.storeId },
      select: { id: true, displayName: true, role: true, active: true, createdAtUtc: true },
      orderBy: { createdAtUtc: 'asc' },
    });
    return json({ users });
  } catch {
    return json({ error: 'service_unavailable' }, 503);
  }
}

export async function POST(req: NextRequest) {
  const auth = await requirePermission(req, 'users.manage');
  if (!auth.ok) return json({ error: auth.error }, auth.status);
  try {
    const body = await req.json();
    const displayName = typeof body?.displayName === 'string' ? body.displayName.trim() : '';
    const role = body?.role === 'owner' || body?.role === 'cashier' ? body.role : null;
    const pin = typeof body?.pin === 'string' ? body.pin : '';
    if (!displayName || displayName.length > 100 || !role || !/^\d{4,12}$/.test(pin)) {
      return json({ error: 'invalid_input' }, 400);
    }
    const existingUsers = await prisma.localUser.findMany({
      where: { storeId: auth.actor.storeId, active: true },
      select: { id: true, pinHash: true },
    });
    for (const u of existingUsers) {
      if (u.pinHash && (await verifyPassword(`pin:${pin}`, u.pinHash))) {
        return json({ error: 'pin_already_used' }, 409);
      }
    }
    const pinHash = await hashPassword(`pin:${pin}`);
    const created = await prisma.$transaction(async (tx) => {
      await tx.$queryRaw`SELECT id FROM "Store" WHERE id = ${auth.actor.storeId} FOR UPDATE`;
      if (!(await lockActorSession(tx, auth.actor))) throw new Error('unauthorized');
      return tx.localUser.create({
        data: {
          id: randomUUID(),
          storeId: auth.actor.storeId,
          displayName,
          role,
          pinHash,
          active: true,
        },
        select: { id: true, displayName: true, role: true, active: true, createdAtUtc: true },
      });
    });
    return json({ user: created }, 201);
  } catch (e: any) {
    if (e?.message === 'unauthorized') return json({ error: 'unauthorized' }, 401);
    return json({ error: 'service_unavailable' }, 503);
  }
}
