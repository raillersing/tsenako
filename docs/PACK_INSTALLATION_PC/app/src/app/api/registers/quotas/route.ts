import { NextRequest, NextResponse } from 'next/server';
import { randomUUID } from 'node:crypto';
import { prisma } from '@/lib/prisma';
import { businessOwner, lockOwnerSession } from '@/lib/business-auth';
import {
  computeDefaultQuotaDistribution,
  getProductFefoStock,
  getProductReservedOfflineScaled,
  getStoreTodayIso,
} from '@/lib/stock-quotas';
import { isOfflineAuthExpired } from '@/lib/register-auth';

const json = (data: unknown, status = 200) =>
  NextResponse.json(data, { status, headers: { 'Cache-Control': 'no-store' } });

export async function GET(req: NextRequest) {
  const user = await businessOwner(req);
  if (!user) return json({ error: 'unauthorized' }, 401);

  try {
    const now = new Date();
    const data = await prisma.$transaction(async (tx) => {
      const todayIso = await getStoreTodayIso(tx, user.storeId);
      const [products, registers, quotas] = await Promise.all([
        tx.product.findMany({
          where: { storeId: user.storeId, archived: false },
          orderBy: { name: 'asc' },
          take: 500,
        }),
        tx.posRegister.findMany({
          where: { storeId: user.storeId, revokedAt: null },
          orderBy: { createdAtUtc: 'asc' },
        }),
        tx.offlineQuota.findMany({
          where: { storeId: user.storeId, register: { revokedAt: null } },
        }),
      ]);

      const quotaByRegProd = new Map(quotas.map((q) => [`${q.registerId}:${q.productId}`, q]));
      const offlineEligibleIds = registers
        .filter((r) => r.active && r.canSellOffline && !r.pendingRevocationAt && !isOfflineAuthExpired(r, now))
        .map((r) => r.id);

      const items: unknown[] = [];
      for (const product of products) {
        const fefo = await getProductFefoStock(tx, user.storeId, product.id, todayIso);
        let totalReservedScaled = 0;
        const perRegister = registers.map((reg) => {
          const q = quotaByRegProd.get(`${reg.id}:${product.id}`);
          const allocatedScaled = q?.allocatedScaled ?? 0;
          const consumedOfflineScaled = q?.consumedOfflineScaled ?? 0;
          const remainingScaled = Math.max(0, allocatedScaled - consumedOfflineScaled);
          totalReservedScaled += remainingScaled;
          return {
            registerId: reg.id,
            registerName: reg.name,
            canSellOffline: reg.canSellOffline,
            offlineAuthExpired: isOfflineAuthExpired(reg, now),
            pendingRevocation: reg.pendingRevocationAt != null,
            allocatedScaled,
            consumedOfflineScaled,
            remainingScaled,
          };
        });
        const onlineAvailableScaled = Math.max(0, fefo.totalAvailableScaled - totalReservedScaled);
        const lowStock =
          fefo.totalAvailableScaled <= Math.max(product.minStockScaled, product.quantityScale * 2) ||
          onlineAvailableScaled <= product.minStockScaled;

        const suggestedDefault = computeDefaultQuotaDistribution(
          fefo.totalAvailableScaled,
          product.quantityScale,
          offlineEligibleIds
        );

        items.push({
          product: {
            id: product.id,
            name: product.name,
            internalCode: product.internalCode,
            unit: product.unit,
            quantityScale: product.quantityScale,
            minStockScaled: product.minStockScaled,
          },
          physicalStockScaled: fefo.totalAvailableScaled,
          totalReservedScaled,
          onlineAvailableScaled,
          lowStock,
          quotas: perRegister,
          suggestedDefault: Object.fromEntries(suggestedDefault),
        });
      }

      return {
        registers: registers.map((r) => ({
          id: r.id,
          name: r.name,
          canSellOffline: r.canSellOffline,
          offlineAuthExpired: isOfflineAuthExpired(r, now),
          pendingRevocation: r.pendingRevocationAt != null,
        })),
        items,
      };
    });

    return json(data);
  } catch {
    return json({ error: 'service_unavailable' }, 503);
  }
}

