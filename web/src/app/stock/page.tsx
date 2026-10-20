'use client';
import { useEffect, useState } from 'react';
import { BottomNav } from '@/components/BottomNav';

export default function StockPage() {
  const [cats, setCats] = useState<any[]>([]);
  const [products, setProducts] = useState<any[]>([]);
  const [q, setQ] = useState('');

  useEffect(() => {
    (async () => {
      try {
        const [rp, rc] = await Promise.all([fetch('/api/products?limit=200'), fetch('/api/alerts')]);
        if (rp.ok) setProducts(await rp.json());
        if (rc.ok) setCats((await rc.json()).filter((x: any) => x.type === 'stock'));
      } catch {}
      if (!(await dbCount())) {
        const local = await localProducts();
        if (local.length) setProducts(local);
      }
    })();
  }, []);

  async function dbCount() {
    try {
      const { db } = await import('@/lib/db');
      return await db.products.count();
    } catch { return 0; }
  }
  async function localProducts() {
    const { db } = await import('@/lib/db');
    return await db.products.toArray();
  }

  const filtered = products.filter((p) => p.name?.toLowerCase().includes(q.toLowerCase()) || p.internalCode?.includes(q));

  return (
    <main className="relative mx-auto min-h-dvh max-w-5xl px-6 safe-main pt-10">
      <header className="flex flex-wrap items-end justify-between gap-4 animate-fade-up">
        <div>
          <p className="mono-label">Catalogue &amp; stock</p>
          <h1 className="display-2 mt-2">Stock</h1>
        </div>
        <input value={q} onChange={(e) => setQ(e.target.value)} placeholder="Filtrer…" className="input md:w-80" />
      </header>

      <div className="mt-6 flex flex-wrap gap-2 animate-fade-up [animation-delay:100ms]">
        <a href="/stock/new" className="btn-primary !px-4 !py-2 text-xs">＋ Produit</a>
        <a href="/receiving" className="btn-ghost !px-4 !py-2 text-xs">Réception</a>
        <a href="/inventory" className="btn-ghost !px-4 !py-2 text-xs">Inventaire</a>
        <a href="/import-inventory" className="btn-ghost !px-4 !py-2 text-xs">Import Excel</a>
        <a href="/stock/scan" className="btn-ghost !px-4 !py-2 text-xs">Scanner</a>
      </div>

      <section className="mt-8 animate-fade-up [animation-delay:180ms]">
        <p className="mono-label">{filtered.length} produit{filtered.length > 1 ? 's' : ''}</p>
        <div className="mt-3 overflow-hidden rounded-2xl border border-black/[0.05] bg-white shadow-soft">
          {filtered.map((p) => (
            <div key={p.id} className="flex items-center justify-between border-b border-black/[0.04] px-4 py-3 last:border-0 transition-colors duration-200 hover:bg-accent/10">
              <div className="min-w-0">
                <span className="font-display text-sm font-semibold tracking-tight">{p.name}</span>
                <span className="ml-2 hidden text-xs text-ink-faint md:inline">({p.internalCode})</span>
              </div>
              <span className="num text-sm font-semibold text-ink-mute">{p.salePriceMinor} Ar</span>
            </div>
          ))}
          {!filtered.length && <div className="px-4 py-10 text-center text-sm text-ink-faint">Catalogue vide.</div>}
        </div>
      </section>
      <BottomNav />
    </main>
  );
}
