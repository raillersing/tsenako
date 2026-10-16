'use client';
import { useEffect, useState } from 'react';
import { db } from '@/lib/db';
import { BottomNav } from '@/components/BottomNav';
import { Money } from '@/domain/money';
import { syncNow } from '@/lib/sync';

interface UIProduct { id: string; name: string; salePriceMinor: number; internalCode: string; }

export default function SellPage() {
  const [query, setQuery] = useState('');
  const [products, setProducts] = useState<UIProduct[]>([]);
  const [cart, setCart] = useState<{ product: UIProduct; qty: number }[]>([]);

  useEffect(() => {
    (async () => {
      const all = await db.products.filter((p) => !p.archived).toArray();
      setProducts(all.map((p: any) => ({ id: p.id, name: p.name, salePriceMinor: p.salePriceMinor, internalCode: p.internalCode })).slice(0, 100));
      if (!all.length) {
        // fallback API online
        try {
          const r = await fetch('/api/products?limit=100');
          if (r.ok) setProducts(await r.json());
        } catch {}
      }
    })();
  }, []);

  const filtered = products.filter((p) => p.name.toLowerCase().includes(query.toLowerCase()) || p.internalCode.includes(query));
  const total = cart.reduce((s, l) => s + l.product.salePriceMinor * l.qty, 0);

  async function pay() {
    if (!cart.length) return;
    const operationId = crypto.randomUUID();
    const storeId = (await db.stores.toArray())[0]?.id ?? 'demo-store';
    // 1. File offline-first
    await db.sales.add({ id: crypto.randomUUID(), storeId, operationId, lines: cart, totalMinor: total, saleDate: new Date().toISOString(), _synced: 0 } as any);
    const { enqueueOutbox } = await import('@/lib/db');
    await enqueueOutbox({ id: crypto.randomUUID(), operationId, type: 'sale.create', payload: JSON.stringify({ storeId, lines: cart, totalMinor: total }), storeId, createdAt: new Date().toISOString() });
    // 2. Tentative push immédiat
    await syncNow(storeId);
    // 3. Essai serveur direct (idempotent)
    try {
      await fetch('/api/sales', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ storeId, lines: cart, operationId }) });
    } catch {}
    setCart([]);
    alert(`Vente enregistrée : ${Money.formatMinor(total)}`);
  }

  return (
    <main className="p-4 pb-32 max-w-3xl mx-auto">
      <h1 className="text-xl font-bold">Vendre</h1>
      <div className="flex gap-2 mt-2">
        <input value={query} onChange={(e) => setQuery(e.target.value)} placeholder="Scanner / recherche (douchette clavier)" autoFocus className="border rounded flex-1 p-2" />
        <a href="/stock/scan" className="border rounded p-2">📷 Scan</a>
      </div>
      <div className="grid grid-cols-2 gap-2 mt-3">
        {filtered.map((p) => (
          <button key={p.id} onClick={() => setCart((c) => [...c, { product: p, qty: 1 }])} className="border rounded p-2 text-left">
            <div className="font-bold text-sm">{p.name}</div>
            <div className="text-xs text-gray-500">{p.internalCode} • {Money.formatMinor(p.salePriceMinor)}</div>
          </button>
        ))}
      </div>
      {cart.length > 0 && (
        <div className="fixed bottom-16 left-0 right-0 bg-white border-t p-3 flex justify-between items-center max-w-3xl mx-auto">
          <div>{cart.length} articles • {Money.formatMinor(total)}</div>
          <button onClick={pay} className="bg-primary text-white rounded px-4 py-2">Payer comptant</button>
        </div>
      )}
      <BottomNav />
    </main>
  );
}