export async function POST(req: NextRequest) {
  const user = await businessOwner(req);
  if (!user) return json({ error: 'unauthorized' }, 401);

  try {
    const body = await req.json();

    // Action 1: Set or return quota for a specific (registerId, productId)
    if (body?.action === 'set_quota') {
      const { registerId, productId, remainingScaled } = body;
      if (
        typeof registerId !== 'string' ||
        typeof productId !== 'string' ||
        !Number.isSafeInteger(remainingScaled) ||
        remainingScaled < 0 ||
        remainingScaled > 2147483647
      ) {
        return json({ error: 'invalid_input' }, 400);
      }

      const result = await prisma.$transaction(async (tx) => {
        await tx.$queryRaw`SELECT id FROM "Store" WHERE id = ${user.storeId} FOR UPDATE`;
        if (!(await lockOwnerSession(tx, user))) throw new Error('unauthorized');

        const [register, product] = await Promise.all([
          tx.posRegister.findFirst({ where: { id: registerId, storeId: user.storeId } }),
          tx.product.findFirst({ where: { id: productId, storeId: user.storeId, archived: false } }),
        ]);
        if (!register || register.revokedAt != null) throw new Error('register_not_found');
        if (!product) throw new Error('product_not_found');
        if (remainingScaled > 0 && (!register.canSellOffline || register.pendingRevocationAt != null || isOfflineAuthExpired(register))) {
          throw new Error('register_offline_disabled');
        }

        const todayIso = await getStoreTodayIso(tx, user.storeId);
        const fefo = await getProductFefoStock(tx, user.storeId, productId, todayIso);
        const otherReserved = await getProductReservedOfflineScaled(
          tx,
          user.storeId,
          productId,
          register.id
        );
        const maxAllowedForRegister = Math.max(0, fefo.totalAvailableScaled - otherReserved);
        if (remainingScaled > maxAllowedForRegister) {
          throw new Error('exceeds_available_stock');
        }

        const existing = await tx.offlineQuota.findUnique({
          where: { registerId_productId: { registerId: register.id, productId: product.id } },
        });
        const consumed = existing?.consumedOfflineScaled ?? 0;
        const newAllocated = consumed + remainingScaled;

        const saved = existing
          ? await tx.offlineQuota.update({
              where: { id: existing.id },
              data: { allocatedScaled: newAllocated, version: { increment: 1 } },
            })
          : await tx.offlineQuota.create({
              data: {
                id: randomUUID(),
                storeId: user.storeId,
                registerId: register.id,
                productId: product.id,
                allocatedScaled: newAllocated,
                consumedOfflineScaled: 0,
              },
            });

        return {
          quota: {
            productId: saved.productId,
            registerId: saved.registerId,
            allocatedScaled: saved.allocatedScaled,
            consumedOfflineScaled: saved.consumedOfflineScaled,
            remainingScaled: saved.allocatedScaled - saved.consumedOfflineScaled,
          },
          physicalStockScaled: fefo.totalAvailableScaled,
          onlineAvailableScaled: Math.max(
            0,
            fefo.totalAvailableScaled - otherReserved - remainingScaled
          ),
        };
      });

      return json(result);
    }

    // Action 2: Default proportional distribution across active offline-enabled registers
    if (body?.action === 'distribute_default') {
      const targetProductId = typeof body.productId === 'string' ? body.productId : undefined;
      const now = new Date();

      const updatedCount = await prisma.$transaction(async (tx) => {
        await tx.$queryRaw`SELECT id FROM "Store" WHERE id = ${user.storeId} FOR UPDATE`;
        if (!(await lockOwnerSession(tx, user))) throw new Error('unauthorized');

        const todayIso = await getStoreTodayIso(tx, user.storeId);
        const [products, registers] = await Promise.all([
          tx.product.findMany({
            where: {
              storeId: user.storeId,
              archived: false,
              ...(targetProductId ? { id: targetProductId } : {}),
            },
          }),
          tx.posRegister.findMany({
            where: {
              storeId: user.storeId,
              active: true,
              canSellOffline: true,
              revokedAt: null,
              pendingRevocationAt: null,
            },
            orderBy: { createdAtUtc: 'asc' },
          }),
        ]);

        const eligible = registers.filter((r) => !isOfflineAuthExpired(r, now));
        if (eligible.length === 0) throw new Error('no_offline_registers');

        let count = 0;
        for (const product of products) {
          const fefo = await getProductFefoStock(tx, user.storeId, product.id, todayIso);
          // Preserve reservations held by non-eligible (e.g. expired/pending-revocation) registers!
          const allQuotas = await tx.offlineQuota.findMany({
            where: { storeId: user.storeId, productId: product.id, register: { revokedAt: null } },
          });
          const eligibleSet = new Set(eligible.map((r) => r.id));
          const lockedByOtherRegisters = allQuotas
            .filter((q) => !eligibleSet.has(q.registerId))
            .reduce((sum, q) => sum + Math.max(0, q.allocatedScaled - q.consumedOfflineScaled), 0);

          const poolForEligible = Math.max(0, fefo.totalAvailableScaled - lockedByOtherRegisters);
          const dist = computeDefaultQuotaDistribution(
            poolForEligible,
            product.quantityScale,
            eligible.map((r) => r.id)
          );

          for (const reg of eligible) {
            const desiredRemaining = dist.get(reg.id) ?? 0;
            const existing = allQuotas.find((q) => q.registerId === reg.id);
            const consumed = existing?.consumedOfflineScaled ?? 0;
            if (existing) {
              await tx.offlineQuota.update({
                where: { id: existing.id },
                data: {
                  allocatedScaled: consumed + desiredRemaining,
                  version: { increment: 1 },
                },
              });
            } else if (desiredRemaining > 0) {
              await tx.offlineQuota.create({
                data: {
                  id: randomUUID(),
                  storeId: user.storeId,
                  registerId: reg.id,
                  productId: product.id,
                  allocatedScaled: desiredRemaining,
                  consumedOfflineScaled: 0,
                },
              });
            }
            count++;
          }
        }
        return count;
      });

      return json({ distributed: updatedCount });
    }

    return json({ error: 'invalid_action' }, 400);
  } catch (e: any) {
    if (e?.message === 'unauthorized') return json({ error: 'unauthorized' }, 401);
    if (e?.message === 'register_not_found' || e?.message === 'product_not_found') {
      return json({ error: e.message }, 404);
    }
    if (
      ['exceeds_available_stock', 'register_offline_disabled', 'no_offline_registers'].includes(
        e?.message
      )
    ) {
      return json({ error: e.message }, 409);
    }
    return json({ error: 'service_unavailable' }, 503);
  }
}
