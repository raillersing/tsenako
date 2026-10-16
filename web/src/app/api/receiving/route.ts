import { NextRequest, NextResponse } from 'next/server';
import { prisma } from '@/lib/prisma';
import { randomUUID } from 'crypto';

// Réception atomique : receipt + lines + batches + receipt_in + audit
export async function POST(req: NextRequest) {
  try {
    const { storeId, supplierId, productId, qtyScaled, costMinor, lot, expiry, operationId } = await req.json();
    const opId = operationId ?? randomUUID();
    const existing = await prisma.stockReceipt.findUnique({ where: { operationId: opId } });
    if (existing) return NextResponse.json({ id: existing.id, duplicate: true });

    const now = new Date();
    const receiptId = randomUUID();
    const batchId = randomUUID();
    const result = await prisma.$transaction(async (tx) => {
      const batch = await tx.stockBatch.create({
        data: { id: batchId, productId, lotNumber: lot ?? null, expiryDate: expiry ? new Date(expiry) : null, receivedDate: now, unitCostMinor: costMinor ?? null, supplierId: supplierId ?? null, createdAtUtc: now },
      });
      const receipt = await tx.stockReceipt.create({
        data: { id: receiptId, storeId, supplierId: supplierId ?? null, documentNumber: `R-${receiptId.slice(0, 8).toUpperCase()}`, operationId: opId, receiptDate: now, createdAtUtc: now },
      });
      await tx.stockReceiptLine.create({ data: { id: randomUUID(), receiptId: receipt.id, productId, batchId: batch.id, quantityReceivedScaled: qtyScaled, unitCostMinor: costMinor ?? null, createdAtUtc: now } });
      await tx.stockMovement.create({ data: { id: randomUUID(), storeId, productId, batchId: batch.id, movementType: 'receipt_in', quantitySignedScaled: qtyScaled, unitCostMinor: costMinor ?? null, operationId: opId, sourceId: receipt.id, movementDate: now, createdAtUtc: now } });
      return receipt;
    });
    return NextResponse.json({ id: result.id });
  } catch (e: any) {
    return NextResponse.json({ error: 'databaseError', details: String(e?.message ?? e).slice(0, 500) }, { status: 500 });
  }
}
