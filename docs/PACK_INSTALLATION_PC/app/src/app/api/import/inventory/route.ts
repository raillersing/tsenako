import { NextRequest, NextResponse } from 'next/server';
import { createHash, randomUUID } from 'node:crypto';
import { prisma } from '@/lib/prisma';
import { isUuid } from '@/lib/business-auth';
import { lockActorSession, requirePermission } from '@/lib/permissions';
import {
  analyzeImportRows,
  type ColumnMapping,
  type ExistingProductRef,
  type ImportKind,
  type ImportMatchKey,
} from '@/lib/excel-import';

const json = (data: unknown, status = 200) =>
  NextResponse.json(data, { status, headers: { 'Cache-Control': 'no-store' } });

async function loadExistingProducts(storeId: string): Promise<ExistingProductRef[]> {
  const [products, initialMovements] = await Promise.all([
    prisma.product.findMany({
      where: { storeId },
      include: { barcodes: { where: { active: true }, select: { normalizedCode: true } } },
    }),
    prisma.stockMovement.findMany({
      where: { storeId, movementType: 'initial_stock_in' },
      select: { productId: true },
      distinct: ['productId'],
    }),
  ]);
  const initialSet = new Set(initialMovements.map((m) => m.productId));
  return products.map((p) => ({
    id: p.id,
    internalCode: p.internalCode,
    name: p.name,
    salePriceMinor: p.salePriceMinor,
    unit: p.unit,
    quantityScale: p.quantityScale,
    barcodes: p.barcodes.map((b) => b.normalizedCode),
    hasInitialStock: initialSet.has(p.id),
  }));
}

export async function GET(req: NextRequest) {
  const auth = await requirePermission(req, 'import.excel');
  if (!auth.ok) return json({ error: auth.error }, auth.status);
  try {
    const [presets, runs] = await Promise.all([
      prisma.importMappingPreset.findMany({
        where: { storeId: auth.actor.storeId },
        orderBy: { updatedAtUtc: 'desc' },
      }),
      prisma.importRun.findMany({
        where: { storeId: auth.actor.storeId },
        orderBy: { createdAtUtc: 'desc' },
        take: 15,
      }),
    ]);
    return json({
      presets: presets.map((p) => ({
        id: p.id,
        name: p.name,
        importKind: p.importKind,
        matchKey: p.matchKey,
        mapping: JSON.parse(p.mappingJson),
        updatedAtUtc: p.updatedAtUtc.toISOString(),
      })),
      runs: runs.map((r) => ({
        id: r.id,
        operationId: r.operationId,
        importKind: r.importKind,
        createdCount: r.createdCount,
        updatedCount: r.updatedCount,
        skippedCount: r.skippedCount,
        rejectedCount: r.rejectedCount,
        createdAtUtc: r.createdAtUtc.toISOString(),
      })),
    });
  } catch {
    return json({ error: 'service_unavailable' }, 503);
  }
}

