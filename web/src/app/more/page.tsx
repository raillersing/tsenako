import { BottomNav } from '@/components/BottomNav';

const links = [
  ['/guide', "Guide d'utilisation", 'Petites leçons : vendre, réceptionner, importer…'],
  ['/receiving', 'Réception de stock', 'Fournisseur, lots, coûts, péremption'],
  ['/inventory', 'Inventaire', 'Brouillon, écarts, ajustements'],
  ['/import-inventory', 'Importer inventaire (Excel)', '.xlsx produits + stock initial'],
  ['/report', 'Reporting marge', 'CA, COGS, marge %'],
  ['/backup', 'Sauvegarde', 'Export chiffré + CSV'],
  ['/cash/journal', 'Journal de caisse', 'Écritures append-only'],
  ['/cash/sessions', 'Sessions de caisse', 'Ouverture / clôture'],
  ['/accounting', 'Comptabilité', 'Journal, dépenses, fournisseurs'],
];

export default function MorePage() {
  return (
    <main className="p-4 pb-24 max-w-3xl mx-auto">
      <h1 className="text-xl font-bold">Plus</h1>
      <ul className="mt-3 divide-y border rounded">
        {links.map(([href, title, sub]) => (
          <li key={href}>
            <a href={href} className="block p-3">
              <div className="font-bold text-sm">{title}</div>
              <div className="text-xs text-gray-500">{sub}</div>
            </a>
          </li>
        ))}
      </ul>
      <p className="text-xs text-gray-500 mt-3">Tsenako Web 0.1.0 — parité mobile v2.9.1</p>
      <BottomNav />
    </main>
  );
}
