'use client';
import { useEffect, useState } from 'react';
import { Money } from '@/domain/money';

export default function ReportPage() {
  const [data, setData] = useState<any>(null);
  const [error, setError] = useState('');

  useEffect(() => {
    fetch('/api/report/profit', { cache: 'no-store' })
      .then(async (r) => {
        if (r.status === 401 || r.status === 403) {
          throw new Error('Connexion propriétaire requise pour consulter le rapport.');
        }
        if (!r.ok) throw new Error('Rapport indisponible.');
        return r.json();
      })
      .then(setData)
      .catch((e: Error) => setError(e.message || 'Hors connexion.'));
  }, []);

  if (error) {
    return (
      <main className="p-4 max-w-3xl mx-auto">
        <h1 className="text-xl font-bold">Rapport marge brute</h1>
        <p role="alert" className="mt-3 rounded bg-red-50 p-3 text-sm text-red-900">{error}</p>
      </main>
    );
  }
  if (!data) return <main className="p-4">Chargement…</main>;
  return (
    <main className="p-4 max-w-3xl mx-auto">
      <h1 className="text-xl font-bold">Rapport marge brute</h1>
      <p className="text-xs text-gray-500">Outil de pilotage interne — non certifié fiscalement.</p>
      <div className="grid grid-cols-3 gap-2 mt-3">
        <div className="border rounded p-2">CA net<br /><b>{Money.formatMinor(data.netRevenue ?? 0)}</b></div>
        <div className="border rounded p-2">COGS<br /><b>{Money.formatMinor(data.cogs ?? 0)}</b></div>
        <div className="border rounded p-2">Marge<br /><b>{data.marginPct ?? 0}%</b> {data.estimated && '(estimée)'}</div>
      </div>
      {typeof data.totalRefunds === 'number' && data.totalRefunds > 0 && (
        <p className="mt-2 text-xs text-gray-600">Retours / annulations déduits : {Money.formatMinor(data.totalRefunds)}</p>
      )}
      <div className="mt-3 flex gap-2">
        <a href="/api/report/profit?format=csv" className="border rounded p-2 text-sm">Export CSV</a>
      </div>
    </main>
  );
}
