'use client';
import { useEffect, useState } from 'react';
import { db } from '@/lib/db';
import { daysUntilExpiry, todayInZone, toCivilIso } from '@/domain/time';
import { BottomNav } from '@/components/BottomNav';

export default function AlertsPage() {
  const [alerts, setAlerts] = useState<any[]>([]);

  useEffect(() => {
    (async () => {
      try {
        const r = await fetch('/api/alerts');
        if (r.ok) {
          setAlerts(await r.json());
          return;
        }
      } catch {}
      // Fallback local : calcule péremption depuis Dexie
      const batches = await db.batches.toArray();
      const tz = (await db.stores.toArray())[0]?.timezone ?? 'Indian/Antananarivo';
      const today = toCivilIso(todayInZone(tz));
      const list = (batches as any[])
        .map((b) => ({ ...b, days: b.expiryDate ? daysUntilExpiry(b.expiryDate.slice(0, 10), tz) : 999 }))
        .filter((b) => b.days <= 30)
        .map((b) => ({ type: b.days < 0 ? 'expire' : 'peremption', entityId: b.id, days: b.days }));
      setAlerts(list);
    })();
  }, []);

  return (
    <main className="p-4 pb-24 max-w-3xl mx-auto">
      <h1 className="text-xl font-bold">Alertes</h1>
      <p className="text-xs text-gray-500">Expirés, aujourd&apos;hui, 3/7/14/30j + ruptures.</p>
      <ul className="mt-3 space-y-2">
        {alerts.map((a, i) => (
          <li key={i} className="border rounded p-2 text-sm flex justify-between">
            <span>{a.type} — {a.entityId}</span>
            <button
              className="text-xs underline"
              onClick={async () => {
                await fetch('/api/alerts/ack', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(a) });
                setAlerts((l) => l.filter((_, j) => j !== i));
              }}
            >
              Accuser réception
            </button>
          </li>
        ))}
        {!alerts.length && <li className="text-sm text-gray-500">Aucune alerte. 🎉</li>}
      </ul>
      <BottomNav />
    </main>
  );
}
