'use client';
import { useState } from 'react';

export default function InventoryPage() {
  const [lines, setLines] = useState<{ productId: string; counted: number }[]>([]);
  const [pid, setPid] = useState('');
  const [qty, setQty] = useState('');

  return (
    <main className="p-4 max-w-xl mx-auto">
      <h1 className="text-xl font-bold">Inventaire</h1>
      <p className="text-xs text-gray-500">Brouillon → validation crée mouvements d&apos;ajustement motivés.</p>
      <div className="flex gap-2 mt-2">
        <input value={pid} onChange={(e) => setPid(e.target.value)} placeholder="Produit" className="border rounded p-2 flex-1" />
        <input value={qty} onChange={(e) => setQty(e.target.value)} placeholder="Compté" className="border rounded p-2 w-24" />
        <button onClick={() => { setLines((l) => [...l, { productId: pid, counted: Number(qty) }]); setPid(''); setQty(''); }} className="border rounded p-2">＋</button>
      </div>
      <ul className="mt-3 text-sm">
        {lines.map((l, i) => <li key={i} className="border-b py-1">{l.productId} : {l.counted}</li>)}
      </ul>
      <button
        onClick={async () => {
          await fetch('/api/inventory/validate', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ lines }) });
          alert('Inventaire validé.');
          setLines([]);
        }}
        className="bg-primary text-white rounded p-2 w-full mt-3"
      >
        Valider inventaire
      </button>
    </main>
  );
}
