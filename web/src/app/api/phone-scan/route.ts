import { NextRequest, NextResponse } from 'next/server';
import { createHash, randomBytes, randomInt, randomUUID } from 'node:crypto';
import { prisma } from '@/lib/prisma';
import { ownerFromToken } from '@/lib/auth-owner';
import { lockOwnerSession } from '@/lib/business-auth';
import { normalizeBarcode } from '@/domain/barcode';

export const dynamic = 'force-dynamic';
const hash = (value: string) => createHash('sha256').update(value).digest('hex');
const secret = () => randomBytes(32).toString('base64url');
const response = (body: unknown, status = 200) => NextResponse.json(body, { status, headers: { 'Cache-Control': 'no-store', 'Referrer-Policy': 'no-referrer' } });

// Only the configured origin is accepted: do not trust client-provided forwarded headers.
function validOrigin(req: NextRequest) {
  const origin = req.headers.get('origin');
  const expected = process.env.PHONE_SCAN_ORIGIN;
  if (!expected || !origin) return false;
  try {
    const url = new URL(expected);
    if (url.protocol !== 'https:' && !(process.env.NODE_ENV !== 'production' && url.protocol === 'http:' && ['localhost', '127.0.0.1'].includes(url.hostname))) return false;
    const admin = process.env.PHONE_SCAN_ADMIN_ORIGIN;
    const validAdmin = admin && new URL(admin).protocol === 'http:' && ['localhost', '127.0.0.1'].includes(new URL(admin).hostname) && origin === new URL(admin).origin;
    return origin === url.origin || !!validAdmin;
  } catch { return false; }
}

async function owner(req: NextRequest) {
  return ownerFromToken(req.cookies.get('tsenako_session')?.value);
}

async function device(req: NextRequest) {
  const token = req.cookies.get('tsenako_scan')?.value;
  if (!token || token.length > 100) return null;
  const now = new Date();
  return prisma.scanSession.findFirst({ where: { deviceTokenHash: hash(token), revokedAt: null, expiresAt: { gt: now }, OR: [{ approvedAt: { not: null } }, { pairingExpiresAt: { gt: now } }], owner: { active: true, role: 'owner' } } });
}

