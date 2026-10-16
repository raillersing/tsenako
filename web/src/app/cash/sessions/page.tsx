'use client';
import { useState } from 'react';

export default function CashSessionsPage() {
  const [accountId, setAccountId] = useState('');
  return (
    <main className="p-4 max-w-xl mx-auto">
      <h1 className="text-xl font-bold">Sessions de caisse</h1>
      <input value={accountId} onChange={(e) => setAccountId(e.target.value)} placeholder="cashAccountId" className="border rounded p-2 w-full mt-2" />
      <div className="flex gap-2 mt-2">
        <button onClick={() => fetch('/api/cash/sessions/open', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ cashAccountId: accountId }) })} className="border rounded p-2">Ouvrir</button>
        <button onClick={() => fetch('/api/cash/sessions/close', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ cashAccountId: accountId }) })} className="border rounded p-2">Clôturer</button>
      </div>
    </main>
  );
}
