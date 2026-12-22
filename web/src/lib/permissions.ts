import type { NextRequest } from 'next/server';
import { prisma } from './prisma';
import { verifySession } from './auth';

export type UserRole = 'owner' | 'cashier';

export type PermissionAction =
  | 'catalog.read'
  | 'catalog.write'
  | 'sale.create'
  | 'sale.return'
  | 'sale.cancel'
  | 'receiving.write'
  | 'inventory.validate'
  | 'cash.session.open'
  | 'cash.session.close'
  | 'registers.manage'
  | 'quotas.manage'
  | 'import.excel'
  | 'users.manage'
  | 'backup.manage';

const ROLE_PERMISSIONS: Record<UserRole, ReadonlySet<PermissionAction>> = {
  owner: new Set<PermissionAction>([
    'catalog.read',
    'catalog.write',
    'sale.create',
    'sale.return',
    'sale.cancel',
    'receiving.write',
    'inventory.validate',
    'cash.session.open',
    'cash.session.close',
    'registers.manage',
    'quotas.manage',
    'import.excel',
    'users.manage',
    'backup.manage',
  ]),
  cashier: new Set<PermissionAction>(['catalog.read', 'sale.create']),
};

export function roleHasPermission(role: string, action: PermissionAction): boolean {
  if (role !== 'owner' && role !== 'cashier') return false;
  return ROLE_PERMISSIONS[role].has(action);
}

export interface AuthenticatedActor {
  id: string;
  storeId: string;
  sessionId: string;
  role: UserRole;
  displayName: string;
}

export async function actorFromToken(token: string | undefined): Promise<AuthenticatedActor | null> {
  if (!token || !process.env.AUTH_SECRET || process.env.AUTH_SECRET.length < 32) return null;
  try {
    const payload = await verifySession(token);
    if ((payload.role !== 'owner' && payload.role !== 'cashier') || typeof payload.sessionId !== 'string') {
      return null;
    }
    const session = await prisma.authSession.findFirst({
      where: {
        id: payload.sessionId,
        userId: payload.userId,
        storeId: payload.storeId,
        revokedAt: null,
        expiresAt: { gt: new Date() },
        user: { active: true, role: payload.role, storeId: payload.storeId },
      },
      select: {
        id: true,
        userId: true,
        storeId: true,
        user: { select: { role: true, displayName: true } },
      },
    });
    if (!session) return null;
    const role = session.user.role === 'owner' ? 'owner' : 'cashier';
    return {
      id: session.userId,
      storeId: session.storeId,
      sessionId: session.id,
      role,
      displayName: session.user.displayName,
    };
  } catch {
    return null;
  }
}

export async function authenticateBusinessActor(req: NextRequest): Promise<AuthenticatedActor | null> {
  if (!process.env.AUTH_SECRET || process.env.AUTH_SECRET.length < 32) return null;
  const origin = req.headers.get('origin');
  if (req.method !== 'GET' && (!origin || !req.headers.get('content-type')?.toLowerCase().startsWith('application/json'))) {
    return null;
  }
  if (req.method === 'GET' && req.headers.get('sec-fetch-site') === 'cross-site') return null;
  if (origin) {
    try {
      const url = new URL(origin);
      if (url.origin !== origin || url.host !== req.headers.get('host') || !['http:', 'https:'].includes(url.protocol)) {
        return null;
      }
    } catch {
      return null;
    }
  }
  return actorFromToken(req.cookies.get('tsenako_session')?.value);
}

export async function requirePermission(
  req: NextRequest,
  action: PermissionAction
): Promise<
  | { ok: true; actor: AuthenticatedActor }
  | { ok: false; status: 401 | 403; error: 'unauthorized' | 'forbidden' }
> {
  const actor = await authenticateBusinessActor(req);
  if (!actor) return { ok: false, status: 401, error: 'unauthorized' };
  if (!roleHasPermission(actor.role, action)) {
    return { ok: false, status: 403, error: 'forbidden' };
  }
  return { ok: true, actor };
}

export async function lockActorSession(
  tx: import('@prisma/client').Prisma.TransactionClient,
  actor: Pick<AuthenticatedActor, 'id' | 'storeId' | 'sessionId' | 'role'>
): Promise<boolean> {
  await tx.$queryRaw`SELECT id FROM "AuthSession" WHERE id = ${actor.sessionId} FOR UPDATE`;
  const session = await tx.authSession.findFirst({
    where: {
      id: actor.sessionId,
      userId: actor.id,
      storeId: actor.storeId,
      revokedAt: null,
      expiresAt: { gt: new Date() },
      user: { active: true, role: actor.role, storeId: actor.storeId },
    },
    select: { id: true },
  });
  return !!session;
}
