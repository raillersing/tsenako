export default function GuidePage() {
  const lessons = [
    ['Vendre', 'Champ scan focus, douchette, panier, paiement, reçu interne.'],
    ['Réceptionner', 'Fournisseur optionnel, scan, quantité/coût/lot/péremption, validation unique.'],
    ['Importer', 'Excel .xlsx → produits, prix, stock initial avec prévisualisation.'],
    ['Inventorier', 'Brouillon, scan, écarts, validation → mouvements motivés.'],
  ];
  return (
    <main className="p-4 max-w-xl mx-auto">
      <h1 className="text-xl font-bold">Guide d&apos;utilisation</h1>
      {lessons.map(([t, d]) => (
        <div key={t} className="border rounded p-3 mt-2"><div className="font-bold">{t}</div><div className="text-sm text-gray-600">{d}</div></div>
      ))}
    </main>
  );
}
