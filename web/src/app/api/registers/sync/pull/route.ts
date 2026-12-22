import { NextRequest, NextResponse } from 'next/server';
import { prisma } from '@/lib/prisma';
import { authenticateRegister, isOfflineAuthExpired } from '@/lib/register-auth';

const json = (data: unknown, status = 200) =>
  NextResponse.json(data, { status, headers: { 'Cache-Control': 'no-store' } });

export async function GET(req: NextRequest) {
  const register = await authenticateRegister(req);
  if (!register) return json({ error: 'unauthorized_register' }, 401);
  if (register.revokedAt != null || !register.active) {
    return json({ error: 'register_revoked' }, 403);
  }

  try {
    const params = new URL(req.url).searchParams;
    const afterVersionRaw = Number(params.get('afterVersion') ?? '0');
    const afterVersion =
      Number.isSafeInteger(afterVersionRaw) && afterVersionRaw >= 0 ? afterVersionRaw : 0;
    const afterId = (params.get('afterId') ?? '').slice(0, 100);
    const limitRaw = Number(params.get('limit') ?? '100');
    const limit = Number.isSafeInteger(limitRaw) && limitRaw > 0 ? Math.min(limitRaw, 500) : 100;

    const pendingCountParam = params.get('pendingCount');
    const oldestPendingParam = params.get('oldestPendingAt');
    const pendingCount =
      pendingCountParam != null && /^\d+$/.test(pendingCountParam)
        ? Number(pendingCountParam)
        : undefined;
    const oldestPendingAt =
      oldestPendingParam === ''
        ? null
        : oldestPendingParam && !Number.isNaN(Date.parse(oldestPendingParam))
          ? new Date(oldestPendingParam)
          : undefined;

    const now = new Date();
    const snapshot = await prisma.$transaction(async (tx) => {
      const liveRegister = await tx.posRegister.findUnique({ where: { id: register.id } });
      if (!liveRegister || liveRegister.revokedAt != null || !liveRegister.active) {
        return null;
      }

      const [store, updatedRegister, cashAccounts, productsPlusOne, quotas] = await Promise.all([
        tx.store.findUniqueOrThrow({
          where: { id: register.storeId },
          select: {
            id: true,
            name: true,
            currencyCode: true,
            locale: true,
            timezone: true,
            catalogVersion: true,
          },
        }),
        tx.posRegister.update({
          where: { id: register.id },
          data: {
            lastSeenAt: now,
            ...(pendingCount !== undefined ? { lastKnownPendingCount: pendingCount } : {}),
            ...(oldestPendingAt !== undefined ? { lastKnownOldestPendingAt: oldestPendingAt } : {}),
          },
        }),
        tx.cashAccount.findMany({
          where: { storeId: register.storeId, active: true },
          orderBy: { createdAtUtc: 'asc' },
          select: { id: true, name: true, accountType: true, openingBalanceMinor: true },
        }),
        tx.product.findMany({
          where: {
            storeId: register.storeId,
            ...(afterId
              ? {
                  OR: [
                    { syncVersion: { gt: afterVersion } },
                    { syncVersion: afterVersion, id: { gt: afterId } },
                  ],
                }
              : afterVersion > 0
                ? { syncVersion: { gt: afterVersion } }
                : {}),
          },
          include: {
            barcodes: {
              where: { active: true },
              select: { id: true, rawCode: true, normalizedCode: true },
            },
          },
          orderBy: [{ syncVersion: 'asc' }, { id: 'asc' }],
          take: limit + 1,
        }),
        tx.offlineQuota.findMany({
          where: { storeId: register.storeId, registerId: register.id },
          select: {
            productId: true,
            allocatedScaled: true,
            consumedOfflineScaled: true,
            version: true,
            updatedAtUtc: true,
          },
        }),
      ]);

      return { store, updatedRegister, cashAccounts, productsPlusOne, quotas };
    });

    if (!snapshot) return json({ error: 'register_revoked' }, 403);
    const { store, updatedRegister, cashAccounts, productsPlusOne, quotas } = snapshot;

    const hasMore = productsPlusOne.length > limit;
    const products = hasMore ? productsPlusOne.slice(0, limit) : productsPlusOne;
    const lastProduct = products.length > 0 ? products[products.length - 1] : null;
    const nextCursor = hasMore && lastProduct
      ? { version: lastProduct.syncVersion, id: lastProduct.id }
      : { version: lastProduct ? Math.max(afterVersion, lastProduct.syncVersion) : afterVersion, id: '' };

    return json({
      store,
      register: {
        id: updatedRegister.id,
        name: updatedRegister.name,
        active: updatedRegister.active,
        canSellOnline: updatedRegister.canSellOnline,
        canSellOffline: updatedRegister.canSellOffline,
        offlineAuthExpiresAt: updatedRegister.offlineAuthExpiresAt?.toISOString() ?? null,
        offlineAuthExpired: isOfflineAuthExpired(updatedRegister, now),
        pendingRevocationAt: updatedRegister.pendingRevocationAt?.toISOString() ?? null,
        revokedAt: updatedRegister.revokedAt?.toISOString() ?? null,
      },
      cashAccounts,
      products: products.map((p) => ({
        id: p.id,
        internalCode: p.internalCode,
        name: p.name,
        unit: p.unit,
        quantityScale: p.quantityScale,
        salePriceMinor: p.salePriceMinor,
        minStockScaled: p.minStockScaled,
        trackExpiry: p.trackExpiry,
        archived: p.archived,
        syncVersion: p.syncVersion,
        updatedAtUtc: p.updatedAtUtc.toISOString(),
        barcodes: p.barcodes,
      })),
      quotas: quotas.map((q) => ({
        productId: q.productId,
        allocatedScaled: q.allocatedScaled,
        consumedOfflineScaled: q.consumedOfflineScaled,
        remainingScaled: Math.max(0, q.allocatedScaled - q.consumedOfflineScaled),
        version: q.version,
        updatedAtUtc: q.updatedAtUtc.toISOString(),
      })),
      cursor: {
        ...nextCursor,
        hasMore,
      },
      serverTimeUtc: now.toISOString(),
    });
  } catch {
    return json({ error: 'service_unavailable' }, 503);
  }
}
