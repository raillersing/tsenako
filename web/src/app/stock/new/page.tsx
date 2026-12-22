'use client';
import { useEffect, useState } from 'react';

export default function NewProductPage() {
  const [name, setName] = useState('');
  const [code, setCode] = useState('');
  const [price, setPrice] = useState('');
  const [barcode, setBarcode] = useState('');

  useEffect(() => {
    setBarcode(new URLSearchParams(window.location.search).get('barcode') ?? '');
  }, []);

  async function save() {
    const r = await fetch('/api/products', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ name, internalCode: code, salePriceMinor: Number(price), barcode: barcode || undefined }),
    });
    alert(r.ok ? 'Produit créé' : 'Erreur : code déjà utilisé ou prix invalide');
    if (r.ok) location.href = '/stock';
  }

  return (
    <main className="p-4 max-w-md mx-auto">
      <h1 className="text-xl font-bold">Nouveau produit</h1>
      <input value={name} onChange={(e) => setName(e.target.value)} placeholder="Nom" className="border rounded p-2 w-full mt-2" />
      <input value={code} onChange={(e) => setCode(e.target.value)} placeholder="Code interne unique" className="border rounded p-2 w-full mt-2" />
      <input value={price} onChange={(e) => setPrice(e.target.value)} placeholder="Prix (Ar)" inputMode="numeric" className="border rounded p-2 w-full mt-2" />
      <input value={barcode} onChange={(e) => setBarcode(e.target.value)} placeholder="Code-barres (optionnel)" className="border rounded p-2 w-full mt-2" />
      <button onClick={save} className="bg-primary text-white rounded p-2 w-full mt-2">Enregistrer</button>
    </main>
  );
}
