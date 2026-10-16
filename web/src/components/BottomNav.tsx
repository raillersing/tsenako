'use client';
import Link from 'next/link';
import { usePathname } from 'next/navigation';

const tabs = [
  { href: '/', label: 'Accueil', icon: '🏠' },
  { href: '/sell', label: 'Vendre', icon: '🧺' },
  { href: '/stock', label: 'Stock', icon: '📦' },
  { href: '/alerts', label: 'Alertes', icon: '⚠️' },
  { href: '/more', label: 'Plus', icon: '⋯' },
];

export function BottomNav() {
  const path = usePathname();
  return (
    <nav className="fixed bottom-0 left-0 right-0 border-t bg-white flex justify-around py-2">
      {tabs.map((t) => (
        <Link
          key={t.href}
          href={t.href}
          className={`flex flex-col items-center text-xs px-3 py-1 rounded ${path === t.href ? 'text-primary font-bold' : 'text-gray-500'}`}
        >
          <span className="text-xl">{t.icon}</span>
          {t.label}
        </Link>
      ))}
    </nav>
  );
}
