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
  at: number;
}

export default function ScanPage() {
  const videoRef = useRef<HTMLVideoElement | null>(null);
  const controlsRef = useRef<{ stop: () => void } | null>(null);
  const lastCodeRef = useRef<string>('');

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
    const t = String((e as any)?.name ?? (e as any)?.message ?? e);
    if (t.includes('NotAllowedError')) return 'Permission caméra refusée. Autorise l’accès caméra dans le navigateur, puis relance le scan.';
    if (t.includes('NotFoundError') || t.includes('DevicesNotFoundError')) return 'Aucune caméra détectée sur cet appareil. Utilise la douchette ou la saisie manuelle.';
    if (t.includes('NotReadableError')) return 'Caméra occupée par une autre application. Ferme-la puis relance le scan.';
    if (t.includes('secure context') || t.includes('https')) return 'La caméra exige un contexte sécurisé (https ou localhost).';
    return `Erreur caméra : ${t}`;
  }

  async function lookup(code: string): Promise<ScanEvent['product'] | null> {
    try {
      const r = await fetch(`/api/products?barcode=${encodeURIComponent(code)}`);
      if (r.ok) {
        const list = await r.json();
        if (Array.isArray(list) && list.length) {
          const p = list[0];
          return { id: p.id, name: p.name, internalCode: p.internalCode, salePriceMinor: p.salePriceMinor };
        }
      }
    } catch {}
    return null;
  }

  async function pushEvent(code: string) {
    const clean = normalizeBarcode(code);
    if (!clean) return false;
    if (clean === lastCodeRef.current) return true; // anti doublon frame continue
    lastCodeRef.current = clean;
    const product = await lookup(clean);
    beep(!!product);
    setEvents((e) =>
      [{
        code: clean,
        type: classifyBarcode(clean),
        product,
        at: Date.now(),
      }, ...e].slice(0, 25),
    );
    if (!product) beep(false);
    return true;
  }

  async function start() {
    setStatus('starting');
    setError('');
    try {
      const { BrowserMultiFormatReader } = await import('@zxing/browser');
      const reader = new BrowserMultiFormatReader();
      controlsRef.current?.stop();
      lastCodeRef.current = '';
      const controls = await reader.decodeFromVideoDevice(undefined, videoRef.current ?? undefined, (res) => {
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
          <p className="mono-label">Code-barres · EAN/UPC/GTIN/GS1</p>
          <h1 className="display-2 mt-2">Scanner</h1>
        </div>
        <a href="/stock" className="btn-ghost !px-4 !py-2 text-xs">← Stock</a>
      </header>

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
          <video ref={videoRef} className="h-64 w-full scale-x-[-1] object-cover opacity-90 md:h-72" muted playsInline />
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
        <p className="mono-label">Derniers codes ({events.length})</p>
        {!events.length && (
          <div className="card mt-3 px-6 py-14 text-center">
            <p className="font-display text-sm font-semibold">Aucun code scanné</p>
            <p className="mt-1 text-xs text-ink-mute">Chaque code devient une carte : produit trouvé → vert, inconnu → création rapide.</p>
          </div>
        )}
        <div className="mt-3 space-y-2">
          {events.map((ev) => (
            <div key={`${ev.code}-${ev.at}`} className="card card-hover px-4 py-3.5">
              <div className="flex items-center justify-between gap-3">
                <div className="min-w-0">
                  <div className="flex items-center gap-2">
                    <span className={`chip ${ev.product ? 'bg-[#e7f8c8] text-primary-dim' : 'bg-amber-100 text-amber-800'}`}>
                      {ev.product ? 'Produit √' : 'Inconnu'}
                    </span>
                    <span className="chip bg-paper-tint text-ink-faint">{ev.type}</span>
                  </div>
                  <p className="num mt-1.5 truncate text-sm font-semibold">{ev.code}</p>
                  {ev.product && (
                    <p className="truncate text-xs text-ink-mute">
                      {ev.product.name} · <span className="num">{Money.formatMinor(ev.product.salePriceMinor, 'Ar')}</span>
                    </p>
                  )}
                </div>
                <div className="flex shrink-0 gap-1.5">
                  {ev.product ? (
                    <>
                      <a href={`/sell?q=${encodeURIComponent(ev.product.internalCode)}`} className="btn-ghost !px-3 !py-1.5 text-[11px]">Panier</a>
                      <a href={`/stock/q/${ev.product.internalCode}`} className="btn-ghost !px-3 !py-1.5 text-[11px]">Fiche</a>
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
