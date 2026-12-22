'use client';
import { useEffect, useState } from 'react';
export default function LoginPage() {
  const [pin, setPin] = useState(''); const [stores, setStores] = useState<{ id: string; name: string }[]>([]); const [storeId, setStoreId] = useState(''); const [error, setError] = useState('');
  useEffect(() => { fetch('/api/auth/login').then(async r => { if (!r.ok) throw new Error(); const list = await r.json(); setStores(list); if (list.length === 1) setStoreId(list[0].id); }).catch(() => setError('Impossible de charger les magasins.')); }, []);
  async function submit() {
    if (!storeId) { setError('Choisis un magasin.'); return; }
    try { const r = await fetch('/api/auth/login', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ pin, storeId }) }); if (r.ok) { const data = await r.json().catch(() => ({})); location.href = data?.role === 'cashier' ? '/sell' : '/'; } else setError(r.status === 429 ? 'Trop de tentatives. Réessaie dans cinq minutes.' : 'Connexion impossible. Vérifie le magasin et le PIN.'); }
    catch { setError('Connexion au serveur indisponible.'); }
  }
  return <main className="p-4 max-w-sm mx-auto"><h1 className="text-xl font-bold">Connexion</h1>
    <label className="block mt-3 text-sm" htmlFor="store">Magasin</label><select id="store" value={storeId} onChange={e => setStoreId(e.target.value)} className="border rounded p-2 w-full"><option value="">Choisir un magasin</option>{stores.map(s => <option value={s.id} key={s.id}>{s.name}</option>)}</select>
    <label className="block mt-3 text-sm" htmlFor="pin">PIN propriétaire</label><input id="pin" value={pin} onChange={e => setPin(e.target.value)} type="password" inputMode="numeric" className="border rounded p-2 w-full" />
    {error && <p role="alert" className="mt-3 text-sm text-red-700">{error}</p>}<button onClick={submit} className="bg-primary text-white rounded p-2 w-full mt-3">Entrer</button>
    <p className="mt-3 text-sm"><a className="underline" href="/onboarding">Créer un magasin</a></p>
  </main>;
}
