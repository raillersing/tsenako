'use client';
import { useEffect, useState } from 'react';
import { db } from '@/lib/db';
import { BottomNav } from '@/components/BottomNav';

export default function StockPage() {
  const [cats, setCats] = useState<any[]>([]);
  const [products, setProducts] = useState<any[]>([]);

  useEffect(() => {
    (async () => {
      setCats(await db.categories.toArray());
      setProducts((await db.products.toArray()).slice(0, 200));
      if (!(await db.products.count())) {
        try {
          const r = await fetch('/api/products?limit=200');
          if (r.ok) setProducts(await r.json());
        } catch {}
      }
    })();
  }, []);

  return (
    <main className="p-4 pb-24 max-w-3xl mx-auto">
      <h1 className="text-xl font-bold">Stock / Catalogue</h1>
      <div className="flex gap-2 mt-2">
        <a href="/receiving" className="border rounded p-2">📥 Réception</a>
        <a href="/inventory" className="border rounded p-2">📋 Inventaire</a>
        <a href="/import-inventory" className="border rounded p-2">📤 Import Excel</a>
        <a href="/stock/new" className="border rounded p-2">＋ Produit</a>
      </div>
      <h2 className="mt-4 font-bold">Catégories ({cats.length})</h2>
      <h2 className="mt-2 font-bold">Produits ({products.length})</h2>
      <ul className="divide-y">
        {products.map((p) => (
          <li key={p.id} className="py-2 text-sm flex justify-between">
            <span>{p.name} <span className="text-gray-500">({p.internalCode})</span></span>
            <span>{p.salePriceMinor} Ar</span>
          </li>
        ))}
      </ul>
      <BottomNav />
    </main>
  );
}
