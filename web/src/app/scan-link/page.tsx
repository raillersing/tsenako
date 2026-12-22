'use client';
import { useEffect, useRef, useState } from 'react';
import { QRCodeSVG } from 'qrcode.react';
import { BottomNav } from '@/components/BottomNav';

type Event = { id: string; sequence: number; barcode: string; productName: string | null; lookupStatus: string; receivedAt: string };
type Status = { deviceName: string | null; verificationCode: string | null; approved: boolean; revoked: boolean; expiresAt: string; events: Event[] };
async function call(body: object) {
  const r = await fetch('/api/phone-scan', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body), cache: 'no-store' });
  const data = await r.json();
  if (!r.ok) throw new Error(data.error || 'service_unavailable');
  return data;
}
export default function ScanLinkPage() {
  const [id, setId] = useState('');
  const [url, setUrl] = useState('');
  const [status, setStatus] = useState<Status | null>(null);
  const [message, setMessage] = useState('');
  const [busy, setBusy] = useState(false);
  const cursor = useRef(0);
  const polling = useRef(false);
  useEffect(() => { setId(sessionStorage.getItem('phone_scan_session') ?? ''); }, []);
  useEffect(() => {
    if (!id) return;
    let active = true;
    cursor.current = 0;
    const poll = async () => {
      if (polling.current) return;
      polling.current = true;
      try {
        let more = true;
        let pages = 0;
        while (active && more && pages < 10) {
          const value = await call({ action: 'status', id, after: cursor.current });
          if (!active) return;
          cursor.current = value.cursor;
          setStatus(previous => ({ ...value, events: [...value.events.reverse(), ...(previous?.events ?? [])].slice(0, 500) }));
          setMessage(''); more = value.hasMore; pages++;
        }
      } catch { if (active) setMessage('Connexion indisponible. Les informations affichées peuvent être anciennes.'); }
      finally { polling.current = false; }
    };
    void poll(); const timer = setInterval(poll, 3000);
    return () => { active = false; clearInterval(timer); };
  }, [id]);
  async function create() {
    setBusy(true); setMessage('');
    try {
      const result = await call({ action: 'create' });
      sessionStorage.setItem('phone_scan_session', result.id); setId(result.id); setStatus(null);
      const origin = result.phoneOrigin as string;
      setUrl(`${origin}/phone-scan#${result.token}`);
    } catch { setMessage('Connexion propriétaire ou configuration sécurisée requise.'); }
    finally { setBusy(false); }
  }
  async function update(action: 'approve' | 'revoke') {
    try { await call({ action, id, code: status?.verificationCode }); setMessage(action === 'approve' ? 'Téléphone autorisé.' : 'Liaison terminée.'); if (action === 'revoke') { sessionStorage.removeItem('phone_scan_session'); setId(''); setUrl(''); setStatus(null); } }
    catch { setMessage('Action impossible. La session a peut-être expiré.'); }
  }
  return <main className="mx-auto min-h-dvh max-w-4xl px-6 pt-10 safe-main">
    <header className="flex flex-wrap items-end justify-between gap-4">
      <div>
        <p className="mono-label">Téléphone &amp; ordinateur</p>
        <h1 className="display-2 mt-2">Relier un scanner</h1>
      </div>
      <a href="/sell" className="btn-ghost !px-4 !py-2 text-xs focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-primary focus-visible:ring-offset-2">← Retour à la caisse</a>
    </header>
    <p className="mt-3 max-w-2xl text-sm leading-relaxed text-ink-mute">Scanne les produits avec ton téléphone et consulte les résultats ici. Une nouvelle liaison remplace la liaison précédente de ce compte. Chaque scan identifie un produit sans modifier le stock ni enregistrer de vente.</p>
    <div role="status" className="mt-4 text-sm text-amber-800">{message}</div>
    {!id ? <button disabled={busy} onClick={create} className="btn-primary mt-5">{busy ? 'Préparation…' : 'Associer un téléphone'}</button> : <div className="mt-6 grid gap-4 md:grid-cols-2">
      <section className="card p-6"><h2 className="font-display text-xl font-semibold">1. Ouvre le scanner</h2>
        {!status?.deviceName && url && <><p className="mt-2 text-sm text-ink-mute">Scanne ce QR code avec ton téléphone. Il expire après deux minutes et ne peut être utilisé qu’une fois.</p><div className="mt-5 inline-block rounded-xl bg-white p-3"><QRCodeSVG value={url} size={180} /></div></>}
        {!status?.deviceName && !url && <p className="mt-3 text-sm text-ink-mute">Le QR code n’est plus disponible après un rechargement. Termine la liaison et crée-en une nouvelle.</p>}
        {status?.deviceName && <><p className="mt-3 text-sm">Téléphone : <strong>{status.deviceName}</strong></p>{!status.approved && <><p className="mt-3 text-sm">Vérifie que le même code apparaît sur le téléphone :</p><p className="num mt-2 text-3xl font-bold tracking-widest">{status.verificationCode}</p><button onClick={() => update('approve')} className="btn-primary mt-4">Les codes correspondent</button></>}{status.approved && <p className="mt-3 text-sm text-primary">Téléphone autorisé.</p>}</>}
        <button onClick={() => update('revoke')} className="btn-ghost mt-5">Terminer la liaison</button>
      </section>
      <section className="card p-6"><h2 className="font-display text-xl font-semibold">2. Suis les lectures</h2><p className="mt-2 text-xs text-ink-mute">Actualisation toutes les 3 secondes. Les 500 dernières lectures sont affichées sur cette page.</p><div aria-live="polite" className="mt-4 space-y-2">{!status?.events.length && <p className="text-sm text-ink-faint">Aucun scan reçu.</p>}{status?.events.map(e => <div key={e.id} className="rounded-xl bg-paper px-4 py-3"><p className="text-sm font-semibold">{e.lookupStatus === 'ambiguous' ? 'Code associé à plusieurs produits' : e.productName ?? 'Produit inconnu'}</p><p className="num mt-1 text-xs text-ink-mute">{e.barcode}</p></div>)}</div></section>
    </div>}
    <BottomNav />
  </main>;
}
