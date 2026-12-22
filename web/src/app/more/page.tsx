import { BottomNav } from '@/components/BottomNav';

const groups: { title: string; links: [string, string, string][] }[] = [
  {
    title: 'Stock',
    links: [
      ['/registers', 'Caisses & quotas', 'Caisses autorisées, droits hors ligne, alertes'],
      ['/receiving', 'Réception', 'Fournisseur, lots, coûts, péremption'],
      ['/inventory', 'Inventaire', 'Brouillon, écarts, ajustements motivés'],
      ['/import-inventory', 'Import Excel', '.xlsx catalogue et stock initial guidés'],
    ],
  },
  {
    title: 'Finances',
    links: [
      ['/report', 'Reporting marge', 'CA net, COGS, marge estimée'],
      ['/cash/journal', 'Journal de caisse', 'Écritures append-only'],
      ['/cash/sessions', 'Sessions de caisse', 'Ouverture, clôture, écart'],
      ['/accounting', 'Comptabilité', 'Dépenses, fournisseurs'],
    ],
  },
  {
    title: 'Aide & données',
    links: [
      ['/guide', "Guide d'utilisation", 'Leçons courtes, parcours clés'],
      ['/backup', 'Sauvegarde', 'Archive chiffrée + CSV lisibles'],
    ],
  },
];

export default function MorePage() {
  return (
    <main className="relative mx-auto min-h-dvh max-w-5xl px-6 safe-main pt-10">
      <header className="animate-fade-up">
        <p className="mono-label">Tout le module</p>
        <h1 className="display-2 mt-2.5">Plus</h1>
      </header>
      {groups.map((g, gi) => (
        <section key={g.title} className="mt-8 animate-fade-up" style={{ animationDelay: `${gi * 100}ms` }}>
          <p className="mono-label">{g.title}</p>
          <div className="mt-3 grid gap-3 md:grid-cols-3">
            {g.links.map(([href, t, d]) => (
              <a key={href} href={href} className="tile group !min-h-[100px]">
                <div>
                  <h3 className="font-display text-[15px] font-semibold tracking-tight group-hover:text-primary transition-colors duration-300">{t}</h3>
                  <p className="mt-1 text-[11px] leading-relaxed text-ink-faint">{d}</p>
                </div>
                <span className="mt-2 text-xs font-semibold text-ink-faint transition-all duration-300 group-hover:text-ink group-hover:translate-x-1">Ouvrir →</span>
              </a>
            ))}
          </div>
        </section>
      ))}
      <p className="mt-10 text-center text-[11px] text-ink-faint">Tsenako 0.1.0 · parité mobile v2.9.1 · MGA, FR, offline-first</p>
      <BottomNav />
    </main>
  );
}
