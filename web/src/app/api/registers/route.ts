import { NextRequest, NextResponse } from 'next/server';
import { randomUUID } from 'node:crypto';
import { prisma } from '@/lib/prisma';
import { businessOwner, lockOwnerSession } from '@/lib/business-auth';
import {
  generateRegisterToken,
  hashRegisterToken,
  isOfflineAuthExpired,
} from '@/lib/register-auth';

const json = (data: unknown, status = 200) =>
  NextResponse.json(data, { status, headers: { 'Cache-Control': 'no-store' } });

const REACHABLE_WINDOW_MS = 2 * 60_000;
const PENDING_ALERT_MS = 15 * 60_000;

export async function GET(req: NextRequest) {
  const user = await businessOwner(req);
  if (!user) return json({ error: 'unauthorized' }, 401);

  try {
    const now = new Date();
    const [store, registers, latestBackup] = await Promise.all([
      prisma.store.findUniqueOrThrow({
        where: { id: user.storeId },
        select: {
          id: true,
          name: true,
          maxRegisters: true,
          catalogVersion: true,
          lastVerifiedBackupAt: true,
          lastBackupHash: true,
        },
      }),
      prisma.posRegister.findMany({
        where: { storeId: user.storeId },
        include: {
          quotas: {
            select: {
              productId: true,
              allocatedScaled: true,
              consumedOfflineScaled: true,
            },
          },
          _count: { select: { sales: true } },
        },
        orderBy: { createdAtUtc: 'asc' },
      }),
      prisma.backupRecord.findFirst({
        where: { OR: [{ storeId: user.storeId }, { storeId: null }], status: 'verified' },
        orderBy: { verifiedAtUtc: 'desc' },
      }),
    ]);

    const activeCount = registers.filter((r) => r.revokedAt == null).length;

    return json({
      store: {
        ...store,
        lastVerifiedBackupAt:
          store.lastVerifiedBackupAt?.toISOString() ??
          latestBackup?.verifiedAtUtc?.toISOString() ??
          null,
        lastBackupRestoreDurationMs: latestBackup?.restoreDurationMs ?? null,
        activeRegisterCount: activeCount,
      },
      registers: registers.map((r) => {
        const reachable =
          r.lastSeenAt != null && now.getTime() - r.lastSeenAt.getTime() <= REACHABLE_WINDOW_MS;
        const oldestPendingAgeMs =
          r.lastKnownPendingCount > 0 && r.lastKnownOldestPendingAt != null
            ? Math.max(0, now.getTime() - r.lastKnownOldestPendingAt.getTime())
            : 0;
        const pendingOlderThan15Min =
          r.lastKnownPendingCount > 0 && oldestPendingAgeMs >= PENDING_ALERT_MS;
        const reservedQuotaCount = r.quotas.reduce(
          (sum, q) => sum + Math.max(0, q.allocatedScaled - q.consumedOfflineScaled),
          0
        );
        const revocationState = r.revokedAt
          ? 'revoked'
          : r.pendingRevocationAt
            ? 'pending_revocation'
            : 'active';

        return {
          id: r.id,
          name: r.name,
          active: r.active,
          canSellOnline: r.canSellOnline,
          canSellOffline: r.canSellOffline,
          offlineAuthExpiresAt: r.offlineAuthExpiresAt?.toISOString() ?? null,
          offlineAuthExpired: isOfflineAuthExpired(r, now),
          revocationState,
          pendingRevocationAt: r.pendingRevocationAt?.toISOString() ?? null,
          revokedAt: r.revokedAt?.toISOString() ?? null,
          lastSeenAt: r.lastSeenAt?.toISOString() ?? null,
          lastSyncedAt: r.lastSyncedAt?.toISOString() ?? null,
          reachability: reachable ? 'reachable' : 'unreachable',
          stateSource: reachable ? 'current' : 'last_known',
          lastKnownPendingCount: r.lastKnownPendingCount,
          lastKnownOldestPendingAt: r.lastKnownOldestPendingAt?.toISOString() ?? null,
          oldestPendingAgeMinutes: Math.floor(oldestPendingAgeMs / 60_000),
          pendingOlderThan15Min,
          reservedQuotaTotalScaled: reservedQuotaCount,
          syncedSalesCount: r._count.sales,
        };
      }),
      serverTimeUtc: now.toISOString(),
    });
  } catch {
    return json({ error: 'service_unavailable' }, 503);
  }
}

