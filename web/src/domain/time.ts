// Port de lib/core/time_utils.dart + BUSINESS_RULES dates civiles.
export function nowUtc(): Date {
  return new Date();
}

export function toCivilIso(d: Date): string {
  const y = d.getFullYear();
  const m = String(d.getMonth() + 1).padStart(2, '0');
  const day = String(d.getDate()).padStart(2, '0');
  return `${y}-${m}-${day}`;
}

export function parseCivilIso(value: string): Date | null {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) return null;
  const [y, m, d] = value.split('-').map(Number);
  const dt = new Date(y, m - 1, d);
  if (dt.getFullYear() !== y || dt.getMonth() !== m - 1 || dt.getDate() !== d) return null;
  return dt;
}

// Date civile du magasin. Timezone IANA (ex: Indian/Antananarivo), fallback local.
export function todayInZone(timeZone: string): Date {
  try {
    const fmt = new Intl.DateTimeFormat('en-CA', {
      timeZone: normalizeZone(timeZone),
      year: 'numeric',
      month: '2-digit',
      day: '2-digit',
    });
    const parts = fmt.formatToParts(new Date());
    const get = (t: string) => Number(parts.find((p) => p.type === t)?.value);
    return new Date(get('year'), get('month') - 1, get('day'));
  } catch {
    const l = new Date();
    return new Date(l.getFullYear(), l.getMonth(), l.getDate());
  }
}

function normalizeZone(raw: string): string {
  const v = (raw || '').trim();
  if (!v || v.toUpperCase() === 'UTC') return 'UTC';
  return v;
}

// jours_restants = expiry - today. Négatif=expiré, 0=aujourd'hui.
export function daysUntilExpiry(expiryIso: string, timeZone: string): number {
  const expiry = parseCivilIso(expiryIso);
  if (!expiry) return 0;
  const today = todayInZone(timeZone);
  const ms = expiry.getTime() - today.getTime();
  return Math.round(ms / 86400000);
}