export async function POST(req: NextRequest) {
  const auth = await requirePermission(req, 'import.excel');
  if (!auth.ok) return json({ error: auth.error }, auth.status);

  try {
    const body = await req.json();
    if (body?.storeId && body.storeId !== auth.actor.storeId) {
      return json({ error: 'forbidden' }, 403);
    }

    const action = body?.action ?? 'commit';
    const importKind: ImportKind =
      body?.importKind === 'initial_stock' ? 'initial_stock' : 'catalog';
    const matchKey: ImportMatchKey =
      body?.matchKey === 'barcode' ? 'barcode' : 'internalCode';
    const mapping: ColumnMapping =
      body?.mapping && typeof body.mapping === 'object' ? body.mapping : {};

    if (action === 'save_preset') {
      const name = typeof body?.presetName === 'string' ? body.presetName.trim() : '';
      if (!name || name.length > 80) return json({ error: 'invalid_preset_name' }, 400);
      const preset = await prisma.importMappingPreset.upsert({
        where: {
          storeId_name_importKind: {
            storeId: auth.actor.storeId,
            name,
            importKind,
          },
        },
        create: {
          id: randomUUID(),
          storeId: auth.actor.storeId,
          name,
          importKind,
          matchKey,
          mappingJson: JSON.stringify(mapping),
        },
        update: {
          matchKey,
          mappingJson: JSON.stringify(mapping),
        },
      });
      return json({ preset: { ...preset, mapping } });
    }

    if (!Array.isArray(body?.rows) || body.rows.length < 1 || body.rows.length > 2000) {
      return json({ error: 'invalid_rows' }, 400);
    }

    const existingProducts = await loadExistingProducts(auth.actor.storeId);
    const preview = analyzeImportRows({
      importKind,
      matchKey,
      mapping,
      rawRows: body.rows,
      existingProducts,
    });

    if (action === 'preview') {
      return json({ preview });
    }

    if (action !== 'commit') return json({ error: 'invalid_action' }, 400);
    if (body.confirmed !== true) return json({ error: 'confirmation_required' }, 400);
    if (!isUuid(body.operationId)) return json({ error: 'invalid_operation_id' }, 400);

    const operationId = body.operationId;
    const fileHash = createHash('sha256')
      .update(JSON.stringify({ importKind, matchKey, mapping, rows: body.rows }))
      .digest('hex');

    const committed = await prisma.$transaction(
      async (tx) => {
        await tx.$queryRaw`SELECT id FROM "Store" WHERE id = ${auth.actor.storeId} FOR UPDATE`;
        if (!(await lockActorSession(tx, auth.actor))) throw new Error('unauthorized');

        const existingRun = await tx.importRun.findUnique({ where: { operationId } });
        if (existingRun) {
          if (existingRun.storeId !== auth.actor.storeId || existingRun.fileHash !== fileHash) {
            throw new Error('operation_conflict');
          }
          return {
            duplicate: true,
            runId: existingRun.id,
            createdCount: existingRun.createdCount,
            updatedCount: existingRun.updatedCount,
            skippedCount: existingRun.skippedCount,
            rejectedCount: existingRun.rejectedCount,
            report: JSON.parse(existingRun.reportJson),
          };
        }

        // Re-analyze inside the transaction under store lock for strict concurrency safety
        const [products, initialMovements] = await Promise.all([
          tx.product.findMany({
            where: { storeId: auth.actor.storeId },
            include: { barcodes: { where: { active: true }, select: { normalizedCode: true } } },
          }),
          tx.stockMovement.findMany({
            where: { storeId: auth.actor.storeId, movementType: 'initial_stock_in' },
            select: { productId: true },
            distinct: ['productId'],
          }),
        ]);
        const initialSet = new Set(initialMovements.map((m) => m.productId));
        const lockedReport = analyzeImportRows({
          importKind,
          matchKey,
          mapping,
          rawRows: body.rows,
          existingProducts: products.map((p) => ({
            id: p.id,
            internalCode: p.internalCode,
            name: p.name,
            salePriceMinor: p.salePriceMinor,
            unit: p.unit,
            quantityScale: p.quantityScale,
            barcodes: p.barcodes.map((b) => b.normalizedCode),
            hasInitialStock: initialSet.has(p.id),
          })),
        });

        let createdCount = 0;
        let updatedCount = 0;
        let skippedCount = lockedReport.summary.duplicate + lockedReport.summary.ambiguous;
        const rejectedCount = lockedReport.summary.rejected;
        const now = new Date();

        if (importKind === 'catalog') {
          const toApply = lockedReport.rows.filter(
            (r) => r.action === 'create' || r.action === 'update'
          );
          let nextVersion = 1;
          if (toApply.length > 0) {
            const store = await tx.store.update({
              where: { id: auth.actor.storeId },
              data: { catalogVersion: { increment: 1 } },
              select: { catalogVersion: true },
            });
            nextVersion = store.catalogVersion;
          }

          for (const row of toApply) {
            if (row.action === 'create') {
              const prodId = randomUUID();
              await tx.product.create({
                data: {
                  id: prodId,
                  storeId: auth.actor.storeId,
                  internalCode: row.internalCode!,
                  name: row.name!,
                  unit: row.unit ?? 'pcs',
                  quantityScale: row.quantityScale ?? 1000,
                  salePriceMinor: row.salePriceMinor!,
                  syncVersion: nextVersion,
                  ...(row.barcode
                    ? {
                        barcodes: {
                          create: {
                            id: randomUUID(),
                            rawCode: row.barcode,
                            normalizedCode: row.barcode,
                          },
                        },
                      }
                    : {}),
                },
              });
              createdCount++;
            } else if (row.action === 'update' && row.matchedProductId) {
              await tx.product.update({
                where: { id: row.matchedProductId },
                data: {
                  name: row.name!,
                  salePriceMinor: row.salePriceMinor!,
                  ...(row.unit ? { unit: row.unit } : {}),
                  ...(row.quantityScale ? { quantityScale: row.quantityScale } : {}),
                  syncVersion: nextVersion,
                },
              });
              if (row.barcode) {
                const existsBc = await tx.productBarcode.findFirst({
                  where: {
                    normalizedCode: row.barcode,
                    active: true,
                    product: { storeId: auth.actor.storeId },
                  },
                });
                if (!existsBc) {
                  await tx.productBarcode.create({
                    data: {
                      id: randomUUID(),
                      productId: row.matchedProductId,
                      rawCode: row.barcode,
                      normalizedCode: row.barcode,
                    },
                  });
                }
              }
              updatedCount++;
            }
          }
        } else {
          // initial_stock: create one atomic StockReceipt + batches + initial_stock_in movements
          const toApply = lockedReport.rows.filter(
            (r) => r.action === 'create' && r.matchedProductId && r.initialQuantityScaled
          );
          if (toApply.length > 0) {
            const receiptId = randomUUID();
            await tx.stockReceipt.create({
              data: {
                id: receiptId,
                storeId: auth.actor.storeId,
                documentNumber: `INIT-${receiptId.slice(0, 8).toUpperCase()}`,
                operationId,
                receiptDate: now,
                createdAtUtc: now,
              },
            });
            for (const row of toApply) {
              const batchId = randomUUID();
              await tx.stockBatch.create({
                data: {
                  id: batchId,
                  productId: row.matchedProductId!,
                  lotNumber: row.lotNumber ?? 'STOCK-INITIAL',
                  expiryDate: row.expiryDate ? new Date(`${row.expiryDate}T00:00:00.000Z`) : null,
                  receivedDate: now,
                  unitCostMinor: row.unitCostMinor ?? 0,
                  createdAtUtc: now,
                },
              });
              await tx.stockReceiptLine.create({
                data: {
                  id: randomUUID(),
                  receiptId,
                  productId: row.matchedProductId!,
                  batchId,
                  quantityReceivedScaled: row.initialQuantityScaled!,
                  unitCostMinor: row.unitCostMinor ?? 0,
                  createdAtUtc: now,
                },
              });
              await tx.stockMovement.create({
                data: {
                  id: randomUUID(),
                  storeId: auth.actor.storeId,
                  productId: row.matchedProductId!,
                  batchId,
                  movementType: 'initial_stock_in',
                  quantitySignedScaled: row.initialQuantityScaled!,
                  unitCostMinor: row.unitCostMinor ?? 0,
                  operationId,
                  sourceId: receiptId,
                  movementDate: now,
                  createdAtUtc: now,
                },
              });
              createdCount++;
            }
          }
        }

        const runId = randomUUID();
        await tx.importRun.create({
          data: {
            id: runId,
            storeId: auth.actor.storeId,
            operationId,
            importKind,
            fileHash,
            createdCount,
            updatedCount,
            skippedCount,
            rejectedCount,
            reportJson: JSON.stringify(lockedReport),
            createdAtUtc: now,
          },
        });

        return {
          duplicate: false,
          runId,
          createdCount,
          updatedCount,
          skippedCount,
          rejectedCount,
          report: lockedReport,
        };
      },
      { timeout: 60000 }
    );

    return json(committed);
  } catch (e: any) {
    if (e?.message === 'unauthorized') return json({ error: 'unauthorized' }, 401);
    if (e?.message === 'operation_conflict' || e?.code === 'P2002') {
      return json({ error: 'operation_conflict' }, 409);
    }
    return json({ error: 'service_unavailable' }, 503);
  }
}
