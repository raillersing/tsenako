'use client';
import { useState } from 'react';
export function LogoutButton() {
  const [error, setError] = useState('');
  async function logout() {
    try { const r = await fetch('/api/auth/logout', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}' }); if (!r.ok) throw new Error(); location.href = '/login'; }
    catch { setError('Déconnexion impossible. Vérifie la connexion au serveur.'); }
  }
  return <div><button className="btn-ghost" onClick={logout}>Se déconnecter</button>{error && <p role="alert" className="mt-2 text-sm text-red-700">{error}</p>}</div>;
}
