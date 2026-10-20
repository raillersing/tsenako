'use client';
import { useEffect, useState } from 'react';
import { db, enqueueOutbox } from '@/lib/db';
import { syncNow } from '@/lib/sync';
import { Money } from '@/domain/money';
import { BottomNav } from '@/components/BottomNav';

interface UIProduct { id: string; name: string; salePriceMinor: number; internalCode: string; }
interface CartLine { product: UIProduct; qty: number; }

export default function SellPage() {
  const [query, setQuery] = useState('');
  const [products, setProducts] = useState<UIProduct[]>([]);
  const [cart, setCart] = useState<CartLine[]>([]);
  const [paid, setPaid] = useState<string | null>(null);

  useEffect(() => {
    (async () => {
      try {
        const r = await fetch('/api/products?limit=60');
        if (r.ok) {
          const list = (await r.json()) as UIProduct[];
          if (list.length) {
            setProducts(list);
            return;
          }
        }
      } catch {}
      const all = await db.products.filter((p) => !p.archived).toArray();
      setProducts(all.map((p: any) => ({ id: p.id, name: p.name, salePriceMinor: p.salePriceMinor, internalCode: p.internalCode })));
    })();
  }, []);

  const filtered = products.filter((p) => p.name.toLowerCase().includes(query.toLowerCase()) || p.internalCode.includes(query));
  const total = cart.reduce((s, l) => s + l.product.salePriceMinor * l.qty, 0);
  const count = cart.reduce((s, l) => s + l.qty, 0);

  async function pay() {
    if (!cart.length) return;
    const operationId = crypto.randomUUID();
    const storeId = 'demo-store';
    const { enqueueOutbox: enq } = await import('@/lib/db');
    await enq({ id: crypto.randomUUID(), operationId, type: 'sale.create', payload: JSON.stringify({ storeId, lines: cart, totalMinor: total, cashAccountId: 'demo-cash' }), storeId, createdAt: new Date().toISOString() });
    try {
      const res = await fetch('/api/sales', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ storeId, lines: cart, operationId, cashAccountId: 'demo-cash' }) });
      const j = await res.json();
      setPaid(j.id ?? operationId);
    } catch {
      setPaid(`OFFLINE-${operationId.slice(0, 8)}`);
    }
    await syncNow(storeId);
    setCart([]);
  }

  return (
    <main className="relative mx-auto min-h-dvh max-w-5xl px-6 safe-main pt-10">
      <header className="flex flex-wrap items-end justify-between gap-4 animate-fade-up">
        <div>
          <p className="mono-label">Caisse — paiement comptant</p>
          <h1 className="display-2 mt-2">Vendre</h1>
        </div>
        <div className="flex w-full items-center gap-2 md:w-auto">
          <input value={query} onChange={(e) => setQuery(e.target.value)} placeholder="Scanner, code ou nom…" autoFocus className="input flex-1 md:w-80" />
          <a href="/stock/scan" className="btn-primary !px-4 !py-2.5 text-xs shrink-0">📷 Scanner</a>
        </div>
      </header>

      <section className="mt-8 grid grid-cols-2 gap-3 md:grid-cols-3 animate-fade-up [animation-delay:120ms]">
        {filtered.map((p) => (
          <button
            key={p.id}
            onClick={() => setCart((c) => {
              const i = c.findIndex((l) => l.product.id === p.id);
              if (i >= 0) return c.map((l, j) => (j === i ? { ...l, qty: l.qty + 1 } : l));
              return [...c, { product: p, qty: 1 }];
            })}
            className="card card-hover p-4 text-left group"
          >
            <div className="font-display text-[15px] font-semibold tracking-tight leading-snug group-hover:text-primary transition-colors">{p.name}</div>
            <div className="mt-2 flex items-center justify-between">
              <span className="chip bg-accent/30 text-primary-dim">{p.internalCode}</span>
              <span className="num text-[13px] font-semibold text-ink-mute">{Money.formatMinor(p.salePriceMinor, 'Ar')}</span>
            </div>
          </button>
        ))}
        {!filtered.length && <p className="col-span-full py-10 text-center text-sm text-ink-faint">Aucun produit — crée le premier depuis Stock.</p>}
      </section>

      {paid && (
        <div className="fixed above-nav left-1/2 z-40 -translate-x-1/2 animate-scale-in rounded-full bg-primary px-5 py-2.5 text-xs font-semibold text-[#eaffd0] shadow-lift">
          Vente {paid.startsWith('OFFLINE') ? 'file ' : 'votre '} le cas, id {paid.slice(0, 12)}…
        </div>
      )}

      {cart.length > 0 && (
        <div className="fixed above-nav left-1/2 z-40 w-[min(46rem,calc(100%-2rem))] -translate-x-1/2 animate-scale-in">
          <div className="glass rounded-2xl p-3">
            <div className="flex items-center justify-between px-1">
              <div>
                <p className="text-[10px] font-bold uppercase tracking-[0.14em] text-ink-faint">Panier — {count} article{count > 1 ? 's' : ''}</p>
                <p className="num mt-0.5 text-xl font-semibold">{Money.formatMinor(total, 'Ar')}</p>
              </div>
              <div className="flex gap-2">
                <button onClick={() => setCart([])} className="btn-ghost !px-4 !py-2 text-xs">Vider</button>
                <button onClick={pay} className="btn-primary !px-5 !py-2 text-xs">Payer →</button>
              </div>
            </div>
            <div className="mt-2 max-h-32 space-y-1 overflow-y-auto px-1">
              {cart.map((l, i) => (
                <div key={i} className="flex items-center justify-between rounded-lg px-2 py-1 text-xs hover:bg-black/[0.03]">
                  <span className="truncate">{l.qty}× {l.product.name}</span>
                  <span className="num font-semibold">{Money.formatMinor(l.product.salePriceMinor * l.qty, 'Ar')}</span>
                </div>
              ))}
            </div>
          </div>
        </div>
      )}
      <BottomNav />
    </main>
  );
}
