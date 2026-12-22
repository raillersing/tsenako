import { NextRequest, NextResponse } from 'next/server';
import { createHash, randomUUID } from 'node:crypto';
import { prisma } from '@/lib/prisma';
import { isUuid } from '@/lib/business-auth';
import {
  authenticateRegister,
  canAcceptNewOfflineSale,
  canReconcileRecordedOfflineSale,
} from '@/lib/register-auth';
import {
  allocateFromFefoBatches,
  getProductFefoStock,
  getProductOnlineAvailableScaled,
  getStoreTodayIso,
} from '@/lib/stock-quotas';

const json = (data: unknown, status = 200) =>
  NextResponse.json(data, { status, headers: { 'Cache-Control': 'no-store' } });

const maxInt = 2147483647;

class SyncReject extends Error {
  constructor(
    public statusKind: 'conflict' | 'rejected',
    public code: string,
    public httpStatus = 409
  ) {
    super(code);
  }
}

interface IncomingSaleLine {
  productId: string;
  productNameSnapshot: string;
  quantityScaled: number;
  unitPriceMinor: number;
  lineTotalMinor: number;
  discountMinor?: number;
}

interface IncomingSaleOp {
  operationId: string;
  saleId?: string;
  documentNumber?: string;
  saleDate?: string;
  soldOffline: boolean;
  cashAccountId?: string | null;
  lines: IncomingSaleLine[];
  paymentType?: string;
  amountMinor?: number;
}

function canonicalizeSale(op: IncomingSaleOp) {
  const lines = op.lines
    .map((l) => ({
      productId: l.productId,
      quantityScaled: l.quantityScaled,
      unitPriceMinor: l.unitPriceMinor,
      lineTotalMinor: l.lineTotalMinor,
      discountMinor: l.discountMinor ?? 0,
    }))
    .sort((a, b) =>
      a.productId.localeCompare(b.productId) ||
      a.quantityScaled - b.quantityScaled ||
      a.unitPriceMinor - b.unitPriceMinor ||
      a.lineTotalMinor - b.lineTotalMinor ||
      a.discountMinor - b.discountMinor
    );
  return {
    kind: 'register_sale',
    soldOffline: op.soldOffline,
    cashAccountId: op.cashAccountId || null,
    lines,
  };
}

function validateOp(raw: any): IncomingSaleOp {
  if (!raw || typeof raw !== 'object') throw new SyncReject('rejected', 'invalid_input', 400);
  if (!isUuid(raw.operationId)) throw new SyncReject('rejected', 'invalid_operation_id', 400);
  if (typeof raw.soldOffline !== 'boolean') throw new SyncReject('rejected', 'invalid_sold_offline', 400);
  if (!Array.isArray(raw.lines) || raw.lines.length < 1 || raw.lines.length > 100) {
    throw new SyncReject('rejected', 'invalid_lines', 400);
  }
  if (raw.saleId != null && (typeof raw.saleId !== 'string' || raw.saleId.length > 100)) {
    throw new SyncReject('rejected', 'invalid_sale_id', 400);
  }
  if (raw.cashAccountId != null && (typeof raw.cashAccountId !== 'string' || raw.cashAccountId.length > 100)) {
    throw new SyncReject('rejected', 'invalid_cash_account', 400);
  }

  const lines: IncomingSaleLine[] = [];
  for (const l of raw.lines) {
    if (
      !l ||
      typeof l.productId !== 'string' ||
      !l.productId ||
      l.productId.length > 100 ||
      typeof l.productNameSnapshot !== 'string' ||
      !l.productNameSnapshot.trim() ||
      l.productNameSnapshot.length > 200 ||
      !Number.isSafeInteger(l.quantityScaled) ||
      l.quantityScaled <= 0 ||
      l.quantityScaled > maxInt ||
      !Number.isSafeInteger(l.unitPriceMinor) ||
      l.unitPriceMinor < 0 ||
      l.unitPriceMinor > maxInt ||
      !Number.isSafeInteger(l.lineTotalMinor) ||
      l.lineTotalMinor < 0 ||
      l.lineTotalMinor > maxInt
    ) {
      throw new SyncReject('rejected', 'invalid_line', 400);
    }
    const discountMinor = l.discountMinor ?? 0;
    if (!Number.isSafeInteger(discountMinor) || discountMinor < 0 || discountMinor > maxInt) {
      throw new SyncReject('rejected', 'invalid_line_discount', 400);
    }
    lines.push({
      productId: l.productId,
      productNameSnapshot: l.productNameSnapshot.trim(),
      quantityScaled: l.quantityScaled,
      unitPriceMinor: l.unitPriceMinor,
      lineTotalMinor: l.lineTotalMinor,
      discountMinor,
    });
  }

  return {
    operationId: raw.operationId,
    saleId: raw.saleId,
    documentNumber: typeof raw.documentNumber === 'string' ? raw.documentNumber.slice(0, 40) : undefined,
    saleDate: typeof raw.saleDate === 'string' ? raw.saleDate : undefined,
    soldOffline: raw.soldOffline,
    cashAccountId: raw.cashAccountId || null,
    lines,
    paymentType: typeof raw.paymentType === 'string' ? raw.paymentType.slice(0, 40) : 'cash',
    amountMinor: raw.amountMinor,
  };
}

