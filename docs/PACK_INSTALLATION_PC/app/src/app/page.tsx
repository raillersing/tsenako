import { prisma } from '@/lib/prisma';
import { Money } from '@/domain/money';
import { BottomNav } from '@/components/BottomNav';
import { cookies } from 'next/headers';
import { redirect } from 'next/navigation';
import { ownerFromToken } from '@/lib/auth-owner';
import { LogoutButton } from '@/components/LogoutButton';

export const dynamic = 'force-dynamic';

async function loadStats(storeId: string) {
  try {
    const [products, sales, revenueAgg, refundAgg, batches, movementCount] = await Promise.all([
      prisma.product.count({ where: { storeId, archived: false } }),
      prisma.sale.count({ where: { storeId, status: { not: 'cancelled' } } }),
      prisma.sale.aggregate({ where: { storeId }, _sum: { netAmountMinor: true } }),
      prisma.saleReturn.aggregate({ where: { storeId }, _sum: { totalRefundMinor: true } }),
      prisma.stockBatch.count({ where: { product: { storeId } } }),
      prisma.stockMovement.count({ where: { storeId } }),
    ]);
    return {
      products,
      sales,
      revenue: Math.max(0, (revenueAgg._sum?.netAmountMinor ?? 0) - (refundAgg._sum?.totalRefundMinor ?? 0)),
      batches,
      movementCount,
    };
  } catch {
    return null;
  }
}

const tiles = [
  { href: '/sell', title: 'Vendre', desc: 'Panier, scan, paiement comptant' },
  { href: '/registers', title: 'Caisses & quotas', desc: 'Caisses autorisées, hors ligne, alertes' },
  { href: '/receiving', title: 'Réception', desc: 'Documents, lots, péremptions' },
  { href: '/inventory', title: 'Inventaire', desc: 'Comptage, écarts, ajustements' },
  { href: '/report', title: 'Reporting', desc: 'CA net, COGS, marge estimée' },
  { href: '/cash/journal', title: 'Caisse', desc: 'Journal et sessions append-only' },
  { href: '/backup', title: 'Sauvegarde', desc: 'Export des données et des ventes' },
];

export default async function Home() {
  const user = await ownerFromToken((await cookies()).get('tsenako_session')?.value);
  if (!user) redirect('/login');
  const storeId = user.storeId;
  const s = await loadStats(storeId);
  return (
    <main className="relative min-h-dvh overflow-hidden safe-main">
      {/* décor gradient */}
      <div className="pointer-events-none absolute -top-40 -left-32 h-[30rem] w-[30rem] rounded-full bg-accent/25 blur-3xl animate-blob" />
      <div className="pointer-events-none absolute top-40 -right-40 h-[26rem] w-[26rem] rounded-full bg-primary/10 blur-3xl animate-blob [animation-delay:-6s]" />

      <section className="relative mx-auto max-w-5xl px-6 pt-16 md:pt-24 animate-fade-up">
        <p className="mono-label">Tsenako — Antananarivo, MGA</p>
        <h1 className="display-1 mt-3 max-w-3xl">
          Le pilotage de ton mini-marché, <span className="text-primary">sans friction.</span>
        </h1>
        <p className="mt-5 max-w-xl text-[15px] leading-relaxed text-ink-mute">
          Caisse, stock, inventaire, trésorerie et rapports pour suivre ton activité.
        </p>
        <div className="mt-8 flex flex-wrap gap-3">
          <a href="/sell" className="btn-primary">Ouvrir la caisse →</a>
          <a href="/more" className="btn-ghost">Tous les modules</a>
          <LogoutButton />
        </div>
      </section>

      <section aria-labelledby="phone-scan-title" className="relative mx-auto mt-12 max-w-5xl px-6 animate-fade-up">
        <div className="overflow-hidden rounded-3xl bg-[#0e3b26] p-6 text-white shadow-lift md:flex md:items-center md:justify-between md:gap-10 md:p-8">
          <div className="max-w-2xl">
            <p className="text-[10px] font-bold uppercase tracking-[0.16em] text-[#c6f24e]">Téléphone &amp; ordinateur</p>
            <h2 id="phone-scan-title" className="mt-3 font-display text-2xl font-semibold tracking-tight md:text-3xl">Le scan au creux de la main.</h2>
            <p className="mt-3 text-sm leading-relaxed text-white/75">Utilise la caméra pour identifier un produit, puis retrouve sa fiche dans le catalogue.</p>
            <p className="mt-3 text-xs leading-relaxed text-white/65">Associe un téléphone autorisé pour retrouver ses lectures sur cet ordinateur. Une configuration sécurisée est nécessaire.</p>
          </div>
          <div className="mt-6 flex shrink-0 flex-wrap gap-3 md:mt-0">
            <a href="/scan-link" className="inline-flex min-h-[44px] items-center justify-center rounded-full bg-accent px-6 py-3 text-sm font-semibold text-primary hover:bg-[#d8fa7d]">Associer un téléphone →</a>
          </div>
        </div>
      </section>

      {/* bento stats */}
      {s ? <section className="relative mx-auto mt-14 grid max-w-5xl grid-cols-2 gap-3 px-6 md:grid-cols-4 animate-fade-up [animation-delay:120ms]">
        <div className="card p-5 md:col-span-2 md:row-span-1 bg-primary text-[#eaffd0]">
          <p className="text-[11px] font-semibold uppercase tracking-[0.14em] text-[#a8d63e]">Chiffre d&apos;affaires net</p>
          <p className="num mt-3 text-3xl font-semibold md:text-4xl">{Money.formatMinor(s.revenue, 'Ar')}</p>
          <p className="mt-2 text-xs text-white/60">{s.sales} vente{s.sales > 1 ? 's' : ''} enregistrée{s.sales > 1 ? 's' : ''}</p>
        </div>
        <div className="card p-5">
          <p className="text-[11px] font-semibold uppercase tracking-[0.14em] text-ink-faint">Produits</p>
          <p className="num mt-3 text-3xl font-semibold">{s.products}</p>
          <p className="mt-2 text-xs text-ink-faint">{s.batches} lots en stock</p>
        </div>
        <div className="card p-5">
          <p className="text-[11px] font-semibold uppercase tracking-[0.14em] text-ink-faint">Mouvements</p>
          <p className="num mt-3 text-3xl font-semibold">{s.movementCount}</p>
          <p className="mt-2 text-xs text-ink-faint">entrées et sorties enregistrées</p>
        </div>
      </section> : <p role="alert" className="relative mx-auto mt-10 max-w-5xl px-6 text-sm text-red-800">Les chiffres sont indisponibles. Vérifie la connexion à la base.</p>}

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
              <span className="mt-3 inline-flex items-center text-xs font-semibold text-ink-faint transition-all duration-300 group-hover:text-ink group-hover:translate-x-1">Ouvrir →</span>
            </a>
          ))}
        </div>
      </section>
      <BottomNav />
    </main>
  );
}
