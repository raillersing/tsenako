'use client';
import { useState } from 'react';

export default function ImportPage() {
  const [rows, setRows] = useState<any[]>([]);
  async function onFile(f: File) {
    const XLSX = await import('xlsx');
    const buf = await f.arrayBuffer();
    const wb = XLSX.read(buf);
    const ws = wb.Sheets[wb.SheetNames[0]];
    setRows(XLSX.utils.sheet_to_json(ws).slice(0, 50));
  }
  return (
    <main className="p-4 max-w-3xl mx-auto">
      <h1 className="text-xl font-bold">Importer inventaire (Excel)</h1>
      <input type="file" accept=".xlsx" onChange={(e) => e.target.files?.[0] && onFile(e.target.files[0])} className="mt-2" />
      <table className="text-xs mt-3 w-full border">
        <tbody>
          {rows.map((r, i) => <tr key={i} className="border-b"><td className="p-1">{JSON.stringify(r).slice(0, 120)}</td></tr>)}
        </tbody>
      </table>
      <button onClick={async () => { await fetch('/api/import/inventory', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ rows }) }); alert('Import lancé.'); }} className="bg-primary text-white rounded p-2 mt-3">Importer {rows.length} lignes</button>
    </main>
  );
}
