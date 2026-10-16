'use client';
import { useState } from 'react';

export default function LoginPage() {
  const [pin, setPin] = useState('');
  async function submit() {
    const r = await fetch('/api/auth/login', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ pin }) });
    alert(r.ok ? 'Connecté' : 'PIN invalide');
    if (r.ok) location.href = '/';
  }
  return (
    <main className="p-4 max-w-sm mx-auto">
      <h1 className="text-xl font-bold">Connexion PIN</h1>
      <input value={pin} onChange={(e) => setPin(e.target.value)} type="password" inputMode="numeric" className="border rounded p-2 w-full mt-2" placeholder="PIN" />
      <button onClick={submit} className="bg-primary text-white rounded p-2 w-full mt-2">Entrer</button>
    </main>
  );
}
