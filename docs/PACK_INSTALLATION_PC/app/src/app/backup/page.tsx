'use client';
import { useState } from 'react';

export default function BackupPage() {
  const [msg, setMsg] = useState('');
  return (
    <main className="p-4 max-w-xl mx-auto">
      <h1 className="text-xl font-bold">Sauvegarde</h1>
      <p className="text-xs text-gray-500">La sauvegarde restaurable est momentanément indisponible. Le CSV des ventes est un export lisible, pas une sauvegarde.</p>
      <div className="flex gap-2 mt-3">
        <button onClick={async () => { const r = await fetch('/api/backup/export'); const j = await r.json(); setMsg(r.ok ? JSON.stringify(j).slice(0, 300) : 'Sauvegarde indisponible.'); }} className="border rounded p-2">Exporter</button>
        <button onClick={async () => { const r = await fetch('/api/backup/sales-csv'); if (!r.ok) { setMsg('Export indisponible : vérifie ta connexion.'); return; } const t = await r.text(); const blob = new Blob([t], { type: 'text/csv;charset=utf-8' }); const url = URL.createObjectURL(blob); const a = document.createElement('a'); a.href = url; a.download = 'ventes.csv'; a.click(); URL.revokeObjectURL(url); }} className="border rounded p-2">CSV ventes</button>
      </div>
      <pre className="text-xs mt-3 whitespace-pre-wrap">{msg}</pre>
    </main>
  );
}
