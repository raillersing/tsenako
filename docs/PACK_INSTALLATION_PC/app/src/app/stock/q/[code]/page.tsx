'use client';
import { useEffect, useState } from 'react';
import { useParams } from 'next/navigation';
import { BottomNav } from '@/components/BottomNav';
import { Money } from '@/domain/money';

interface Product {
  id: string;
  name: string;
  internalCode: string;
  unit: string;
  quantityScale: number;
  salePriceMinor: number;
  minStockScaled: number;
  trackExpiry: boolean;
  archived: boolean;
}

interface StockRow { batchId: string; expiryDate: string | null; availableScaled: number; unitCostMinor: number; }

export default function ProductSheetPage() {
  const params = useParams<{ code: string }>();
  const code = decodeURIComponent(String(params.code ?? ''));
  const [p, setP] = useState<Product | null>(null);
  const [stock, setStock] = useState<StockRow[] | null>(null);

  useEffect(() => {
    (async () => {
      const r = await fetch(`/api/products?q=${encodeURIComponent(code)}&limit=1`);
      if (r.ok) {
        const list = await r.json();
        if (Array.isArray(list) && list[0]) {
          setP(list[0]);
          const s = await fetch(`/api/stock/available?productId=${list[0].id}`);
          if (s.ok) setStock(await s.json());
        }
      }
    })();
  }, [code]);

  return (
    <main className="relative mx-auto min-h-dvh max-w-3xl px-6 safe-main pt-10">
      <header className="flex items-end justify-between gap-4 animate-fade-up">
        <div>
          <p className="mono-label">Fiche produit · {code}</p>
          <h1 className="display-2 mt-2">{p?.name ?? '…'}</h1>
        </div>
        <a href="/stock/scan" className="btn-ghost !px-4 !py-2 text-xs">← Scanner</a>
      </header>

      {!p && <div className="card mt-8 px-6 py-16 text-center text-sm text-ink-faint animate-fade-up">Produit non trouvé pour « {code} ».</div>}

      {p && (
        <>
          <section className="mt-8 grid grid-cols-2 gap-3 animate-fade-up [animation-delay:100ms]">
            <div className="card bg-primary p-5 text-[#eaffd0]">
              <p className="text-[11px] font-semibold uppercase tracking-[0.14em] text-[#a8d63e]">Prix de vente</p>
              <p className="num mt-3 text-3xl font-semibold">{Money.formatMinor(p.salePriceMinor, 'Ar')}</p>
              <p className="mt-2 text-xs text-white/60">unité : {p.unit} · échelle {p.quantityScale}</p>
            </div>
            <div className="card p-5">
              <p className="text-[11px] font-semibold uppercase tracking-[0.14em] text-ink-faint">Disponible (FEFO)</p>
              <p className="num mt-3 text-3xl font-semibold">
                {stock ? (stock.reduce((a, b) => a + b.availableScaled, 0) / p.quantityScale).toFixed(p.quantityScale > 1 ? 2 : 0) : '—'}
              </p>
              <p className="mt-2 text-xs text-ink-faint">{p.trackExpiry ? 'péremption suivie' : 'suivi péremption désactivé'}</p>
            </div>
          </section>

          {stock && stock.length > 0 && (
            <section className="mt-8 animate-fade-up [animation-delay:180ms]">
              <p className="mono-label">Lots disponibles</p>
              <div className="mt-3 overflow-hidden rounded-2xl border border-black/[0.05] bg-white shadow-soft">
                {stock.map((b) => (
                  <div key={b.batchId} className="flex items-center justify-between border-b border-black/[0.04] px-4 py-3 last:border-0 text-xs">
                    <span className="num">{b.expiryDate ? `exp. ${b.expiryDate.slice(0, 10)}` : 'sans expiration'}</span>
                    <span className="num font-semibold">{b.availableScaled / p.quantityScale} {p.unit}</span>
                  </div>
                ))}
              </div>
            </section>
          )}

          <div className="mt-8 flex gap-2 animate-fade-up [animation-delay:240ms]">
            <a href={`/sell?q=${p.internalCode}`} className="btn-primary text-xs">Mettre au panier →</a>
            <a href={`/receiving?productId=${p.id}`} className="btn-ghost text-xs">Réceptionner</a>
          </div>
        </>
      )}
      <BottomNav />
    </main>
  );
}
