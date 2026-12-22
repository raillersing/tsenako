'use client';
import { useEffect, useState } from 'react';
import { BottomNav } from '@/components/BottomNav';

export default function AlertsPage() {
  const [alerts, setAlerts] = useState<any[]>([]);
  const [error, setError] = useState('');
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    fetch('/api/alerts').then((r) => { if (!r.ok) throw new Error(); return r.json(); }).then(setAlerts).catch(() => setError('Alertes indisponibles. Vérifie ta connexion.')).finally(() => setLoading(false));
  }, []);

  async function ack(a: any, idx: number) {
    try { const result = await fetch('/api/alerts/ack', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(a) }); if (!result.ok) throw new Error(); setAlerts((l) => l.filter((_, j) => j !== idx)); setError(''); } catch { setError('Impossible d’acquitter cette alerte.'); }
  }

  const badge = (a: any) => {
    switch (a.type) {
      case 'expire': return { label: `Expiré · J${a.days}`, cls: 'bg-red-100 text-red-700' };
      case 'peremption': return { label: `J-${a.days}`, cls: 'bg-amber-100 text-amber-800' };
      case 'rupture': return { label: 'Rupture', cls: 'bg-red-100 text-red-700' };
      default: return { label: 'Stock faible', cls: 'bg-amber-100 text-amber-800' };
    }
  };

  return (
    <main className="relative mx-auto min-h-dvh max-w-5xl px-6 safe-main pt-10">
      <header className="animate-fade-up">
        <p className="mono-label">Péremptions · J-3/7/14/30 · ruptures</p>
        <h1 className="display-2 mt-2">Alertes</h1>
      </header>

      <section className="mt-8 space-y-2 animate-fade-up [animation-delay:120ms]">
        {alerts.map((a, i) => {
          const b = badge(a);
          return (
            <div key={`${a.type}-${a.entityId}-${i}`} className="card card-hover flex items-center justify-between px-4 py-3.5">
              <div className="flex items-center gap-3 min-w-0">
                <span className={`chip ${b.cls}`}>{b.label}</span>
                <span className="truncate font-display text-sm font-semibold tracking-tight">{a.productName ?? a.productId ?? a.entityId}</span>
              </div>
              <button onClick={() => ack(a, i)} className="btn-ghost !px-3 !py-1.5 text-[11px] shrink-0 hover:!bg-white">Acquitter</button>
            </div>
          );
        })}
        {error && <p role="alert" className="text-sm text-red-700">{error}</p>}
        {!loading && !error && !alerts.length && (
          <div className="card flex flex-col items-center px-4 py-16">
            <div className="grid h-14 w-14 place-items-center rounded-full bg-accent/30 text-2xl">✓</div>
            <p className="mt-3 font-display text-lg font-semibold">Aucune alerte</p>
            <p className="mt-1 text-xs text-ink-mute">Aucune alerte disponible pour ce magasin.</p>
          </div>
        )}
      </section>
      <BottomNav />
    </main>
  );
}
