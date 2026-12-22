import { NextRequest, NextResponse } from 'next/server';
import { createHash, randomUUID } from 'node:crypto';
import { prisma } from '@/lib/prisma';
import { isUuid } from '@/lib/business-auth';
import { authenticateBusinessActor, lockActorSession, roleHasPermission } from '@/lib/permissions';

const json = (data: unknown, status = 200) =>
  NextResponse.json(data, { status, headers: { 'Cache-Control': 'no-store' } });

class ReturnError extends Error {
  constructor(
    public code: string,
    public status = 400
  ) {
    super(code);
  }
}

export async function POST(
  req: NextRequest,
  context: { params: Promise<{ id: string }> }
) {
  const actor = await authenticateBusinessActor(req);
  if (!actor) return json({ error: 'unauthorized' }, 401);

  let body: any;
  try {
    body = await req.json();
  } catch {
    return json({ error: 'invalid_input' }, 400);
  }

  const kind = body?.kind === 'cancel' ? 'cancel' : 'return';
  const requiredAction = kind === 'cancel' ? 'sale.cancel' : 'sale.return';
  if (!roleHasPermission(actor.role, requiredAction)) {
    return json({ error: 'forbidden' }, 403);
  }
  const auth = { ok: true as const, actor };

  try {
    const { id: saleId } = await context.params;
    if (!saleId || saleId.length > 100) throw new ReturnError('invalid_sale_id', 400);
    if (!isUuid(body?.operationId)) throw new ReturnError('invalid_operation_id', 400);
    const reason = typeof body?.reason === 'string' ? body.reason.trim() : '';
    if (!reason || reason.length > 300) throw new ReturnError('reason_required', 400);

    const requestedLines: Array<{ saleLineId: string; quantityScaled: number }> | null =
      Array.isArray(body?.lines)
        ? body.lines.map((l: any) => {
            if (
              !l ||
              typeof l.saleLineId !== 'string' ||
              !l.saleLineId ||
              !Number.isSafeInteger(l.quantityScaled) ||
              l.quantityScaled <= 0
            ) {
              throw new ReturnError('invalid_lines', 400);
            }
            return { saleLineId: l.saleLineId, quantityScaled: l.quantityScaled };
          })
        : null;

    const digest = createHash('sha256')
      .update(
        JSON.stringify({
          kind: `sale_${kind}`,
          saleId,
          reason,
          lines: requestedLines
            ? [...requestedLines].sort((a, b) => a.saleLineId.localeCompare(b.saleLineId))
            : 'ALL',
        })
      )
      .digest('hex');

    const result = await prisma.$transaction(async (tx) => {
      await tx.$queryRaw`SELECT id FROM "Store" WHERE id = ${auth.actor.storeId} FOR UPDATE`;
      if (!(await lockActorSession(tx, auth.actor))) throw new ReturnError('unauthorized', 401);

      const previous = await tx.businessOperation.findUnique({
        where: { id: body.operationId },
      });
      if (previous) {
        if (
          previous.storeId !== auth.actor.storeId ||
          previous.kind !== `sale_${kind}` ||
          previous.requestHash !== digest
        ) {
          throw new ReturnError('operation_conflict', 409);
        }
        const existingReturn = await tx.saleReturn.findUnique({
          where: { id: previous.resultId },
          include: { lines: true },
        });
        return { saleReturn: existingReturn, duplicate: true };
      }

      const sale = await tx.sale.findFirst({
        where: { id: saleId, storeId: auth.actor.storeId },
        include: {
          lines: {
            include: {
              allocations: true,
              returnLines: true,
              product: { select: { quantityScale: true } },
            },
          },
          payments: { orderBy: { createdAtUtc: 'asc' } },
        },
      });
      if (!sale) throw new ReturnError('sale_not_found', 404);

      if (kind === 'return' && Array.isArray(body?.lines) && body.lines.length === 0) {
        throw new ReturnError('invalid_lines', 400);
      }

      const lineById = new Map(sale.lines.map((l) => [l.id, l]));
      const itemsToReturn: Array<{
        saleLine: (typeof sale.lines)[number];
        qtyReturnedScaled: number;
      }> = [];

      if (kind === 'cancel' || !requestedLines) {
        for (const sl of sale.lines) {
          const alreadyReturned = sl.returnLines.reduce((s, r) => s + r.quantityReturnedScaled, 0);
          const remaining = sl.quantityScaled - alreadyReturned;
          if (remaining > 0) {
            itemsToReturn.push({ saleLine: sl, qtyReturnedScaled: remaining });
          }
        }
        if (itemsToReturn.length === 0) throw new ReturnError('already_returned', 409);
      } else {
        const merged = new Map<string, number>();
        for (const reqLine of requestedLines) {
          merged.set(reqLine.saleLineId, (merged.get(reqLine.saleLineId) ?? 0) + reqLine.quantityScaled);
        }
        for (const [saleLineId, qty] of merged.entries()) {
          const sl = lineById.get(saleLineId);
          if (!sl) throw new ReturnError('sale_line_not_found', 404);
          const alreadyReturned = sl.returnLines.reduce((s, r) => s + r.quantityReturnedScaled, 0);
          if (alreadyReturned + qty > sl.quantityScaled) {
            throw new ReturnError('exceeds_sold_quantity', 409);
          }
          itemsToReturn.push({ saleLine: sl, qtyReturnedScaled: qty });
        }
      }

      const cashAccountId =
        sale.payments.find((p) => p.amountMinor > 0)?.cashAccountId ??
        sale.payments[0]?.cashAccountId ??
        (
          await tx.cashAccount.findFirst({
            where: { storeId: auth.actor.storeId, active: true, accountType: 'cash' },
            orderBy: { createdAtUtc: 'asc' },
          })
        )?.id;
      if (!cashAccountId) throw new ReturnError('cash_account_not_found', 409);

      const now = new Date();
      const returnId = randomUUID();
      const docPrefix = kind === 'cancel' ? 'ANN' : 'RET';
      const documentNumber = `${docPrefix}-${returnId.slice(0, 8).toUpperCase()}`;

      let totalRefundMinor = 0;
      const preparedLines: Array<{
        saleLine: (typeof sale.lines)[number];
        qtyReturnedScaled: number;
        refundMinor: number;
      }> = [];

      for (const item of itemsToReturn) {
        const prevQty = item.saleLine.returnLines.reduce((s, r) => s + r.quantityReturnedScaled, 0);
        const prevRefund = item.saleLine.returnLines.reduce((s, r) => s + r.refundMinor, 0);
        const remainingRefund = Math.max(0, item.saleLine.lineTotalMinor - prevRefund);
        let refundMinor: number;
        if (prevQty + item.qtyReturnedScaled >= item.saleLine.quantityScaled) {
          // Final partial return settles exact remaining amount to avoid rounding drift.
          refundMinor = remainingRefund;
        } else {
          const numerator = BigInt(item.saleLine.lineTotalMinor) * BigInt(item.qtyReturnedScaled);
          const denom = BigInt(item.saleLine.quantityScaled);
          const rounded = Number((numerator + denom / 2n) / denom);
          refundMinor = Math.min(remainingRefund, rounded);
        }
        totalRefundMinor += refundMinor;
        preparedLines.push({ ...item, refundMinor });
      }

      const createdReturn = await tx.saleReturn.create({
        data: {
          id: returnId,
          storeId: auth.actor.storeId,
          saleId: sale.id,
          kind,
          documentNumber,
          operationId: body.operationId,
          reason,
          totalRefundMinor,
          createdByUserId: auth.actor.id,
          returnDate: now,
          createdAtUtc: now,
        },
      });

      // Track quantities already restocked per batch from prior returns of each sale line
      const allPrevReturnLineIds = sale.lines.flatMap((sl) => sl.returnLines.map((rl) => rl.id));
      const priorRestocksByLineBatch = new Map<string, number>();
      if (allPrevReturnLineIds.length > 0) {
        const returnLineToSaleLine = new Map<string, string>();
        for (const sl of sale.lines) {
          for (const rl of sl.returnLines) returnLineToSaleLine.set(rl.id, sl.id);
        }
        const priorMovements = await tx.stockMovement.findMany({
          where: {
            storeId: auth.actor.storeId,
            movementType: { in: ['return_in', 'cancel_in'] },
            sourceId: { in: allPrevReturnLineIds },
          },
          select: { sourceId: true, batchId: true, quantitySignedScaled: true },
        });
        for (const mv of priorMovements) {
          if (!mv.sourceId || !mv.batchId || mv.quantitySignedScaled <= 0) continue;
          const slId = returnLineToSaleLine.get(mv.sourceId);
          if (!slId) continue;
          const key = `${slId}:${mv.batchId}`;
          priorRestocksByLineBatch.set(key, (priorRestocksByLineBatch.get(key) ?? 0) + mv.quantitySignedScaled);
        }
      }

      for (const item of preparedLines) {
        const returnLineId = randomUUID();
        await tx.saleReturnLine.create({
          data: {
            id: returnLineId,
            saleReturnId: returnId,
            saleLineId: item.saleLine.id,
            productId: item.saleLine.productId,
            quantityReturnedScaled: item.qtyReturnedScaled,
            refundMinor: item.refundMinor,
            createdAtUtc: now,
          },
        });

        // Restock back to original batches without ever exceeding each allocation's remaining returnable qty
        let rest = item.qtyReturnedScaled;
        for (const alloc of item.saleLine.allocations) {
          if (rest <= 0) break;
          const key = `${item.saleLine.id}:${alloc.batchId}`;
          const alreadyBack = priorRestocksByLineBatch.get(key) ?? 0;
          const remainingAlloc = Math.max(0, alloc.quantityAllocatedScaled - alreadyBack);
          const putBack = Math.min(rest, remainingAlloc);
          if (putBack > 0) {
            await tx.stockMovement.create({
              data: {
                id: randomUUID(),
                storeId: auth.actor.storeId,
                productId: item.saleLine.productId,
                batchId: alloc.batchId,
                movementType: kind === 'cancel' ? 'cancel_in' : 'return_in',
                quantitySignedScaled: putBack,
                unitCostMinor: alloc.unitCostMinor,
                operationId: body.operationId,
                sourceId: returnLineId,
                movementDate: now,
                createdAtUtc: now,
              },
            });
            priorRestocksByLineBatch.set(key, alreadyBack + putBack);
            rest -= putBack;
          }
        }
        if (rest > 0) {
          await tx.stockMovement.create({
            data: {
              id: randomUUID(),
              storeId: auth.actor.storeId,
              productId: item.saleLine.productId,
              batchId: item.saleLine.allocations[0]?.batchId ?? null,
              movementType: kind === 'cancel' ? 'cancel_in' : 'return_in',
              quantitySignedScaled: rest,
              unitCostMinor: item.saleLine.unitCostSnapshotMinor,
              operationId: body.operationId,
              sourceId: returnLineId,
              movementDate: now,
              createdAtUtc: now,
            },
          });
        }
      }

      // Compensatory negative cash entry + payment record linked to the original sale
      await tx.payment.create({
        data: {
          id: randomUUID(),
          saleId: sale.id,
          cashAccountId,
          paymentType: kind === 'cancel' ? 'cancel_refund' : 'return_refund',
          amountMinor: -totalRefundMinor,
          paymentDate: now,
          createdAtUtc: now,
        },
      });

      await tx.cashLedgerEntry.create({
        data: {
          id: randomUUID(),
          cashAccountId,
          entryType: kind === 'cancel' ? 'sale_cancel_out' : 'sale_return_out',
          amountSignedMinor: -totalRefundMinor,
          sourceType: 'sale_return',
          sourceId: returnId,
          operationId: body.operationId,
          entryDate: now,
          createdAtUtc: now,
        },
      });

      // Mark original sale status if fully cancelled/returned while NEVER deleting or altering original lines
      const allNowReturned = sale.lines.every((sl) => {
        const prev = sl.returnLines.reduce((s, r) => s + r.quantityReturnedScaled, 0);
        const nowAdd =
          preparedLines.find((p) => p.saleLine.id === sl.id)?.qtyReturnedScaled ?? 0;
        return prev + nowAdd >= sl.quantityScaled;
      });
      if (allNowReturned) {
        await tx.sale.update({
          where: { id: sale.id },
          data: { status: kind === 'cancel' ? 'cancelled' : 'returned' },
        });
      }

      await tx.auditEvent.create({
        data: {
          id: randomUUID(),
          storeId: auth.actor.storeId,
          userId: auth.actor.id,
          operationId: body.operationId,
          action: kind === 'cancel' ? 'sale_cancelled' : 'sale_returned',
          entityType: 'sale',
          entityId: sale.id,
          reason,
          detailsJson: JSON.stringify({ returnId, documentNumber, totalRefundMinor }),
        },
      });

      await tx.businessOperation.create({
        data: {
          id: body.operationId,
          storeId: auth.actor.storeId,
          kind: `sale_${kind}`,
          requestHash: digest,
          resultId: returnId,
        },
      });

      const fullReturn = await tx.saleReturn.findUnique({
        where: { id: createdReturn.id },
        include: { lines: true },
      });

      return { saleReturn: fullReturn, duplicate: false };
    });

    return json(result);
  } catch (e: any) {
    if (e instanceof ReturnError) return json({ error: e.code }, e.status);
    if (e?.code === 'P2002') return json({ error: 'operation_conflict' }, 409);
    return json({ error: 'service_unavailable' }, 503);
  }
}
