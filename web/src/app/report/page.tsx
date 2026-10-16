'use client';
import { useEffect, useState } from 'react';
import { Money } from '@/domain/money';

export default function ReportPage() {
  const [data, setData] = useState<any>(null);
  useEffect(() => {
    fetch('/api/report/profit').then((r) => r.json()).then(setData).catch(() => setData({ error: 'offline' }));
  }, []);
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
      <div className="mt-3 flex gap-2">
        <a href="/api/report/profit?format=csv" className="border rounded p-2 text-sm">Export CSV</a>
        <a href="/api/report/profit?format=pdf" className="border rounded p-2 text-sm">Export PDF</a>
      </div>
    </main>
  );
}
