import { BottomNav } from '@/components/BottomNav';
import { prisma } from '@/lib/prisma';

export const dynamic = 'force-dynamic';

export default async function Home() {
  let stats = { products: 0, salesToday: 0, alerts: 0 };
  try {
    const products = await prisma.product.count({ where: { archived: false } });
    stats.products = products;
  } catch {
    // DB non configurée en dev sans DATABASE_URL → mode offline
  }
  return (
    <main className="p-4 pb-24 max-w-3xl mx-auto">
      <h1 className="text-2xl font-extrabold text-primary">Tsenako Web</h1>
      <p className="text-sm text-gray-600">Pilotage mini-marché — MGA, offline-first, parité mobile.</p>
      <div className="grid grid-cols-3 gap-3 mt-4">
        <div className="border rounded p-3"><div className="text-xs">Produits</div><div className="text-xl font-bold">{stats.products}</div></div>
        <div className="border rounded p-3"><div className="text-xs">Ventes jour</div><div className="text-xl font-bold">{stats.salesToday}</div></div>
        <div className="border rounded p-3"><div className="text-xs">Alertes</div><div className="text-xl font-bold">{stats.alerts}</div></div>
      </div>
      <div className="grid grid-cols-2 gap-3 mt-4">
        <a href="/sell" className="border rounded p-4 font-bold">🧺 Vendre</a>
        <a href="/receiving" className="border rounded p-4 font-bold">📥 Réception stock</a>
        <a href="/inventory" className="border rounded p-4 font-bold">📋 Inventaire</a>
        <a href="/report" className="border rounded p-4 font-bold">📊 Reporting</a>
      </div>
      <BottomNav />
    </main>
  );
}
