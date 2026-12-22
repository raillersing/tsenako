'use client';
import { useState } from 'react';

export default function OnboardingPage() {
  const [name, setName] = useState('Mon magasin');
  const [pin, setPin] = useState('');
  async function submit() {
    const r = await fetch('/api/auth/signup', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ storeName: name, pin }) });
    const j = await r.json().catch(() => ({}));
    if (r.ok) {
      alert(`Magasin créé : ${j.storeId}`);
      location.href = '/login';
    } else if (j?.error === 'signup_disabled') {
      alert('La création de nouveau magasin est désactivée : un magasin est déjà configuré.');
    } else {
      alert('Création impossible. Vérifie le nom du magasin et le PIN (4 à 12 chiffres).');
    }
  }
  return (
    <main className="p-4 max-w-md mx-auto">
      <h1 className="text-xl font-bold">Onboarding</h1>
      <p className="text-xs text-gray-500">Magasin, MGA, FR, fuseau Indian/Antananarivo, seuils de péremption, comptes et PIN propriétaire.</p>
      <input value={name} onChange={(e) => setName(e.target.value)} className="border rounded p-2 w-full mt-2" />
      <input value={pin} onChange={(e) => setPin(e.target.value)} type="password" inputMode="numeric" placeholder="PIN propriétaire (4 à 12 chiffres)" className="border rounded p-2 w-full mt-2" />
      <button onClick={submit} className="bg-primary text-white rounded p-2 w-full mt-2">Créer magasin</button>
    </main>
  );
}