export async function POST(req: NextRequest) {
  const user = await businessOwner(req);
  if (!user) return json({ error: 'unauthorized' }, 401);

  try {
    const body = await req.json();
    const name = typeof body?.name === 'string' ? body.name.trim() : '';
    if (!name || name.length > 80) return json({ error: 'invalid_name' }, 400);

    const canSellOnline = body?.canSellOnline !== false;
    const canSellOffline = body?.canSellOffline === true;
    const validHours =
      Number.isSafeInteger(body?.offlineAuthValidHours) &&
      body.offlineAuthValidHours > 0 &&
      body.offlineAuthValidHours <= 720
        ? body.offlineAuthValidHours
        : 24;

    const offlineAuthExpiresAt = canSellOffline
      ? body?.offlineAuthExpiresAt && !Number.isNaN(Date.parse(body.offlineAuthExpiresAt))
        ? new Date(body.offlineAuthExpiresAt)
        : new Date(Date.now() + validHours * 3600_000)
      : null;

    const token = generateRegisterToken();
    const register = await prisma.$transaction(async (tx) => {
      await tx.$queryRaw`SELECT id FROM "Store" WHERE id = ${user.storeId} FOR UPDATE`;
      if (!(await lockOwnerSession(tx, user))) throw new Error('unauthorized');

      const store = await tx.store.findUniqueOrThrow({
        where: { id: user.storeId },
        select: { maxRegisters: true },
      });
      const currentActive = await tx.posRegister.count({
        where: { storeId: user.storeId, revokedAt: null },
      });
      if (currentActive >= store.maxRegisters) {
        throw new Error('register_limit_reached');
      }

      const created = await tx.posRegister.create({
        data: {
          id: randomUUID(),
          storeId: user.storeId,
          name,
          tokenHash: hashRegisterToken(token),
          active: true,
          canSellOnline,
          canSellOffline,
          offlineAuthExpiresAt,
        },
      });

      await tx.auditEvent.create({
        data: {
          id: randomUUID(),
          storeId: user.storeId,
          userId: user.id,
          operationId: randomUUID(),
          action: 'register_created',
          entityType: 'pos_register',
          entityId: created.id,
          detailsJson: JSON.stringify({ name, canSellOnline, canSellOffline }),
        },
      });

      return created;
    });

    return json(
      {
        register: {
          id: register.id,
          name: register.name,
          canSellOnline: register.canSellOnline,
          canSellOffline: register.canSellOffline,
          offlineAuthExpiresAt: register.offlineAuthExpiresAt?.toISOString() ?? null,
        },
        enrollmentToken: token,
      },
      201
    );
  } catch (e: any) {
    if (e?.message === 'unauthorized') return json({ error: 'unauthorized' }, 401);
    if (e?.message === 'register_limit_reached') {
      return json({ error: 'register_limit_reached' }, 409);
    }
    return json({ error: 'service_unavailable' }, 503);
  }
}

