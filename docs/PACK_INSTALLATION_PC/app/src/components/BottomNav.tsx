'use client';
import Link from 'next/link';
import { usePathname } from 'next/navigation';

const tabs = [
  { href: '/', label: 'Accueil' },
  { href: '/sell', label: 'Vendre' },
  { href: '/stock', label: 'Stock' },
  { href: '/alerts', label: 'Alertes' },
  { href: '/more', label: 'Plus' },
];

export function BottomNav() {
  const path = usePathname();
  return (
    <nav className="safe-nav fixed left-1/2 -translate-x-1/2 z-50 animate-scale-in">
      <div className="glass flex items-center gap-1 rounded-full px-2 py-2">
        {tabs.map((t) => (
          <Link
            key={t.href}
            href={t.href}
            className={`rounded-full px-4 min-h-[44px] inline-flex items-center py-2.5 text-[13px] font-semibold tracking-tight transition-all duration-300 ease-out ${
              path === t.href
                ? 'bg-primary text-[#eaffd0] shadow-soft'
                : 'text-ink-mute hover:text-ink hover:bg-black/[0.04]'
            }`}
          >
            {t.label}
          </Link>
        ))}
      </div>
    </nav>
  );
}
