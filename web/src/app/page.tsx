import { prisma } from '@/lib/prisma';
import { Money } from '@/domain/money';

export const dynamic = 'force-dynamic';

async function loadStats() {
  try {
    const products = await prisma.product.count({ where: { archived: false } });
    const sales = await prisma.sale.count();
    const revenueAgg = await prisma.sale.aggregate({ _sum: { netAmountMinor: true } });
    const batches = await prisma.stockBatch.count();
    const stockAgg = await prisma.stockMovement.aggregate({ _sum: { quantitySignedScaled: true } });
    return {
      products,
      sales,
      revenue: revenueAgg._sum?.netAmountMinor ?? 0,
      batches,
      onStock: stockAgg._sum?.quantitySignedScaled ?? 0,
    };
  } catch {
    return { products: 0, sales: 0, revenue: 0, batches: 0, onStock: 0 };
  }
}

const tiles = [
  { href: '/sell', title: 'Vendre', desc: 'Panier, scan, paiement comptant' },
  { href: '/receiving', title: 'RÃ©ception', desc: 'Documents, lots, pÃ©remptions' },
  { href: '/inventory', title: 'Inventaire', desc: 'Comptage, Ã©carts, ajustements' },
  { href: '/report', title: 'Reporting', desc: 'CA net, COGS, marge estimÃ©e' },
  { href: '/cash/journal', title: 'Caisse', desc: 'Journal et sessions append-only' },
  { href: '/backup', title: 'Sauvegarde', desc: 'Archive chiffrÃ©e, exports contrÃ´lÃ©s' },
];

export default async function Home() {
  const s = await loadStats();
  return (
    <main className="relative min-h-dvh overflow-hidden safe-main">
      {/* dÃ©cor gradient */}
      <div className="pointer-events-none absolute -top-40 -left-32 h-[30rem] w-[30rem] rounded-full bg-accent/25 blur-3xl animate-blob" />
      <div className="pointer-events-none absolute top-40 -right-40 h-[26rem] w-[26rem] rounded-full bg-primary/10 blur-3xl animate-blob [animation-delay:-6s]" />

      <section className="relative mx-auto max-w-5xl px-6 pt-16 md:pt-24 animate-fade-up">
        <p className="mono-label">Tsenako â€” Antananarivo, MGA</p>
        <h1 className="display-1 mt-3 max-w-3xl">
          Le pilotage de ton mini-marchÃ©, <span className="text-primary">sans friction.</span>
        </h1>
        <p className="mt-5 max-w-xl text-[15px] leading-relaxed text-ink-mute">
          Caisse, stock FEFO, inventaire, trÃ©sorerie et reporting â€” offline-first, idempotent, essence du mÃ©tier portÃ©e Ã  l&apos;identique depuis la version mobile.
        </p>
        <div className="mt-8 flex flex-wrap gap-3">
          <a href="/sell" className="btn-primary">Ouvrir la caisse â†’</a>
          <a href="/more" className="btn-ghost">Tout le module</a>
        </div>
      </section>

      {/* bento stats */}
      <section className="relative mx-auto mt-14 grid max-w-5xl grid-cols-2 gap-3 px-6 md:grid-cols-4 animate-fade-up [animation-delay:120ms]">
        <div className="card p-5 md:col-span-2 md:row-span-1 bg-primary text-[#eaffd0]">
          <p className="text-[11px] font-semibold uppercase tracking-[0.14em] text-[#a8d63e]">Chiffre d&apos;affaires net</p>
          <p className="num mt-3 text-3xl font-semibold md:text-4xl">{Money.formatMinor(s.revenue, 'Ar')}</p>
          <p className="mt-2 text-xs text-white/60">{s.sales} vente{s.sales > 1 ? 's' : ''} enregistrÃ©e{s.sales > 1 ? 's' : ''}</p>
        </div>
        <div className="card p-5">
          <p className="text-[11px] font-semibold uppercase tracking-[0.14em] text-ink-faint">Produits</p>
          <p className="num mt-3 text-3xl font-semibold">{s.products}</p>
          <p className="mt-2 text-xs text-ink-faint">{s.batches} lots en stock</p>
        </div>
        <div className="card p-5">
          <p className="text-[11px] font-semibold uppercase tracking-[0.14em] text-ink-faint">UnitÃ©s en stock</p>
          <p className="num mt-3 text-3xl font-semibold">{s.onStock}</p>
          <p className="mt-2 text-xs text-ink-faint">somme des mouvements signÃ©s</p>
        </div>
      </section>

      {/* modules */}
      <section className="relative mx-auto mt-10 max-w-5xl px-6 animate-fade-up [animation-delay:240ms]">
        <p className="mono-label">Modules</p>
        <div className="mt-4 grid grid-cols-2 gap-3 md:grid-cols-3">
          {tiles.map((t) => (
            <a key={t.href} href={t.href} className="tile group">
              <div>
                <h3 className="font-display text-lg font-semibold tracking-tight group-hover:text-primary transition-colors duration-300">{t.title}</h3>
                <p className="mt-1 text-xs leading-relaxed text-ink-mute">{t.desc}</p>
              </div>
              <span className="mt-3 inline-flex items-center text-xs font-semibold text-ink-faint transition-all duration-300 group-hover:text-ink group-hover:translate-x-1">Ouvrir â†’</span>
            </a>
          ))}
        </div>
      </section>
    </main>
  );
}