export async function POST(req: NextRequest) {
  if (!process.env.AUTH_SECRET || process.env.AUTH_SECRET.length < 32) return response({ error: 'service_not_configured' }, 503);
  if (!validOrigin(req)) return response({ error: 'origin_denied' }, 403);
  if (!req.headers.get('content-type')?.toLowerCase().startsWith('application/json')) return response({ error: 'invalid_content_type' }, 415);
  const contentLength = Number(req.headers.get('content-length') || 0);
  if (contentLength > 4096) return response({ error: 'too_large' }, 413);
  let body: any;
  try {
    if (!req.body) return response({ error: 'invalid_request' }, 400);
    const reader = req.body.getReader();
    const chunks: Uint8Array[] = [];
    let size = 0;
    while (true) {
      const { value, done } = await reader.read();
      if (done) break;
      size += value.byteLength;
      if (size > 4096) { await reader.cancel(); return response({ error: 'too_large' }, 413); }
      chunks.push(value);
    }
    body = JSON.parse(Buffer.concat(chunks).toString('utf8'));
    if (!body || typeof body !== 'object' || Array.isArray(body)) return response({ error: 'invalid_request' }, 400);
  } catch { return response({ error: 'invalid_request' }, 400); }
  try {
    if (body.action === 'create') {
      const user = await owner(req);
      if (!user) return response({ error: 'unauthorized' }, 401);
      const token = secret();
      const session = await prisma.$transaction(async tx => {
        await tx.$queryRaw`SELECT id FROM "LocalUser" WHERE id = ${user.id} FOR UPDATE`;
        if (!(await lockOwnerSession(tx, user))) throw new Error('unauthorized');
        await tx.scanSession.updateMany({ where: { storeId: user.storeId, ownerId: user.id, revokedAt: null }, data: { revokedAt: new Date() } });
        return tx.scanSession.create({ data: {
          id: randomUUID(), storeId: user.storeId, ownerId: user.id, pairingHash: hash(token),
          pairingExpiresAt: new Date(Date.now() + 2 * 60_000), expiresAt: new Date(Date.now() + 12 * 60 * 60_000),
        } });
      });
      return response({ id: session.id, token, phoneOrigin: new URL(process.env.PHONE_SCAN_ORIGIN!).origin, expiresAt: session.pairingExpiresAt });
    }
    if (body.action === 'claim') {
      if (typeof body.token !== 'string' || body.token.length !== 43) return response({ error: 'invalid_pairing' }, 400);
      const session = await prisma.scanSession.findUnique({ where: { pairingHash: hash(body.token) } });
      if (!session) return response({ error: 'invalid_pairing' }, 400);
      const token = secret();
      const verificationCode = String(randomInt(0, 1000000)).padStart(6, '0');
      const changed = await prisma.scanSession.updateMany({ where: { id: session.id, deviceId: null, revokedAt: null, pairingExpiresAt: { gt: new Date() }, expiresAt: { gt: new Date() } }, data: {
        deviceId: randomUUID(), deviceName: typeof body.name === 'string' ? body.name.slice(0, 60) : 'Téléphone', deviceTokenHash: hash(token), verificationCode,
      } });
      if (changed.count !== 1) return response({ error: 'invalid_pairing' }, 400);
      const store = await prisma.store.findUnique({ where: { id: session.storeId }, select: { name: true } });
      const res = response({ verificationCode, storeName: store?.name ?? 'Magasin' });
      res.cookies.set('tsenako_scan', token, { httpOnly: true, sameSite: 'strict', secure: new URL(process.env.PHONE_SCAN_ORIGIN!).protocol === 'https:', path: '/api/phone-scan', maxAge: 12 * 60 * 60 });
      return res;
    }
    if (body.action === 'device_status') {
      const session = await device(req);
      if (!session) return response({ error: 'session_expired' }, 401);
      const store = await prisma.store.findUnique({ where: { id: session.storeId }, select: { name: true } });
      return response({ sessionId: session.id, approved: !!session.approvedAt, verificationCode: session.verificationCode, storeName: store?.name ?? 'Magasin' });
    }
    if (body.action === 'scan') {
      const session = await device(req);
      if (!session?.approvedAt) return response({ error: 'not_authorized' }, 403);
      if (typeof body.id !== 'string' || !/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(body.id) || typeof body.barcode !== 'string' || body.barcode.length > 128) return response({ error: 'invalid_scan' }, 400);
      const barcode = normalizeBarcode(body.barcode);
      if (!barcode || barcode.length > 128) return response({ error: 'invalid_scan' }, 400);
      // Serialize scan commits with session revocation; no scan commits after revoke returns.
      return await prisma.$transaction(async (tx) => {
        await tx.$queryRaw`SELECT id FROM "ScanSession" WHERE id = ${session.id} FOR UPDATE`;
        const current = await tx.scanSession.findUnique({ where: { id: session.id } });
        if (!current || current.revokedAt || !current.approvedAt || current.expiresAt <= new Date() || current.deviceTokenHash !== session.deviceTokenHash) return response({ error: 'not_authorized' }, 403);
        const previous = await tx.scanEvent.findUnique({ where: { id: body.id } });
        if (previous) return previous.sessionId === session.id && previous.barcode === barcode ? response({ event: previous }) : response({ error: 'conflict' }, 409);
        const matches = await tx.productBarcode.findMany({ where: { normalizedCode: barcode, active: true, product: { storeId: session.storeId, archived: false } }, distinct: ['productId'], take: 2, select: { product: { select: { id: true, name: true } } } });
        const lookupStatus = matches.length === 0 ? 'unknown' : matches.length === 1 ? 'found' : 'ambiguous';
        const matched = matches.length === 1 ? matches[0] : undefined;
        const counter = await tx.scanSession.update({ where: { id: session.id }, data: { nextSequence: { increment: 1 } }, select: { nextSequence: true } });
        const inserted = await tx.scanEvent.createMany({ data: [{ id: body.id, sessionId: session.id, sequence: counter.nextSequence, barcode, lookupStatus, productId: matched?.product.id, productName: matched?.product.name }], skipDuplicates: true });
        const event = await tx.scanEvent.findUnique({ where: { id: body.id } });
        if (!event || event.sessionId !== session.id || event.barcode !== barcode) return response({ error: 'conflict' }, 409);
        return response({ event, duplicate: inserted.count === 0 });
      });
    }
    if (['status', 'approve', 'revoke'].includes(body.action)) {
      const user = await owner(req);
      if (!user) return response({ error: 'unauthorized' }, 401);
      if (typeof body.id !== 'string') return response({ error: 'invalid_request' }, 400);
      const session = await prisma.scanSession.findFirst({ where: { id: body.id, storeId: user.storeId, ownerId: user.id } });
      if (!session) return response({ error: 'not_found' }, 404);
      if (body.action === 'status') {
        const after = body.after === undefined ? 0 : body.after;
        if (!Number.isSafeInteger(after) || after < 0) return response({ error: 'invalid_cursor' }, 400);
        const events = await prisma.scanEvent.findMany({ where: { sessionId: session.id, sequence: { gt: after } }, orderBy: { sequence: 'asc' }, take: 100 });
        return response({ deviceName: session.deviceName, verificationCode: session.verificationCode, approved: !!session.approvedAt, revoked: !!session.revokedAt, expiresAt: session.expiresAt, events, cursor: events.length ? events[events.length - 1].sequence : after, hasMore: events.length === 100 });
      }
      return await prisma.$transaction(async tx => {
        if (!(await lockOwnerSession(tx, user))) return response({ error: 'unauthorized' }, 401);
        const current = await tx.scanSession.findFirst({ where: { id: session.id, storeId: user.storeId, ownerId: user.id } });
        if (!current) return response({ error: 'not_found' }, 404);
        if (body.action === 'revoke') {
          await tx.scanSession.update({ where: { id: current.id }, data: { revokedAt: new Date() } });
          return response({ ok: true });
        }
        if (!current.deviceId || current.revokedAt || current.expiresAt <= new Date() || current.pairingExpiresAt <= new Date() || body.code !== current.verificationCode) return response({ error: 'invalid_approval' }, 400);
        const result = await tx.scanSession.updateMany({ where: { id: current.id, approvedAt: null, revokedAt: null, pairingExpiresAt: { gt: new Date() }, expiresAt: { gt: new Date() } }, data: { approvedAt: new Date() } });
        return result.count === 1 ? response({ ok: true }) : response({ error: 'invalid_approval' }, 400);
      });
    }
    return response({ error: 'invalid_action' }, 400);
  } catch (e: any) {
    if (e?.message === 'unauthorized') return response({ error: 'unauthorized' }, 401);
    return response({ error: 'service_unavailable' }, 503);
  }
}
