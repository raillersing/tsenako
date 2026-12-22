'use client';
import { useEffect, useState } from 'react';

type Product = { id: string; name: string; internalCode: string; quantityScale: number };
type Pending = { operationId: string; productId: string; qtyScaled: number; costMinor: number; lot: string; expiry: string; storeId?: string };
const storageKeyForStore = (storeId: string | null) => storeId ? `tsenako_pending_receipt_v1:${storeId}` : 'tsenako_pending_receipt';
export default function ReceivingPage() {
  const [storeId, setStoreId] = useState<string | null>(null);
  const [products, setProducts] = useState<Product[]>([]);
  const [productId, setProductId] = useState(''); const [qty, setQty] = useState('1'); const [cost, setCost] = useState('0');
  const [lot, setLot] = useState(''); const [expiry, setExpiry] = useState('');
  const [pending, setPending] = useState<Pending | null>(null); const [busy, setBusy] = useState(false); const [message, setMessage] = useState('');
  useEffect(() => {
    fetch('/api/receiving', { cache: 'no-store' })
      .then(async r => {
        if (!r.ok) throw new Error();
        const list = await r.json();
        setProducts(list);
        const inferredStore = typeof list?.[0]?.storeId === 'string' ? list[0].storeId : null;
        setStoreId(inferredStore);
        try {
          const key = storageKeyForStore(inferredStore);
          const saved = JSON.parse(localStorage.getItem(key) ?? 'null');
          if (saved?.operationId && (!inferredStore || !saved.storeId || saved.storeId === inferredStore)) {
            setPending(saved);
            setMessage('Une réception attend sa confirmation. Réessaie sans modifier son contenu.');
          }
        } catch { setMessage('Impossible de lire la réception en attente sur cet appareil.'); }
      })
      .catch(() => setMessage('Connecte-toi comme propriétaire pour charger les produits.'));
  }, []);
  async function validate() {
    if (busy) return;
    const product = products.find(p => p.id === productId);
    const quantity = Number(qty); const price = Number(cost);
    if (!pending && (!product || !Number.isSafeInteger(quantity) || quantity <= 0 || !Number.isSafeInteger(price) || price < 0 || !Number.isSafeInteger(quantity * product.quantityScale))) { setMessage('Choisis un produit et saisis une quantité entière positive et un coût entier valide.'); return; }
    const payload = pending ?? { operationId: crypto.randomUUID(), productId, qtyScaled: quantity * product!.quantityScale, costMinor: price, lot, expiry, ...(storeId ? { storeId } : {}) };
    const key = storageKeyForStore(storeId);
    try { localStorage.setItem(key, JSON.stringify(payload)); } catch { setMessage('Impossible de conserver la référence. Libère de l’espace et réessaie.'); return; }
    setBusy(true); setMessage('');
    try {
      const res = await fetch('/api/receiving', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(payload) });
      const body = await res.json();
      if (!res.ok || !body.id) {
        if (res.status >= 400 && res.status < 500 && !pending) { localStorage.removeItem(key); setMessage('Réception refusée. Vérifie le produit, les champs et ta connexion propriétaire.'); }
        else { setPending(payload); setMessage('Résultat non confirmé. Réessaie sans modifier la réception.'); }
        return;
      }
      localStorage.removeItem(key); setPending(null); setMessage('Réception enregistrée sur le serveur.');
    } catch { setPending(payload); setMessage('Connexion interrompue. Réessaie pour vérifier cette réception.'); }
    finally { setBusy(false); }
  }
  return <main className="p-4 max-w-xl mx-auto"><h1 className="text-xl font-bold">Réception de stock</h1>
    <p className="text-sm text-gray-600 mt-2">Connexion nécessaire. Les réceptions locales précédemment mises en attente sont conservées séparément et ne sont pas synchronisées ici.</p>
    {message && <p role="status" className="mt-3 rounded bg-amber-100 p-3 text-sm">{message}</p>}
    {pending && <p className="mt-3 text-sm">Référence en attente : {pending.operationId.slice(0, 8)} · quantité enregistrée : {pending.qtyScaled} unités mises à l’échelle.</p>}
    <fieldset disabled={busy || !!pending} className="space-y-2 mt-3">
      <select aria-label="Produit" value={productId} onChange={e => setProductId(e.target.value)} className="border rounded p-2 w-full"><option value="">Choisir un produit</option>{products.map(p => <option key={p.id} value={p.id}>{p.name} ({p.internalCode})</option>)}</select>
      <input value={qty} onChange={e => setQty(e.target.value)} placeholder="Quantité entière" inputMode="numeric" className="border rounded p-2 w-full" />
      <input value={cost} onChange={e => setCost(e.target.value)} placeholder="Coût unitaire (Ar)" inputMode="numeric" className="border rounded p-2 w-full" />
      <input value={lot} onChange={e => setLot(e.target.value)} placeholder="N° lot" className="border rounded p-2 w-full" />
      <input value={expiry} onChange={e => setExpiry(e.target.value)} placeholder="Péremption AAAA-MM-JJ" className="border rounded p-2 w-full" />
    </fieldset><button disabled={busy} onClick={validate} className="bg-primary text-white rounded p-2 w-full mt-3">{busy ? 'En cours…' : pending ? 'Vérifier la réception' : 'Valider la réception'}</button>
  </main>;
}
