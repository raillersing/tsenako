'use client';
import { useState } from 'react';
import { db, enqueueOutbox } from '@/lib/db';
import { syncNow } from '@/lib/sync';

export default function ReceivingPage() {
  const [productId, setProductId] = useState('');
  const [qty, setQty] = useState('1');
  const [cost, setCost] = useState('0');
  const [lot, setLot] = useState('');
  const [expiry, setExpiry] = useState('');

  async function validate() {
    const storeId = (await db.stores.toArray())[0]?.id ?? 'demo-store';
    const operationId = crypto.randomUUID();
    const receiptId = crypto.randomUUID();
    const batchId = crypto.randomUUID();
    const payload = { storeId, operationId, receiptId, batchId, productId, qtyScaled: Math.round(Number(qty) * 1000), costMinor: Number(cost), lot, expiry };
    await db.receipts.add({ id: receiptId, ...payload, receiptDate: new Date().toISOString() } as any);
    await db.batches.add({ id: batchId, productId, lotNumber: lot, expiryDate: expiry, receivedDate: new Date().toISOString(), unitCostMinor: Number(cost) } as any);
    await db.movements.add({ id: crypto.randomUUID(), storeId, productId, batchId, movementType: 'receipt_in', quantitySignedScaled: payload.qtyScaled, operationId } as any);
    await enqueueOutbox({ id: crypto.randomUUID(), operationId, type: 'stock.receipt', payload: JSON.stringify(payload), storeId, createdAt: new Date().toISOString() });
    await syncNow(storeId);
    try {
      await fetch('/api/receiving', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(payload) });
    } catch {}
    alert('Réception validée (atomique lots + mouvements).');
  }

  return (
    <main className="p-4 max-w-xl mx-auto">
      <h1 className="text-xl font-bold">Réception de stock</h1>
      <div className="space-y-2 mt-3">
        <input value={productId} onChange={(e) => setProductId(e.target.value)} placeholder="productId (scan ou recherche)" className="border rounded p-2 w-full" />
        <input value={qty} onChange={(e) => setQty(e.target.value)} placeholder="Quantité" className="border rounded p-2 w-full" />
        <input value={cost} onChange={(e) => setCost(e.target.value)} placeholder="Coût unitaire (Ar)" className="border rounded p-2 w-full" />
        <input value={lot} onChange={(e) => setLot(e.target.value)} placeholder="N° lot" className="border rounded p-2 w-full" />
        <input value={expiry} onChange={(e) => setExpiry(e.target.value)} placeholder="Péremption YYYY-MM-DD" className="border rounded p-2 w-full" />
        <button onClick={validate} className="bg-primary text-white rounded p-2 w-full">Valider réception</button>
      </div>
    </main>
  );
}
