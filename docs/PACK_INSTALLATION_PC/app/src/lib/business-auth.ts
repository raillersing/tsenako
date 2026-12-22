import { NextRequest } from 'next/server';
import { ownerFromToken } from './auth-owner';

export async function businessOwner(req: NextRequest) {
  if (!process.env.AUTH_SECRET || process.env.AUTH_SECRET.length < 32) return null;
  const origin = req.headers.get('origin');
  if (req.method !== 'GET' && (!origin || !req.headers.get('content-type')?.toLowerCase().startsWith('application/json'))) return null;
  if (req.method === 'GET' && req.headers.get('sec-fetch-site') === 'cross-site') return null;
  if (origin) { try { const url = new URL(origin); if (url.origin !== origin || url.host !== req.headers.get('host') || !['http:', 'https:'].includes(url.protocol)) return null; } catch { return null; } }
  return ownerFromToken(req.cookies.get('tsenako_session')?.value);
}
export const isUuid = (s: unknown): s is string => typeof s === 'string' && /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(s);

// Call inside the same transaction as the mutation after locking the store.
// It serializes the mutation with logout, so no stale session can commit after
// revocation has completed.
export async function lockOwnerSession(tx: import('@prisma/client').Prisma.TransactionClient, user: { id: string; storeId: string; sessionId: string }) {
  await tx.$queryRaw`SELECT id FROM "AuthSession" WHERE id = ${user.sessionId} FOR UPDATE`;
  const session = await tx.authSession.findFirst({ where: { id: user.sessionId, userId: user.id, storeId: user.storeId, revokedAt: null, expiresAt: { gt: new Date() }, user: { active: true, role: 'owner', storeId: user.storeId } }, select: { id: true } });
  return !!session;
}
