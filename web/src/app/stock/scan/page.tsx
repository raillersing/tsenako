'use client';
import { useEffect, useRef, useState } from 'react';
import { normalizeBarcode, classifyBarcode } from '@/domain/barcode';
import { BottomNav } from '@/components/BottomNav';
import { Money } from '@/domain/money';

type ScannerStatus = 'idle' | 'starting' | 'scanning' | 'error';

interface ScanEvent {
  code: string;
  type: string;
  product: { id: string; name: string; internalCode: string; salePriceMinor: number } | null;
  lookupFailed: boolean;
  at: number;
}

export default function ScanPage() {
  const videoRef = useRef<HTMLVideoElement | null>(null);
  const controlsRef = useRef<{ stop: () => void } | null>(null);
  const lastCodeRef = useRef<{ code: string; at: number }>({ code: '', at: 0 });

  const [status, setStatus] = useState<ScannerStatus>('idle');
  const [error, setError] = useState<string>('');

  // Recherche manuelle (douchette USB = clavier)
  const [manual, setManual] = useState('');
  const [events, setEvents] = useState<ScanEvent[]>([]);

  function beep(ok: boolean) {
    try {
      const AudioContext = window.AudioContext ?? (window as any).webkitAudioContext;
      const ctx = new AudioContext();
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.frequency.value = ok ? 1320 : 220;
      gain.gain.value = 0.06;
      osc.start();
      setTimeout(() => {
        osc.stop();
        ctx.close();
      }, ok ? 90 : 220);
    } catch {}
  }

  function friendly(e: unknown): string {
    const t = `${String((e as any)?.name ?? '')} ${String((e as any)?.message ?? e)}`;
    if (t.includes('NotAllowedError')) return 'Permission caméra refusée. Autorise l’accès caméra dans le navigateur, puis relance le scan.';
    if (t.includes('NotFoundError') || t.includes('DevicesNotFoundError')) return 'Aucune caméra détectée sur cet appareil. Utilise la douchette ou la saisie manuelle.';
    if (t.includes('NotReadableError')) return 'Caméra occupée par une autre application. Ferme-la puis relance le scan.';
    if (t.includes('secure context') || t.includes('https')) return 'La caméra exige un contexte sécurisé (https ou localhost).';
    return `Erreur caméra : ${t}`;
  }

  async function pushEvent(code: string) {
    const clean = normalizeBarcode(code);
    if (!clean) return;
    const now = Date.now();
    if (clean === lastCodeRef.current.code && now - lastCodeRef.current.at < 2500) return;
    lastCodeRef.current = { code: clean, at: now };
    let product: ScanEvent['product'] = null;
    let lookupFailed = false;
    try {
      const response = await fetch(`/api/products?barcode=${encodeURIComponent(clean)}`, { cache: 'no-store' });
      if (!response.ok) throw new Error('lookup failed');
      const list = await response.json();
      if (!Array.isArray(list)) throw new Error('invalid response');
      if (list.length) {
        const p = list[0];
        product = { id: p.id, name: p.name, internalCode: p.internalCode, salePriceMinor: p.salePriceMinor };
      }
    } catch {
      lookupFailed = true;
    }
    beep(!!product);
    setEvents((events) => [{ code: clean, type: classifyBarcode(clean), product, lookupFailed, at: now }, ...events].slice(0, 25));
  }

  async function start() {
    setStatus('starting');
    setError('');
    try {
      if (!window.isSecureContext || !navigator.mediaDevices?.getUserMedia) {
        throw new Error('https');
      }
      const { BrowserMultiFormatReader } = await import('@zxing/browser');
      const reader = new BrowserMultiFormatReader();
      controlsRef.current?.stop();
      lastCodeRef.current = { code: '', at: 0 };
      const controls = await reader.decodeFromConstraints({ video: { facingMode: { ideal: 'environment' } }, audio: false }, videoRef.current ?? undefined, (res) => {
        if (res) {
          const raw = res.getText?.() ?? String(res);
          pushEvent(raw);
        }
      });
      controlsRef.current = controls;
      setStatus('scanning');
    } catch (e: any) {
      setStatus('error');
      setError(friendly(e));
    }
  }

  function stop() {
    try {
      controlsRef.current?.stop();
    } catch {}
    controlsRef.current = null;
    setStatus('idle');
  }

  useEffect(() => () => {
    try {
      controlsRef.current?.stop();
    } catch {}
  }, []);

  const idle = status === 'idle' || status === 'error';

  return (
    <main className="relative mx-auto min-h-dvh max-w-3xl px-6 safe-main pt-10">
      <header className="flex items-end justify-between gap-4 animate-fade-up">
        <div>
          <p className="mono-label">Catalogue · appareil actuel</p>
          <h1 className="display-2 mt-2">Scanner</h1>
        </div>
        <a href="/stock" className="btn-ghost !px-4 !py-2 text-xs">← Stock</a>
      </header>

      <div className="mt-5 rounded-2xl border border-[#d5dfc8] bg-[#edf4e5] px-4 py-3 text-sm leading-relaxed text-primary">
        <strong>Scanner sur cet appareil.</strong> Les résultats restent sur cet écran. La transmission au tableau de bord d’un autre appareil n’est pas encore disponible.
      </div>

      {/* Viseur */}
      <section className="mt-6 animate-fade-up [animation-delay:100ms]">
        <div className="relative overflow-hidden rounded-3xl bg-[#082417] shadow-lift" style={{ minHeight: '16rem' }}>
          {/* fluo grid + cadre */}
          <div className="pointer-events-none absolute inset-0 z-10 flex items-center justify-center">
            <div className="relative h-48 w-48 md:h-56 md:w-56">
              <div className={`absolute inset-0 rounded-2xl border-2 border-accent/70 ${status === 'scanning' ? 'animate-pulse' : ''}`} />
              <div className={status === 'scanning' ? 'absolute left-2 right-2 h-0.5 bg-accent shadow-[0_0_12px_2px_rgba(198,242,78,0.6)] scanline' : 'hidden'} />
            </div>
          </div>
          <video ref={videoRef} className="h-64 w-full object-cover opacity-90 md:h-72" muted playsInline />
          {idle && (
            <div className="absolute inset-0 z-20 grid place-items-center bg-[#082417]/95 p-6 text-center">
              <div>
                <div className="mx-auto grid h-14 w-14 place-items-center rounded-full bg-accent/20 text-2xl">📷</div>
                <p className="mt-3 font-display text-base font-semibold text-[#eaffd0]">Caméra en veille</p>
                <p className="mx-auto mt-1 max-w-xs text-[11px] leading-relaxed text-white/50">
                  Démarre le scan, ou branche une douchette USB et tape directement le code dans le champ ci-dessous.
                </p>
                {status === 'error' && <p className="mx-auto mt-3 max-w-sm rounded-xl bg-red-500/15 px-3 py-2 text-[11px] leading-relaxed text-red-200">{error}</p>}
              </div>
            </div>
          )}
          {status === 'starting' && (
            <div className="absolute inset-0 z-20 grid place-items-center bg-[#082417]/90">
              <div className="h-8 w-8 animate-spin rounded-full border-2 border-accent border-t-transparent" />
            </div>
          )}
        </div>
        <div className="mt-3 flex gap-2">
          {idle ? (
            <button onClick={start} className="btn-primary flex-1 !py-2.5 text-xs">▶ Démarrer le scan</button>
          ) : (
            <button onClick={stop} className="btn-primary flex-1 !py-2.5 text-xs">■ Arrêter</button>
          )}
        </div>
      </section>

      {/* Saisie manuelle / douchette */}
      <section className="mt-6 animate-fade-up [animation-delay:160ms]">
        <p className="mono-label">Saisie douchette / manuelle</p>
        <form
          onSubmit={(e) => {
            e.preventDefault();
            pushEvent(manual);
            setManual('');
          }}
          className="mt-2 flex gap-2"
        >
          <input
            aria-label="Code-barres"
            value={manual}
            onChange={(e) => setManual(e.target.value)}
            placeholder="Code-barres…"
            autoFocus
            className="input flex-1"
          />
          <button type="submit" className="btn-primary !px-5 !py-2.5 text-xs">OK</button>
        </form>
      </section>

      {/* Historique */}
      <section className="mt-8 animate-fade-up [animation-delay:220ms]">
        <p className="mono-label">Scans sur cet appareil ({events.length})</p>
        {!events.length && (
          <div className="card mt-3 px-6 py-14 text-center">
            <p className="font-display text-sm font-semibold">Aucun code scanné</p>
            <p className="mt-1 text-xs text-ink-mute">Les résultats apparaîtront ici après chaque lecture.</p>
          </div>
        )}
        <div className="mt-3 space-y-2">
          {events.map((ev) => (
            <div key={`${ev.code}-${ev.at}`} className="card card-hover px-4 py-3.5">
              <div className="flex items-center justify-between gap-3">
                <div className="min-w-0">
                  <div className="flex items-center gap-2">
                    <span className={`chip ${ev.product ? 'bg-[#e7f8c8] text-primary-dim' : 'bg-amber-100 text-amber-800'}`}>
                      {ev.lookupFailed ? 'Recherche indisponible' : ev.product ? 'Produit trouvé' : 'Produit inconnu'}
                    </span>
                    <span className="chip bg-paper-tint text-ink-faint">{ev.type}</span>
                  </div>
                  <p className="num mt-1.5 truncate text-sm font-semibold">{ev.code}</p>
                  {ev.lookupFailed && <p className="mt-1 text-xs text-amber-800">Impossible de consulter le catalogue. Vérifie la connexion et réessaie.</p>}
                  {ev.product && (
                    <p className="truncate text-xs text-ink-mute">
                      {ev.product.name} · <span className="num">{Money.formatMinor(ev.product.salePriceMinor, 'Ar')}</span>
                    </p>
                  )}
                </div>
                <div className="flex shrink-0 gap-1.5">
                  {ev.lookupFailed ? null : ev.product ? (
                    <>
                      <a href={`/stock/q/${encodeURIComponent(ev.product.internalCode)}`} className="btn-ghost !px-3 !py-1.5 text-[11px]">Fiche</a>
                    </>
                  ) : (
                    <a href={`/stock/new?barcode=${encodeURIComponent(ev.code)}`} className="btn-primary !px-3 !py-1.5 text-[11px]">+ Créer produit</a>
                  )}
                </div>
              </div>
            </div>
          ))}
        </div>
      </section>
      <BottomNav />
      <style jsx>{`
        .scanline {
          top: 50%;
          animation: sweep 1.8s ease-in-out infinite alternate;
        }
        @keyframes sweep {
          from { transform: translateY(-5.5rem); }
          to { transform: translateY(5.5rem); }
        }
      `}</style>
    </main>
  );
}
