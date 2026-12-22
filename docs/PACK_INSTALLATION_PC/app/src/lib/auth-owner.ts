import { prisma } from './prisma';
import { verifySession } from './auth';

// The signed cookie is only a reference: a live server-side session and an
// active owner in the same store are required on every protected request.
export async function ownerFromToken(token: string | undefined) {
  if (!token || !process.env.AUTH_SECRET || process.env.AUTH_SECRET.length < 32) return null;
  try {
    const payload = await verifySession(token);
    if (payload.role !== 'owner' || typeof payload.sessionId !== 'string') return null;
    const session = await prisma.authSession.findFirst({ where: { id: payload.sessionId, userId: payload.userId, storeId: payload.storeId, revokedAt: null, expiresAt: { gt: new Date() }, user: { role: 'owner', active: true, storeId: payload.storeId } }, select: { id: true, userId: true, storeId: true } });
    return session ? { id: session.userId, storeId: session.storeId, sessionId: session.id } : null;
  } catch { return null; }
}
