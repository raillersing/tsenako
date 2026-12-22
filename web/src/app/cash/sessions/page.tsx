'use client';
import { useEffect, useState } from 'react';
export default function CashSessionsPage() {
  const [accounts, setAccounts] = useState<{ id: string; name: string }[]>([]);
  const [accountId, setAccountId] = useState(''); const [counted, setCounted] = useState(''); const [message, setMessage] = useState('');
  useEffect(() => { fetch('/api/cash/accounts').then(async r => { if (!r.ok) throw new Error(); setAccounts(await r.json()); }).catch(() => setMessage('Connecte-toi pour charger les comptes.')); }, []);
  async function action(kind: 'open' | 'close') {
    if (!accountId || (kind === 'close' && (!counted.trim() || !/^\d+$/.test(counted)))) { setMessage('Indique le compte et, pour clôturer, le montant compté entier.'); return; }
    try {
      const r = await fetch(`/api/cash/sessions/${kind}`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ cashAccountId: accountId, ...(kind === 'close' ? { countedBalanceMinor: Number(counted) } : {}) }) });
      const data = await r.json(); setMessage(r.ok ? (kind === 'open' ? 'Session ouverte.' : `Session clôturée. Solde attendu : ${data.expectedBalanceMinor} Ar ; écart : ${data.differenceMinor} Ar.`) : 'Action refusée. Vérifie le compte, la session et ta connexion.');
    } catch { setMessage('Connexion interrompue. Vérifie l’état de la session avant de réessayer.'); }
  }
  return <main className="p-4 max-w-xl mx-auto"><h1 className="text-xl font-bold">Sessions de caisse</h1><select value={accountId} onChange={e => setAccountId(e.target.value)} aria-label="Compte de caisse" className="border rounded p-2 w-full mt-2"><option value="">Choisir un compte</option>{accounts.map(a => <option key={a.id} value={a.id}>{a.name}</option>)}</select><input value={counted} onChange={e => setCounted(e.target.value)} placeholder="Montant compté (Ar)" inputMode="numeric" className="border rounded p-2 w-full mt-2" /><div className="flex gap-2 mt-2"><button onClick={() => action('open')} className="border rounded p-2">Ouvrir</button><button onClick={() => action('close')} className="border rounded p-2">Clôturer</button></div>{message && <p role="status" className="mt-3 text-sm">{message}</p>}</main>;
}
