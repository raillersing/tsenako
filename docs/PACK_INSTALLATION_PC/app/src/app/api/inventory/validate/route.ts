import { NextRequest, NextResponse } from 'next/server';
import { createHash, randomUUID } from 'node:crypto';
import { prisma } from '@/lib/prisma';
import { isUuid } from '@/lib/business-auth';
import { lockActorSession, requirePermission } from '@/lib/permissions';
import { getProductFefoStock, getStoreTodayIso } from '@/lib/stock-quotas';

const json = (data: unknown, status = 200) =>
  NextResponse.json(data, { status, headers: { 'Cache-Control': 'no-store' } });

class InvError extends Error {
  constructor(
    public code: string,
    public status = 400
  ) {
    super(code);
  }
}

export async function POST(req: NextRequest) {
  const auth = await requirePermission(req, 'inventory.validate');
  if (!auth.ok) return json({ error: auth.error }, auth.status);

  try {
    const body = await req.json();
    if (!body || !isUuid(body.operationId) || !Array.isArray(body.lines) || body.lines.length < 1 || body.lines.length > 500) {
      throw new InvError('invalid_input', 400);
    }

    const lines: Array<{ productId: string; countedScaled: number; reason: string | null }> = [];
    const seen = new Set<string>();
    for (const raw of body.lines) {
      if (
        !raw ||
        typeof raw.productId !== 'string' ||
        !raw.productId ||
        seen.has(raw.productId) ||
        !Number.isSafeInteger(raw.countedScaled) ||
        raw.countedScaled < 0 ||
        raw.countedScaled > 2147483647
      ) {
        throw new InvError('invalid_lines', 400);
      }
      seen.add(raw.productId);
      const reason = typeof raw.reason === 'string' && raw.reason.trim() ? raw.reason.trim().slice(0, 200) : null;
      lines.push({ productId: raw.productId, countedScaled: raw.countedScaled, reason });
    }

    const digest = createHash('sha256')
      .update(
        JSON.stringify({
          kind: 'inventory_validate',
          lines: [...lines].sort((a, b) => a.productId.localeCompare(b.productId)),
        })
      )
      .digest('hex');

    const result = await prisma.$transaction(async (tx) => {
      await tx.$queryRaw`SELECT id FROM "Store" WHERE id = ${auth.actor.storeId} FOR UPDATE`;
      if (!(await lockActorSession(tx, auth.actor))) throw new InvError('unauthorized', 401);

      const previous = await tx.businessOperation.findUnique({ where: { id: body.operationId } });
      if (previous) {
        if (
          previous.storeId !== auth.actor.storeId ||
          previous.kind !== 'inventory_validate' ||
          previous.requestHash !== digest
        ) {
          throw new InvError('operation_conflict', 409);
        }
        return { id: previous.resultId, duplicate: true };
      }

      const todayIso = await getStoreTodayIso(tx, auth.actor.storeId);
      const now = new Date();
      const countId = randomUUID();

      await tx.inventoryCount.create({
        data: {
          id: countId,
          storeId: auth.actor.storeId,
          status: 'validated',
          countDate: now,
          operationId: body.operationId,
          createdAtUtc: now,
        },
      });

      const adjustments: Array<{ productId: string; expectedScaled: number; countedScaled: number; differenceScaled: number }> = [];

      for (const line of lines) {
        const product = await tx.product.findFirst({
          where: { id: line.productId, storeId: auth.actor.storeId },
          select: { id: true },
        });
        if (!product) throw new InvError('product_not_found', 404);

        const fefo = await getProductFefoStock(tx, auth.actor.storeId, product.id, todayIso);
        const expectedScaled = fefo.totalAvailableScaled;
        const differenceScaled = line.countedScaled - expectedScaled;
        if (differenceScaled < 0 && !line.reason) {
          throw new InvError('negative_adjustment_reason_required', 400);
        }

        const countLineId = randomUUID();
        let targetBatchId: string | null = null;
        const batchAdjustments: Array<{ batchId: string; qtySignedScaled: number }> = [];

        if (differenceScaled > 0) {
          targetBatchId = fefo.batches[0]?.batchId ?? null;
          if (!targetBatchId) {
            const newBatchId = randomUUID();
            await tx.stockBatch.create({
              data: {
                id: newBatchId,
                productId: product.id,
                lotNumber: `INV-${countId.slice(0, 6).toUpperCase()}`,
                receivedDate: now,
                createdAtUtc: now,
              },
            });
            targetBatchId = newBatchId;
          }
          batchAdjustments.push({ batchId: targetBatchId, qtySignedScaled: differenceScaled });
        } else if (differenceScaled < 0) {
          // Drain negative adjustments across non-expired batches in FEFO order
          // so no individual batch ever goes negative (which would hide deductions
          // behind Math.max(0, remaining) and create phantom stock).
          let remainingToDeduct = -differenceScaled;
          for (const batch of fefo.batches) {
            if (remainingToDeduct <= 0) break;
            const take = Math.min(remainingToDeduct, batch.remainingScaled);
            if (take > 0) {
              batchAdjustments.push({ batchId: batch.batchId, qtySignedScaled: -take });
              remainingToDeduct -= take;
            }
          }
          if (remainingToDeduct > 0) {
            throw new InvError('insufficient_stock_for_adjustment', 409);
          }
          targetBatchId = batchAdjustments.length === 1 ? batchAdjustments[0].batchId : null;
        }

        await tx.inventoryCountLine.create({
          data: {
            id: countLineId,
            inventoryCountId: countId,
            productId: product.id,
            batchId: targetBatchId,
            countedQuantityScaled: line.countedScaled,
            expectedQuantityScaled: expectedScaled,
            differenceScaled,
            createdAtUtc: now,
          },
        });

        for (const adj of batchAdjustments) {
          await tx.stockMovement.create({
            data: {
              id: randomUUID(),
              storeId: auth.actor.storeId,
              productId: product.id,
              batchId: adj.batchId,
              movementType: 'inventory_adjust',
              quantitySignedScaled: adj.qtySignedScaled,
              operationId: body.operationId,
              sourceId: countLineId,
              movementDate: now,
              createdAtUtc: now,
            },
          });
        }

        adjustments.push({
          productId: product.id,
          expectedScaled,
          countedScaled: line.countedScaled,
          differenceScaled,
        });
      }

      const reasonsByProduct = lines
        .filter((l) => l.reason)
        .map((l) => ({ productId: l.productId, reason: l.reason }));

      await tx.auditEvent.create({
        data: {
          id: randomUUID(),
          storeId: auth.actor.storeId,
          userId: auth.actor.id,
          operationId: body.operationId,
          action: 'inventory_validated',
          entityType: 'inventory_count',
          entityId: countId,
          reason: reasonsByProduct.length > 0 ? reasonsByProduct.map((r) => r.reason).join(' | ').slice(0, 500) : null,
          detailsJson: JSON.stringify({
            adjustmentsCount: adjustments.length,
            reasons: reasonsByProduct,
          }),
        },
      });

      await tx.businessOperation.create({
        data: {
          id: body.operationId,
          storeId: auth.actor.storeId,
          kind: 'inventory_validate',
          requestHash: digest,
          resultId: countId,
        },
      });

      return { id: countId, duplicate: false, adjustments };
    });

    return json(result);
  } catch (e: any) {
    if (e instanceof InvError) return json({ error: e.code }, e.status);
    if (e?.code === 'P2002') return json({ error: 'operation_conflict' }, 409);
    return json({ error: 'service_unavailable' }, 503);
  }
}
