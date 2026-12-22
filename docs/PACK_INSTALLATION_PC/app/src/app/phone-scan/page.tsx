'use client';
import { useEffect, useRef, useState } from 'react';
import { drainPhoneScans, phoneScanQueue, type PendingPhoneScan } from '@/lib/phone-scan-queue';
import { normalizeBarcode } from '@/domain/barcode';

type Event = { id: string; barcode: string; productName: string | null; lookupStatus: string };
class ApiError extends Error { constructor(public status: number, message: string) { super(message); } }
async function call(body: object) {
  const res = await fetch('/api/phone-scan', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body), cache: 'no-store' });
  const data = await res.json(); if (!res.ok) throw new ApiError(res.status, data.error || 'service_unavailable'); return data;
}
export default function PhoneScanPage() {
  const [state, setState] = useState<'connecting' | 'waiting' | 'ready' | 'error'>('connecting');
  const [message, setMessage] = useState(''); const [verification, setVerification] = useState(''); const [store, setStore] = useState('');
  const [pending, setPending] = useState<PendingPhoneScan[]>([]); const [sessionId, setSessionId] = useState('');
  const flushing = useRef(false); const [online, setOnline] = useState(true); const [otherPending, setOtherPending] = useState<PendingPhoneScan[]>([]);
  const [manual, setManual] = useState(''); const [events, setEvents] = useState<Event[]>([]); const [scanning, setScanning] = useState(false);
  const video = useRef<HTMLVideoElement>(null); const controls = useRef<{ stop: () => void } | null>(null); const last = useRef({ code: '', at: 0 });
  useEffect(() => {
    let live = true;
    // Deferring the exchange avoids consuming the single-use token during React's development remount.
    const timer = setTimeout(() => {
      const token = window.location.hash.slice(1); window.history.replaceState(null, '', window.location.pathname);
      if (!token) {
        call({ action: 'device_status' }).then(x => { if (live) { setStore(x.storeName); setVerification(x.verificationCode); setSessionId(x.sessionId); setState(x.approved ? 'ready' : 'waiting'); } }).catch(() => { if (live) { setState('error'); setMessage('Session indisponible. Demande un nouveau QR code sur le PC.'); } });
        return;
      }
      call({ action: 'claim', token, name: 'Téléphone' }).then(x => { if (live) { setStore(x.storeName); setVerification(x.verificationCode); setState('waiting'); } }).catch(() => { if (live) { setState('error'); setMessage('Association impossible ou expirée. Demande un nouveau QR code.'); } });
    }, 0);
    return () => { live = false; clearTimeout(timer); controls.current?.stop(); };
  }, []);
  useEffect(() => {
    if (state !== 'waiting' && state !== 'ready') return;
    const timer = setInterval(() => call({ action: 'device_status' }).then(x => { setOnline(true); if (x.sessionId) setSessionId(x.sessionId); if (x.approved) setState('ready'); }).catch((e) => { setOnline(false); if (e instanceof ApiError && e.status === 401) { controls.current?.stop(); controls.current = null; setScanning(false); setState('error'); setMessage('La session a expiré ou a été révoquée. Les scans non transmis restent sur cet appareil.'); } }), 3000);
    return () => clearInterval(timer);
  }, [state]);
  async function refreshPending(currentSession: string) {
    const all = await phoneScanQueue.pending.orderBy('createdAt').toArray();
    const current = all.filter(item => item.sessionId === currentSession);
    setPending(current);
    setOtherPending(all.filter(item => item.sessionId !== currentSession));
    return current;
  }
  useEffect(() => { void refreshPending(sessionId).catch(() => setMessage('Impossible de lire les scans enregistrés sur ce téléphone.')); }, [sessionId]);
  async function flush(currentSession: string) {
    if (!currentSession || flushing.current) return;
    flushing.current = true;
    try {
      await drainPhoneScans(currentSession, async scan => {
        const data = await call({ action: 'scan', id: scan.id, barcode: scan.barcode });
        return data.event as Event;
      }, event => setEvents(prev => [event, ...prev.filter(e => e.id !== event.id)].slice(0, 25)));
      await refreshPending(currentSession);
      setOnline(true); setMessage('');
    } catch {
      await refreshPending(currentSession).catch(() => {});
      setOnline(false); setMessage('Scans conservés sur cet appareil ; la transmission reprendra lorsque la liaison sera disponible.');
    } finally { flushing.current = false; }
  }
  useEffect(() => {
    if (state !== 'ready' || !sessionId) return;
    void flush(sessionId);
    const retry = () => void flush(sessionId);
    window.addEventListener('online', retry);
    const timer = setInterval(retry, 5000);
    return () => { window.removeEventListener('online', retry); clearInterval(timer); };
  }, [state, sessionId]);
  async function submit(raw: string) {
    const barcode = normalizeBarcode(raw); if (!barcode || !sessionId) return;
    if (barcode.length > 128) { setMessage('Code-barres trop long.'); return; }
    const now = Date.now(); if (last.current.code === barcode && now - last.current.at < 2500) return; last.current = { code: barcode, at: now };
    const scan = { id: crypto.randomUUID(), sessionId, barcode, createdAt: now };
    try {
      await phoneScanQueue.pending.add(scan);
      await refreshPending(sessionId);
      void flush(sessionId);
    } catch { setMessage('Impossible de conserver ce scan sur le téléphone. Libère de l’espace et réessaie.'); }
  }
  async function start() {
    try {
      if (!window.isSecureContext || !navigator.mediaDevices?.getUserMedia) throw new Error('https');
      const { BrowserMultiFormatReader } = await import('@zxing/browser');
      const reader = new BrowserMultiFormatReader();
      controls.current = await reader.decodeFromConstraints({ video: { facingMode: { ideal: 'environment' } }, audio: false }, video.current ?? undefined, result => { if (result) void submit(result.getText()); });
      setScanning(true); setMessage('');
    } catch { setMessage('Caméra indisponible. Vérifie l’accès HTTPS et l’autorisation caméra, ou saisis le code.'); }
  }
  function stop() { controls.current?.stop(); controls.current = null; setScanning(false); }
  return <main className="mx-auto min-h-dvh max-w-xl px-5 pb-12 pt-10"><p className="mono-label">Tsenako · scanner</p><h1 className="display-2 mt-2">Scanner un produit</h1>
    <p role="status" className="mt-4 text-sm text-amber-800">{message}</p>
    {otherPending.length > 0 && <div className="mt-3 rounded-xl bg-amber-100 p-4 text-sm text-amber-900">{otherPending.length} scan(s) d’une autre session restent sur ce téléphone et ne seront pas transmis automatiquement. Note ces codes avant de quitter :<ul className="mt-2">{otherPending.map(item => <li key={item.id}>{item.barcode}</li>)}</ul></div>}
    {state === 'error' && pending.length > 0 && <div className="mt-3 rounded-xl bg-amber-100 p-4 text-sm text-amber-900">Scans non transmis :<ul>{pending.map(item => <li key={item.id}>{item.barcode}</li>)}</ul></div>}
    {state === 'connecting' && <p className="mt-6 text-sm">Association en cours…</p>}
    {state === 'waiting' && <section className="card mt-6 p-6"><p className="text-sm">Magasin : <strong>{store}</strong></p><p className="mt-3 text-sm">Vérifie que ce code apparaît sur le PC, puis confirme sur le PC.</p><p className="num mt-3 text-3xl font-bold tracking-widest">{verification}</p><p className="mt-4 text-xs text-ink-mute">En attente de confirmation…</p></section>}
    {state === 'ready' && <><p className="mt-4 text-sm text-primary">{online ? 'Téléphone associé. Les scans confirmés apparaissent sur le PC.' : 'Liaison interrompue. Les scans restent en attente sur ce téléphone.'}</p><div className="mt-5 overflow-hidden rounded-3xl bg-[#082417]"><video ref={video} playsInline muted className="h-64 w-full object-cover" /></div><button onClick={scanning ? stop : start} className="btn-primary mt-3 w-full">{scanning ? 'Arrêter la caméra' : 'Démarrer la caméra'}</button>{pending.length > 0 && <div className="mt-3 rounded-xl bg-amber-100 p-4 text-sm text-amber-900">{pending.length} scan{pending.length > 1 ? 's' : ''} en attente sur ce téléphone. <button className="font-bold underline" onClick={() => void flush(sessionId)}>Réessayer</button><ul className="mt-2">{pending.map(item => <li key={item.id}>{item.barcode}</li>)}</ul></div>}<form className="mt-5 flex gap-2" onSubmit={e => { e.preventDefault(); void submit(manual); setManual(''); }}><input className="input" aria-label="Code-barres" placeholder="Saisir un code-barres" value={manual} onChange={e => setManual(e.target.value)} /><button className="btn-ghost" type="submit">Envoyer</button></form><section aria-live="polite" className="mt-6 space-y-2">{events.map(e => <div key={e.id} className="card p-4"><p className="text-sm font-semibold">{e.lookupStatus === 'ambiguous' ? 'Code associé à plusieurs produits' : e.productName ?? 'Produit inconnu'}</p><p className="num mt-1 text-xs text-ink-mute">{e.barcode} · confirmé</p></div>)}</section></>}
  </main>;
}
