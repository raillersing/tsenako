'use client';

import { useEffect, useRef, useState } from 'react';
import { BottomNav } from '@/components/BottomNav';

interface ProductRef {
  id: string;
  name: string;
  internalCode: string;
  unit: string;
  quantityScale: number;
}

interface DraftLine {
  productId: string;
  productName: string;
  countedScaled: number;
  displayQty: string;
  unit: string;
  reason: string;
}

export default function InventoryPage() {
  const [products, setProducts] = useState<ProductRef[]>([]);
  const [lines, setLines] = useState<DraftLine[]>([]);
  const [pid, setPid] = useState('');
  const [qty, setQty] = useState('');
  const [reason, setReason] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [message, setMessage] = useState('');
  const pendingOpRef = useRef<string | null>(null);

  useEffect(() => {
    fetch('/api/products?limit=500', { cache: 'no-store' })
      .then(async (r) => {
        if (!r.ok) throw new Error('load_failed');
        const data = await r.json();
        if (Array.isArray(data)) setProducts(data);
      })
      .catch(() => setError('Connecte-toi comme propriétaire pour charger les produits.'));
  }, []);

  function addLine() {
    setError('');
    setMessage('');
    const product = products.find((p) => p.id === pid);
    if (!product) {
      setError('Sélectionne un produit valide.');
      return;
    }
    const parsed = Number(qty.replace(',', '.'));
    if (!Number.isFinite(parsed) || parsed < 0) {
      setError('Saisis une quantité comptée positive ou nulle.');
      return;
    }
    const countedScaled = Math.round(parsed * product.quantityScale);
    if (!Number.isSafeInteger(countedScaled) || countedScaled < 0 || countedScaled > 2147483647) {
      setError('Quantité hors bornes.');
      return;
    }
    pendingOpRef.current = null;
    setLines((prev) => [
      ...prev.filter((l) => l.productId !== product.id),
      {
        productId: product.id,
        productName: product.name,
        countedScaled,
        displayQty: String(parsed),
        unit: product.unit,
        reason: reason.trim(),
      },
    ]);
    setPid('');
    setQty('');
    setReason('');
  }

  async function validate() {
    if (!lines.length || busy) return;
    setBusy(true);
    setError('');
    setMessage('');
    const operationId = pendingOpRef.current ?? crypto.randomUUID();
    pendingOpRef.current = operationId;

    try {
      const res = await fetch('/api/inventory/validate', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          operationId,
          lines: lines.map((l) => ({
            productId: l.productId,
            countedScaled: l.countedScaled,
            ...(l.reason ? { reason: l.reason } : {}),
          })),
        }),
      });
      const data = await res.json().catch(() => ({}));
      if (!res.ok) {
        if (res.status >= 400 && res.status < 500) {
          pendingOpRef.current = null;
        }
        setError(
          data.error === 'negative_adjustment_reason_required'
            ? 'Un motif est obligatoire pour tout écart négatif (casse, vol, péremption).'
            : data.error === 'forbidden' || data.error === 'unauthorized'
              ? 'Connexion propriétaire requise pour valider un inventaire.'
              : 'Validation refusée. Vérifie les lignes et réessaie.'
        );
        return;
      }
      pendingOpRef.current = null;
      setLines([]);
      setMessage(`Inventaire validé (réf. ${String(data.id ?? '').slice(0, 8)}).`);
    } catch {
      setError('Connexion interrompue. Réessaie sans modifier les lignes pour confirmer l’inventaire.');
    } finally {
      setBusy(false);
    }
  }

  return (
    <main className="mx-auto min-h-dvh max-w-2xl px-6 pt-10 safe-main">
      <h1 className="display-2">Inventaire</h1>
      <p className="mt-2 text-xs text-ink-mute">
        Saisis les quantités physiques comptées. Un motif est requis en cas d’écart négatif.
      </p>

      {error && (
        <p role="alert" className="mt-4 rounded-xl bg-red-50 p-3 text-sm text-red-900">
          {error}
        </p>
      )}
      {message && (
        <p role="status" className="mt-4 rounded-xl bg-emerald-50 p-3 text-sm text-emerald-900">
          {message}
        </p>
      )}

      <div className="mt-4 grid gap-2 sm:grid-cols-[1fr_7rem_1fr_auto]">
        <select
          aria-label="Produit"
          value={pid}
          onChange={(e) => setPid(e.target.value)}
          className="input"
        >
          <option value="">Choisir un produit…</option>
          {products.map((p) => (
            <option key={p.id} value={p.id}>
              {p.name} ({p.internalCode})
            </option>
          ))}
        </select>
        <input
          value={qty}
          onChange={(e) => setQty(e.target.value)}
          placeholder="Compté"
          inputMode="decimal"
          className="input"
        />
        <input
          value={reason}
          onChange={(e) => setReason(e.target.value)}
          placeholder="Motif si écart -"
          className="input"
        />
        <button type="button" onClick={addLine} className="btn-ghost !px-4 !py-2">
          ＋
        </button>
      </div>

      <ul className="mt-4 divide-y divide-black/[0.06] rounded-2xl border border-black/[0.06] bg-white">
        {lines.map((l) => (
          <li key={l.productId} className="flex items-center justify-between gap-2 px-4 py-2.5 text-sm">
            <div>
              <span className="font-semibold">{l.productName}</span> : {l.displayQty} {l.unit}
              {l.reason && <span className="ml-2 text-xs text-ink-mute">({l.reason})</span>}
            </div>
            <button
              type="button"
              onClick={() => {
                pendingOpRef.current = null;
                setLines((prev) => prev.filter((item) => item.productId !== l.productId));
              }}
              className="text-xs font-semibold text-red-700"
            >
              Retirer
            </button>
          </li>
        ))}
        {!lines.length && (
          <li className="px-4 py-6 text-center text-xs text-ink-faint">Aucune ligne ajoutée.</li>
        )}
      </ul>

      <button
        type="button"
        disabled={!lines.length || busy}
        onClick={validate}
        className="btn-primary mt-4 w-full disabled:opacity-40"
      >
        {busy ? 'Validation…' : 'Valider inventaire'}
      </button>
      <BottomNav />
    </main>
  );
}