export async function POST(req: NextRequest) {
  const register = await authenticateRegister(req);
  if (!register) return json({ error: 'unauthorized_register' }, 401);

  let body: any;
  try {
    body = await req.json();
  } catch {
    return json({ error: 'invalid_json' }, 400);
  }

  if (body?.storeId && body.storeId !== register.storeId) {
    return json({ error: 'wrong_store' }, 403);
  }

  const rawOps: any[] = Array.isArray(body?.operations)
    ? body.operations
    : body?.operationId
      ? [body]
      : [];
  if (rawOps.length < 1 || rawOps.length > 100) {
    return json({ error: 'invalid_operations' }, 400);
  }

  const pendingCount =
    Number.isSafeInteger(body?.pendingCount) && body.pendingCount >= 0
      ? body.pendingCount
      : undefined;
  const oldestPendingAt =
    typeof body?.oldestPendingAt === 'string' && !Number.isNaN(Date.parse(body.oldestPendingAt))
      ? new Date(body.oldestPendingAt)
      : body?.oldestPendingAt === null
        ? null
        : undefined;

  const results: Array<{
    operationId: string;
    status: 'acked' | 'conflict' | 'rejected';
    duplicate?: boolean;
    saleId?: string;
    documentNumber?: string;
    error?: string;
  }> = [];

  for (const rawOp of rawOps) {
    const opIdFallback = typeof rawOp?.operationId === 'string' ? rawOp.operationId : '';
    try {
      const op = validateOp(rawOp);
      const digest = createHash('sha256')
        .update(JSON.stringify(canonicalizeSale(op)))
        .digest('hex');

      const outcome = await prisma.$transaction(
        async (tx) => {
          await tx.$queryRaw`SELECT id FROM "Store" WHERE id = ${register.storeId} FOR UPDATE`;
          const liveRegister = await tx.posRegister.findUnique({
            where: { id: register.id },
          });
          if (!liveRegister || liveRegister.storeId !== register.storeId) {
            throw new SyncReject('rejected', 'unauthorized_register', 401);
          }
          if (liveRegister.revokedAt != null) {
            throw new SyncReject('rejected', 'register_revoked', 403);
          }

          // Idempotence & conflict check BEFORE any mutation
          const previous = await tx.businessOperation.findUnique({
            where: { id: op.operationId },
          });
          if (previous) {
            if (
              previous.storeId !== register.storeId ||
              previous.kind !== 'register_sale' ||
              previous.requestHash !== digest
            ) {
              throw new SyncReject('conflict', 'operation_conflict', 409);
            }
            const existingSale = await tx.sale.findUnique({
              where: { id: previous.resultId },
              select: { id: true, documentNumber: true },
            });
            return {
              operationId: op.operationId,
              status: 'acked' as const,
              duplicate: true,
              saleId: existingSale?.id ?? previous.resultId,
              documentNumber: existingSale?.documentNumber,
            };
          }

          const existingByOp = await tx.sale.findUnique({
            where: { operationId: op.operationId },
            select: { id: true },
          });
          if (existingByOp) {
            throw new SyncReject('conflict', 'operation_conflict', 409);
          }

          // Validate online vs offline permission
          const now = new Date();
          if (op.soldOffline) {
            if (!canReconcileRecordedOfflineSale(liveRegister)) {
              throw new SyncReject('rejected', 'offline_not_authorized', 403);
            }
          } else {
            if (!liveRegister.active || !liveRegister.canSellOnline || liveRegister.pendingRevocationAt != null) {
              throw new SyncReject('rejected', 'online_not_authorized', 403);
            }
          }

          // Group requested quantities by productId
          const qtyByProduct = new Map<string, number>();
          let totalMinor = 0;
          let discountMinor = 0;
          for (const line of op.lines) {
            const nextQty = (qtyByProduct.get(line.productId) ?? 0) + line.quantityScaled;
            if (!Number.isSafeInteger(nextQty) || nextQty > maxInt) {
              throw new SyncReject('rejected', 'amount_out_of_range', 400);
            }
            qtyByProduct.set(line.productId, nextQty);
            totalMinor += line.lineTotalMinor + (line.discountMinor ?? 0);
            discountMinor += line.discountMinor ?? 0;
          }
          const netAmountMinor = totalMinor - discountMinor;
          if (!Number.isSafeInteger(totalMinor) || totalMinor > maxInt || netAmountMinor < 0) {
            throw new SyncReject('rejected', 'amount_out_of_range', 400);
          }

          const productIds = [...qtyByProduct.keys()];
          const products = await tx.product.findMany({
            where: { id: { in: productIds }, storeId: register.storeId },
          });
          if (products.length !== productIds.length) {
            throw new SyncReject('rejected', 'product_not_found', 404);
          }
          const productById = new Map(products.map((p) => [p.id, p]));

  // Validate line arithmetic and offline sale timestamp window before writing
          const parsedSaleDate =
            op.saleDate && !Number.isNaN(Date.parse(op.saleDate)) ? new Date(op.saleDate) : now;
          if (
            op.soldOffline &&
            liveRegister.offlineAuthExpiresAt != null &&
            parsedSaleDate > liveRegister.offlineAuthExpiresAt
          ) {
            throw new SyncReject('rejected', 'offline_authorization_expired', 403);
          }

          for (const line of op.lines) {
            const product = productById.get(line.productId)!;
            const scale = BigInt(product.quantityScale);
            if (scale <= 0n) {
              throw new SyncReject('rejected', 'invalid_product_scale', 409);
            }
            const grossNum = BigInt(line.quantityScaled) * BigInt(line.unitPriceMinor);
            const expectedGross = Number((grossNum + scale / 2n) / scale);
            const discount = line.discountMinor ?? 0;
            if (discount > expectedGross || line.lineTotalMinor !== expectedGross - discount) {
              throw new SyncReject('rejected', 'invalid_line_amount', 400);
            }
          }

          const cashAccount = await tx.cashAccount.findFirst({
            where: {
              storeId: register.storeId,
              active: true,
              ...(op.cashAccountId ? { id: op.cashAccountId } : { accountType: 'cash' }),
            },
            orderBy: { createdAtUtc: 'asc' },
          });
          if (!cashAccount) {
            throw new SyncReject('rejected', 'cash_account_not_found', 409);
          }

          const todayIso = await getStoreTodayIso(tx, register.storeId);

          // Quota & stock verification + FEFO allocation per product
          const quotaUpdates: Array<{ quotaId: string; addConsumedScaled: number }> = [];
          const fefoByProduct = new Map<
            string,
            { batchId: string; remainingScaled: number; unitCostMinor: number | null }[]
          >();

          for (const [productId, requiredScaled] of qtyByProduct.entries()) {
            if (op.soldOffline) {
              const quota = await tx.offlineQuota.findUnique({
                where: { registerId_productId: { registerId: liveRegister.id, productId } },
              });
              const remainingQuota = quota
                ? Math.max(0, quota.allocatedScaled - quota.consumedOfflineScaled)
                : 0;
              if (!quota || remainingQuota < requiredScaled) {
                throw new SyncReject('rejected', 'insufficient_offline_quota', 409);
              }
              const fefo = await getProductFefoStock(tx, register.storeId, productId, todayIso);
              if (fefo.totalAvailableScaled < requiredScaled) {
                throw new SyncReject('rejected', 'insufficient_stock', 409);
              }
              fefoByProduct.set(
                productId,
                fefo.batches.map((b) => ({ ...b }))
              );
              quotaUpdates.push({ quotaId: quota.id, addConsumedScaled: requiredScaled });
            } else {
              const availability = await getProductOnlineAvailableScaled(
                tx,
                register.storeId,
                productId,
                todayIso
              );
              if (availability.onlineAvailableScaled < requiredScaled) {
                throw new SyncReject('rejected', 'insufficient_stock', 409);
              }
              fefoByProduct.set(
                productId,
                availability.batches.map((b) => ({ ...b }))
              );
            }
          }

          const saleId = op.saleId && isUuid(op.saleId) ? op.saleId : randomUUID();
          const documentNumber = op.documentNumber || `V-${saleId.slice(0, 8).toUpperCase()}`;
          const saleDate = parsedSaleDate;

          await tx.sale.create({
            data: {
              id: saleId,
              storeId: register.storeId,
              registerId: liveRegister.id,
              soldOffline: op.soldOffline,
              documentNumber,
              operationId: op.operationId,
              totalMinor,
              discountMinor,
              netAmountMinor,
              status: 'final',
              saleDate,
              createdAtUtc: now,
            },
          });

          for (const line of op.lines) {
            const product = productById.get(line.productId)!;
            const pool = fefoByProduct.get(line.productId)!;
            const selected = allocateFromFefoBatches(
              pool.map((b) => ({
                ...b,
                expiryDate: null,
                receivedDate: now,
              })),
              line.quantityScaled
            );
            if (!selected) {
              throw new SyncReject('rejected', 'insufficient_stock', 409);
            }
            // Mutate in-memory pool remaining quantities for subsequent lines of same product
            for (const alloc of selected) {
              const target = pool.find((b) => b.batchId === alloc.batchId);
              if (target) target.remainingScaled -= alloc.qty;
            }

            const lineId = randomUUID();
            const costSum = selected.reduce(
              (sum, a) => sum + BigInt(a.cost ?? 0) * BigInt(a.qty),
              0n
            );
            const unitCost = selected.some((a) => a.cost == null)
              ? null
              : Number((costSum + BigInt(Math.floor(line.quantityScaled / 2))) / BigInt(line.quantityScaled));

            // Preserve historical snapshots from the register sale (never overwritten by newer catalog prices)
            await tx.saleLine.create({
              data: {
                id: lineId,
                saleId,
                productId: product.id,
                productNameSnapshot: line.productNameSnapshot,
                quantityScaled: line.quantityScaled,
                unitPriceMinor: line.unitPriceMinor,
                discountMinor: line.discountMinor ?? 0,
                lineTotalMinor: line.lineTotalMinor,
                unitCostSnapshotMinor: unitCost,
                createdAtUtc: now,
              },
            });

            for (const alloc of selected) {
              await tx.saleBatchAllocation.create({
                data: {
                  id: randomUUID(),
                  saleLineId: lineId,
                  batchId: alloc.batchId,
                  quantityAllocatedScaled: alloc.qty,
                  unitCostMinor: alloc.cost,
                  createdAtUtc: now,
                },
              });
              await tx.stockMovement.create({
                data: {
                  id: randomUUID(),
                  storeId: register.storeId,
                  productId: product.id,
                  batchId: alloc.batchId,
                  movementType: 'sale_out',
                  quantitySignedScaled: -alloc.qty,
                  unitCostMinor: alloc.cost,
                  operationId: op.operationId,
                  sourceId: lineId,
                  movementDate: saleDate,
                  createdAtUtc: now,
                },
              });
            }
          }

          for (const qUpdate of quotaUpdates) {
            await tx.offlineQuota.update({
              where: { id: qUpdate.quotaId },
              data: {
                consumedOfflineScaled: { increment: qUpdate.addConsumedScaled },
                version: { increment: 1 },
              },
            });
          }

          await tx.payment.create({
            data: {
              id: randomUUID(),
              saleId,
              cashAccountId: cashAccount.id,
              paymentType: op.paymentType ?? 'cash',
              amountMinor: netAmountMinor,
              paymentDate: saleDate,
              createdAtUtc: now,
            },
          });

          await tx.cashLedgerEntry.create({
            data: {
              id: randomUUID(),
              cashAccountId: cashAccount.id,
              entryType: 'sale_in',
              amountSignedMinor: netAmountMinor,
              sourceType: 'sale',
              sourceId: saleId,
              operationId: op.operationId,
              entryDate: saleDate,
              createdAtUtc: now,
            },
          });

          await tx.businessOperation.create({
            data: {
              id: op.operationId,
              storeId: register.storeId,
              kind: 'register_sale',
              requestHash: digest,
              resultId: saleId,
            },
          });

          await tx.posRegister.update({
            where: { id: liveRegister.id },
            data: {
              lastSeenAt: now,
              lastSyncedAt: now,
              ...(pendingCount !== undefined ? { lastKnownPendingCount: pendingCount } : {}),
              ...(oldestPendingAt !== undefined ? { lastKnownOldestPendingAt: oldestPendingAt } : {}),
            },
          });

          return {
            operationId: op.operationId,
            status: 'acked' as const,
            duplicate: false,
            saleId,
            documentNumber,
          };
        },
        { timeout: 30000 }
      );

      results.push(outcome);
    } catch (e: any) {
      if (e instanceof SyncReject) {
        results.push({
          operationId: opIdFallback,
          status: e.statusKind,
          error: e.code,
        });
      } else if (e?.code === 'P2002') {
        results.push({
          operationId: opIdFallback,
          status: 'conflict',
          error: 'operation_conflict',
        });
      } else {
        results.push({
          operationId: opIdFallback,
          status: 'rejected',
          error: 'service_unavailable',
        });
      }
    }
  }

  // Update register heartbeat only for non-revoked registers
  if (register.revokedAt == null) {
    await prisma.posRegister
      .updateMany({
        where: { id: register.id, revokedAt: null },
        data: {
          lastSeenAt: new Date(),
          ...(pendingCount !== undefined ? { lastKnownPendingCount: pendingCount } : {}),
          ...(oldestPendingAt !== undefined ? { lastKnownOldestPendingAt: oldestPendingAt } : {}),
        },
      })
      .catch(() => {});
  }

  const allConflict = results.every((r) => r.status === 'conflict');
  const httpStatus = rawOps.length === 1 && allConflict ? 409 : 200;
  return json({ results }, httpStatus);
}