export async function PATCH(req: NextRequest) {
  const user = await businessOwner(req);
  if (!user) return json({ error: 'unauthorized' }, 401);

  try {
    const body = await req.json();

    // Update store-level maxRegisters (configurable without code change)
    if (body?.action === 'set_max_registers') {
      const maxRegisters = body.maxRegisters;
      if (!Number.isSafeInteger(maxRegisters) || maxRegisters < 1 || maxRegisters > 100) {
        return json({ error: 'invalid_max_registers' }, 400);
      }
      const updatedStore = await prisma.$transaction(async (tx) => {
        await tx.$queryRaw`SELECT id FROM "Store" WHERE id = ${user.storeId} FOR UPDATE`;
        if (!(await lockOwnerSession(tx, user))) throw new Error('unauthorized');
        const activeCount = await tx.posRegister.count({
          where: { storeId: user.storeId, revokedAt: null },
        });
        if (maxRegisters < activeCount) {
          throw new Error('below_active_registers');
        }
        return tx.store.update({
          where: { id: user.storeId },
          data: { maxRegisters },
          select: { id: true, maxRegisters: true },
        });
      });
      return json({ store: updatedStore });
    }

    const registerId = typeof body?.registerId === 'string' ? body.registerId : '';
    if (!registerId) return json({ error: 'invalid_register_id' }, 400);

    const updated = await prisma.$transaction(async (tx) => {
      await tx.$queryRaw`SELECT id FROM "Store" WHERE id = ${user.storeId} FOR UPDATE`;
      if (!(await lockOwnerSession(tx, user))) throw new Error('unauthorized');

      const reg = await tx.posRegister.findFirst({
        where: { id: registerId, storeId: user.storeId },
        include: { quotas: true },
      });
      if (!reg) throw new Error('not_found');

      const now = new Date();
      if (body.action === 'revoke') {
        const hasRemainingQuota = reg.quotas.some(
          (q) => q.allocatedScaled > q.consumedOfflineScaled
        );
        const reachable =
          reg.lastSeenAt != null && now.getTime() - reg.lastSeenAt.getTime() <= REACHABLE_WINDOW_MS;
        const mustStayPending =
          !reachable || hasRemainingQuota || reg.lastKnownPendingCount > 0;

        if (mustStayPending && body.forceImmediate !== true) {
          return tx.posRegister.update({
            where: { id: reg.id },
            data: {
              pendingRevocationAt: reg.pendingRevocationAt ?? now,
              canSellOnline: false,
            },
          });
        }
        // Complete revocation immediately when safe (online + zero remaining quota + zero pending)
        await tx.offlineQuota.updateMany({
          where: { registerId: reg.id },
          data: { allocatedScaled: 0, consumedOfflineScaled: 0, version: { increment: 1 } },
        });
        return tx.posRegister.update({
          where: { id: reg.id },
          data: {
            active: false,
            canSellOnline: false,
            canSellOffline: false,
            pendingRevocationAt: reg.pendingRevocationAt ?? now,
            revokedAt: now,
          },
        });
      }

      if (body.action === 'complete_revocation') {
        // Manager confirms offline sales are reconciled (or device lost) and releases unused quotas
        for (const q of reg.quotas) {
          if (q.allocatedScaled > q.consumedOfflineScaled) {
            await tx.offlineQuota.update({
              where: { id: q.id },
              data: { allocatedScaled: q.consumedOfflineScaled, version: { increment: 1 } },
            });
          }
        }
        return tx.posRegister.update({
          where: { id: reg.id },
          data: {
            active: false,
            canSellOnline: false,
            canSellOffline: false,
            pendingRevocationAt: reg.pendingRevocationAt ?? now,
            revokedAt: now,
          },
        });
      }

      if (reg.revokedAt != null) throw new Error('already_revoked');
      if (reg.pendingRevocationAt != null) throw new Error('pending_revocation');

      const data: any = {};
      if (typeof body.name === 'string' && body.name.trim().length > 0 && body.name.trim().length <= 80) {
        data.name = body.name.trim();
      }
      if (typeof body.canSellOnline === 'boolean') data.canSellOnline = body.canSellOnline;
      if (typeof body.canSellOffline === 'boolean') data.canSellOffline = body.canSellOffline;
      if (body.offlineAuthExpiresAt === null) {
        data.offlineAuthExpiresAt = null;
      } else if (
        typeof body.offlineAuthExpiresAt === 'string' &&
        !Number.isNaN(Date.parse(body.offlineAuthExpiresAt))
      ) {
        data.offlineAuthExpiresAt = new Date(body.offlineAuthExpiresAt);
      } else if (
        Number.isSafeInteger(body.offlineAuthValidHours) &&
        body.offlineAuthValidHours > 0 &&
        body.offlineAuthValidHours <= 720
      ) {
        data.offlineAuthExpiresAt = new Date(now.getTime() + body.offlineAuthValidHours * 3600_000);
      }

      return tx.posRegister.update({ where: { id: reg.id }, data });
    });

    return json({ register: updated });
  } catch (e: any) {
    if (e?.message === 'unauthorized') return json({ error: 'unauthorized' }, 401);
    if (e?.message === 'not_found') return json({ error: 'not_found' }, 404);
    if (e?.message === 'below_active_registers') {
      return json({ error: 'below_active_registers' }, 409);
    }
    if (e?.message === 'already_revoked' || e?.message === 'pending_revocation') {
      return json({ error: e.message }, 409);
    }
    return json({ error: 'service_unavailable' }, 503);
  }
}
