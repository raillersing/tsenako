'use client';
import { useState } from 'react';

export default function OnboardingPage() {
  const [name, setName] = useState('Mon magasin');
  const [pin, setPin] = useState('');
  async function submit() {
    const r = await fetch('/api/auth/signup', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ storeName: name, pin }) });
    const j = await r.json();
    alert(r.ok ? `Magasin créé : ${j.storeId}` : `Erreur : ${JSON.stringify(j)}`);
    if (r.ok) location.href = '/';
  }
  return (
    <main className="p-4 max-w-md mx-auto">
      <h1 className="text-xl font-bold">Onboarding</h1>
      <p className="text-xs text-gray-500">Magasin, MGA, FR, fuseau Indian/Antananarivo, seuils [3,7,14,30], comptes, PIN proprio.</p>
      <input value={name} onChange={(e) => setName(e.target.value)} className="border rounded p-2 w-full mt-2" />
      <input value={pin} onChange={(e) => setPin(e.target.value)} placeholder="PIN proprio (optionnel)" className="border rounded p-2 w-full mt-2" />
      <button onClick={submit} className="bg-primary text-white rounded p-2 w-full mt-2">Créer magasin</button>
    </main>
  );
}
