import { NextRequest, NextResponse } from 'next/server';
import { prisma } from '@/lib/prisma';
import { randomUUID } from 'crypto';

// Vente atomique serveur : idempotente operationId, allocation FEFO, mouvements, paiement, écriture caisse.
export async function POST(req: NextRequest) {
  try {
    const { storeId, lines, operationId, cashAccountId } = await req.json();
    if (!lines?.length) return NextResponse.json({ error: 'emptyCart' }, { status: 400 });
    const opId = operationId ?? randomUUID();

    const existing = await prisma.sale.findUnique({ where: { operationId: opId } });
    if (existing) return NextResponse.json({ id: existing.id, duplicate: true });

    const now = new Date();
    const saleId = randomUUID();
    const totalMinor = lines.reduce((s: number, l: any) => s + l.product.salePriceMinor * l.qty, 0);

    // FEFO simplifié serveur : lit lots + mouvements
    const productIds: string[] = Array.from(new Set(lines.map((l: any) => String(l.product.id))));
    const batches = await prisma.stockBatch.findMany({ where: { productId: { in: productIds } } });
    const movements = await prisma.stockMovement.findMany({ where: { productId: { in: productIds } } });
    const today = new Date(); today.setHours(0, 0, 0, 0);

    const remaining = new Map<string, number>();
    for (const m of movements) {
      if (!m.batchId) continue;
      remaining.set(m.batchId, (remaining.get(m.batchId) ?? 0) + m.quantitySignedScaled);
    }

    const sale = await prisma.$transaction(async (tx) => {
      const s = await tx.sale.create({
        data: { id: saleId, storeId, documentNumber: `V-${saleId.slice(0, 8).toUpperCase()}`, operationId: opId, totalMinor, netAmountMinor: totalMinor, status: 'final', saleDate: now, createdAtUtc: now },
      });
      for (const l of lines) {
        const qtyScaled = Math.round(Number(l.qty) * 1000);
        // Tri FEFO
        const avail = batches
          .filter((b) => b.productId === l.product.id && (remaining.get(b.id) ?? 0) > 0 && (!b.expiryDate || b.expiryDate >= today))
          .sort((a, b) => {
            if (a.expiryDate && b.expiryDate) return a.expiryDate.getTime() - b.expiryDate.getTime();
            if (a.expiryDate) return -1;
            if (b.expiryDate) return 1;
            return a.receivedDate.getTime() - b.receivedDate.getTime();
          });
        let rest = qtyScaled;
        const allocs: { batchId: string; qty: number; cost: number | null }[] = [];
        for (const b of avail) {
          if (rest <= 0) break;
          const take = Math.min(rest, remaining.get(b.id) ?? 0);
          allocs.push({ batchId: b.id, qty: take, cost: b.unitCostMinor });
          remaining.set(b.id, (remaining.get(b.id) ?? 0) - take);
          rest -= take;
        }
        if (rest > 0) throw new Error('insufficientStock');
        const lineId = randomUUID();
        const unitCost = allocs.length ? Math.round(allocs.reduce((s, a) => s + (a.cost ?? 0) * a.qty, 0) / qtyScaled) : null;
        await tx.saleLine.create({
          data: { id: lineId, saleId: s.id, productId: l.product.id, productNameSnapshot: l.product.name, quantityScaled: qtyScaled, unitPriceMinor: l.product.salePriceMinor, lineTotalMinor: l.product.salePriceMinor * Number(l.qty), unitCostSnapshotMinor: unitCost, createdAtUtc: now },
        });
        for (const a of allocs) {
          await tx.saleBatchAllocation.create({ data: { id: randomUUID(), saleLineId: lineId, batchId: a.batchId, quantityAllocatedScaled: a.qty, unitCostMinor: a.cost, createdAtUtc: now } });
          await tx.stockMovement.create({ data: { id: randomUUID(), storeId, productId: l.product.id, batchId: a.batchId, movementType: 'sale_out', quantitySignedScaled: -a.qty, unitCostMinor: a.cost, operationId: opId, sourceId: lineId, movementDate: now, createdAtUtc: now } });
        }
      }
      // Paiement comptant : premier compte actif si non précisé
      let accountId = cashAccountId;
      if (!accountId) {
        const acc = await tx.cashAccount.findFirst({ where: { storeId } });
        accountId = acc?.id;
      }
      if (accountId) {
        const payId = randomUUID();
        await tx.payment.create({ data: { id: payId, saleId: s.id, cashAccountId: accountId, paymentType: 'cash', amountMinor: totalMinor, paymentDate: now, createdAtUtc: now } });
        await tx.cashLedgerEntry.create({ data: { id: randomUUID(), cashAccountId: accountId, entryType: 'sale_in', amountSignedMinor: totalMinor, sourceType: 'sale', sourceId: s.id, operationId: opId, entryDate: now, createdAtUtc: now } });
      }
      return s;
    });

    return NextResponse.json({ id: sale.id });
  } catch (e: any) {
    const msg = String(e?.message ?? '');
    if (msg.includes('insufficientStock')) return NextResponse.json({ error: 'insufficientStock' }, { status: 409 });
    if (msg.includes('Unique constraint')) return NextResponse.json({ error: 'duplicateOperation' }, { status: 409 });
    return NextResponse.json({ error: 'databaseError', details: msg.slice(0, 500) }, { status: 500 });
  }
}
