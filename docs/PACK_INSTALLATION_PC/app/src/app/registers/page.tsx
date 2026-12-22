'use client';

import { useCallback, useEffect, useState } from 'react';
import { BottomNav } from '@/components/BottomNav';

interface StoreInfo {
  id: string;
  name: string;
  maxRegisters: number;
  catalogVersion: number;
  lastVerifiedBackupAt: string | null;
  lastBackupRestoreDurationMs: number | null;
  activeRegisterCount: number;
}

interface RegisterInfo {
  id: string;
  name: string;
  active: boolean;
  canSellOnline: boolean;
  canSellOffline: boolean;
  offlineAuthExpiresAt: string | null;
  offlineAuthExpired: boolean;
  revocationState: 'active' | 'pending_revocation' | 'revoked';
  lastSeenAt: string | null;
  lastSyncedAt: string | null;
  reachability: 'reachable' | 'unreachable';
  stateSource: 'current' | 'last_known';
  lastKnownPendingCount: number;
  lastKnownOldestPendingAt: string | null;
  oldestPendingAgeMinutes: number;
  pendingOlderThan15Min: boolean;
  reservedQuotaTotalScaled: number;
  syncedSalesCount: number;
}

interface QuotaItem {
  product: {
    id: string;
    name: string;
    internalCode: string;
    unit: string;
    quantityScale: number;
    minStockScaled: number;
  };
  physicalStockScaled: number;
  totalReservedScaled: number;
  onlineAvailableScaled: number;
  lowStock: boolean;
  quotas: Array<{
    registerId: string;
    registerName: string;
    canSellOffline: boolean;
    offlineAuthExpired: boolean;
    pendingRevocation: boolean;
    allocatedScaled: number;
    consumedOfflineScaled: number;
    remainingScaled: number;
  }>;
}

export default function RegistersManagerPage() {
  const [store, setStore] = useState<StoreInfo | null>(null);
  const [registers, setRegisters] = useState<RegisterInfo[]>([]);
  const [quotaItems, setQuotaItems] = useState<QuotaItem[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [notice, setNotice] = useState('');

  // Store maxRegisters form
  const [maxInput, setMaxInput] = useState('3');

  // New register form
  const [newName, setNewName] = useState('');
  const [newOnline, setNewOnline] = useState(true);
  const [newOffline, setNewOffline] = useState(true);
  const [newValidHours, setNewValidHours] = useState('24');
  const [createdToken, setCreatedToken] = useState<{ name: string; token: string } | null>(null);

  // Per-cell quota draft values (units, not scaled)
  const [quotaDrafts, setQuotaDrafts] = useState<Record<string, string>>({});

  const refresh = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const [regRes, quotaRes] = await Promise.all([
        fetch('/api/registers', { cache: 'no-store' }),
        fetch('/api/registers/quotas', { cache: 'no-store' }),
      ]);
      if (regRes.status === 401 || regRes.status === 403) {
        setError('Connexion gérant requise pour gérer les caisses et les quotas hors ligne.');
        setLoading(false);
        return;
      }
      if (!regRes.ok || !quotaRes.ok) throw new Error('load_failed');
      const regData = await regRes.json();
      const quotaData = await quotaRes.json();
      setStore(regData.store);
      setMaxInput(String(regData.store.maxRegisters));
      setRegisters(regData.registers);
      setQuotaItems(quotaData.items);

      const drafts: Record<string, string> = {};
      for (const item of quotaData.items as QuotaItem[]) {
        for (const q of item.quotas) {
          drafts[`${q.registerId}:${item.product.id}`] = String(
            q.remainingScaled / item.product.quantityScale
          );
        }
      }
      setQuotaDrafts(drafts);
    } catch {
      setError('Impossible de charger les caisses et quotas. Vérifie la connexion au serveur local.');
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void refresh();
  }, [refresh]);

  async function saveMaxRegisters() {
    setNotice('');
    setError('');
    const parsed = Number(maxInput);
    if (!Number.isInteger(parsed) || parsed < 1) {
      setError('Le nombre maximal de caisses doit être un entier positif.');
      return;
    }
    const res = await fetch('/api/registers', {
      method: 'PATCH',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ action: 'set_max_registers', maxRegisters: parsed }),
    });
    const data = await res.json().catch(() => ({}));
    if (!res.ok) {
      setError(
        data.error === 'below_active_registers'
          ? 'Impossible de fixer une limite inférieure au nombre de caisses actives.'
          : 'Mise à jour de la limite refusée.'
      );
      return;
    }
    setNotice(`Limite de caisses autorisées mise à jour : ${parsed}.`);
    await refresh();
  }

  async function createRegister(e: React.FormEvent) {
    e.preventDefault();
    setNotice('');
    setError('');
    setCreatedToken(null);
    const res = await fetch('/api/registers', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        name: newName,
        canSellOnline: newOnline,
        canSellOffline: newOffline,
        offlineAuthValidHours: Number(newValidHours) || 24,
      }),
    });
    const data = await res.json().catch(() => ({}));
    if (!res.ok) {
      setError(
        data.error === 'register_limit_reached'
          ? 'Nombre maximal de caisses autorisées atteint. Augmente la limite ou retire une caisse.'
          : 'Impossible de créer la caisse.'
      );
      return;
    }
    setCreatedToken({ name: data.register.name, token: data.enrollmentToken });
    setNewName('');
    setNotice(`Caisse « ${data.register.name} » activée. Copie le jeton d’enrôlement affiché une seule fois.`);
    await refresh();
  }

  async function patchRegister(payload: Record<string, unknown>, okMsg: string) {
    setNotice('');
    setError('');
    const res = await fetch('/api/registers', {
      method: 'PATCH',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(payload),
    });
    if (!res.ok) {
      const data = await res.json().catch(() => ({}));
      setError(
        data.error === 'pending_revocation'
          ? 'Impossible de modifier une caisse en cours de retrait.'
          : data.error === 'already_revoked'
            ? 'Cette caisse est déjà révoquée.'
            : 'Action refusée sur cette caisse.'
      );
      return;
    }
    setNotice(okMsg);
    await refresh();
  }

  async function distributeDefault() {
    setNotice('');
    setError('');
    const res = await fetch('/api/registers/quotas', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ action: 'distribute_default' }),
    });
    const data = await res.json().catch(() => ({}));
    if (!res.ok) {
      setError(
        data.error === 'no_offline_registers'
          ? 'Aucune caisse active avec droit de vente hors ligne valide.'
          : 'Répartition par défaut impossible.'
      );
      return;
    }
    setNotice('Quotas hors ligne répartis par défaut entre les caisses actives.');
    await refresh();
  }

  async function saveQuota(registerId: string, item: QuotaItem) {
    setNotice('');
    setError('');
    const raw = quotaDrafts[`${registerId}:${item.product.id}`] ?? '0';
    const num = Number(raw.replace(',', '.'));
    if (!Number.isFinite(num) || num < 0) {
      setError('Saisis une quantité positive ou nulle.');
      return;
    }
    const remainingScaled = Math.round(num * item.product.quantityScale);
    const res = await fetch('/api/registers/quotas', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        action: 'set_quota',
        registerId,
        productId: item.product.id,
        remainingScaled,
      }),
    });
    const data = await res.json().catch(() => ({}));
    if (!res.ok) {
      setError(
        data.error === 'exceeds_available_stock'
          ? 'Quota refusé : la quantité dépasse le stock disponible hors réservations des autres caisses.'
          : data.error === 'register_offline_disabled'
            ? 'Cette caisse n’a pas le droit de vendre hors ligne.'
            : 'Mise à jour du quota refusée.'
      );
      return;
    }
    setNotice(`Quota mis à jour pour ${item.product.name}.`);
    await refresh();
  }

  const overdueRegisters = registers.filter((r) => r.pendingOlderThan15Min);

  return (
    <main className="relative mx-auto min-h-dvh max-w-6xl px-6 pt-10 safe-main">
      <header className="flex flex-wrap items-end justify-between gap-4">
        <div>
          <p className="mono-label">Supervision gérant · caisses &amp; quotas</p>
          <h1 className="display-2 mt-2">Caisses &amp; synchronisation</h1>
        </div>
        <div className="flex flex-wrap gap-2">
          <button type="button" onClick={() => void refresh()} className="btn-ghost !px-4 !py-2 text-xs">
            Actualiser
          </button>
          <a href="/sell" className="btn-primary !px-4 !py-2 text-xs">
            Ouvrir la caisse →
          </a>
        </div>
      </header>

      {error && (
        <p role="alert" className="mt-5 rounded-xl border border-red-200 bg-red-50 p-4 text-sm text-red-900">
          {error}
        </p>
      )}
      {notice && (
        <p role="status" className="mt-5 rounded-xl border border-emerald-200 bg-emerald-50 p-4 text-sm text-emerald-900">
          {notice}
        </p>
      )}

      {overdueRegisters.length > 0 && (
        <section
          role="alert"
          aria-label="Alerte réplication supérieure à 15 minutes"
          className="mt-5 rounded-2xl border border-amber-300 bg-amber-100 p-4 text-sm text-amber-950"
        >
          <p className="font-semibold">
            Alerte RPO (&gt; 15 min) : {overdueRegisters.length} caisse{overdueRegisters.length > 1 ? 's' : ''} avec des ventes non répliquées depuis plus de 15 minutes
          </p>
          <ul className="mt-2 list-disc pl-5 text-xs space-y-1">
            {overdueRegisters.map((r) => (
              <li key={r.id}>
                <strong>{r.name}</strong> — {r.lastKnownPendingCount} vente(s) en attente (plus ancienne : {r.oldestPendingAgeMinutes} min ·{' '}
                {r.reachability === 'unreachable' ? 'injoignable — dernier état connu' : 'état actuel'}).
              </li>
            ))}
          </ul>
        </section>
      )}

      {store && (
        <section className="mt-6 grid gap-3 md:grid-cols-3">
          <div className="card p-5">
            <p className="mono-label">Caisses autorisées</p>
            <p className="num mt-2 text-2xl font-semibold">
              {store.activeRegisterCount} / {store.maxRegisters}
            </p>
            <div className="mt-3 flex items-center gap-2">
              <label htmlFor="max-registers" className="sr-only">
                Nombre maximal de caisses autorisées
              </label>
              <input
                id="max-registers"
                type="number"
                min={1}
                max={100}
                value={maxInput}
                onChange={(e) => setMaxInput(e.target.value)}
                className="input !py-1.5 !w-24"
              />
              <button type="button" onClick={saveMaxRegisters} className="btn-ghost !min-h-[38px] !px-3 !py-1.5 text-xs">
                Appliquer
              </button>
            </div>
          </div>

          <div className="card p-5">
            <p className="mono-label">Version catalogue serveur</p>
            <p className="num mt-2 text-2xl font-semibold">v{store.catalogVersion}</p>
            <p className="mt-2 text-xs text-ink-mute">Distribuée automatiquement aux caisses connectées.</p>
          </div>

          <div className="card p-5">
            <p className="mono-label">Dernière sauvegarde vérifiée</p>
            <p className="mt-2 text-sm font-semibold text-ink">
              {store.lastVerifiedBackupAt
                ? new Date(store.lastVerifiedBackupAt).toLocaleString('fr-FR')
                : 'Aucune restauration vérifiée enregistrée'}
            </p>
            <p className="mt-1 text-xs text-ink-mute">
              {store.lastBackupRestoreDurationMs != null
                ? `Dernière restauration testée en ${(store.lastBackupRestoreDurationMs / 1000).toFixed(1)} s.`
                : 'Une sauvegarde serveur ne couvre pas les ventes restées uniquement hors ligne.'}
            </p>
          </div>
        </section>
      )}

      <section className="mt-8 card p-6">
        <h2 className="font-display text-lg font-semibold">Activer une nouvelle caisse</h2>
        <form onSubmit={createRegister} className="mt-4 flex flex-wrap items-end gap-3">
          <div className="min-w-[14rem] flex-1">
            <label htmlFor="new-reg-name" className="block text-xs font-semibold text-ink-mute">
              Nom de la caisse
            </label>
            <input
              id="new-reg-name"
              required
              value={newName}
              onChange={(e) => setNewName(e.target.value)}
              placeholder="Ex. Caisse 1 — Entrée"
              className="input mt-1"
            />
          </div>
          <label className="inline-flex items-center gap-2 text-xs font-medium">
            <input type="checkbox" checked={newOnline} onChange={(e) => setNewOnline(e.target.checked)} />
            Vente en ligne
          </label>
          <label className="inline-flex items-center gap-2 text-xs font-medium">
            <input type="checkbox" checked={newOffline} onChange={(e) => setNewOffline(e.target.checked)} />
            Vente hors ligne
          </label>
          <div>
            <label htmlFor="new-reg-hours" className="block text-xs font-semibold text-ink-mute">
              Validité hors ligne (h)
            </label>
            <input
              id="new-reg-hours"
              type="number"
              min={1}
              max={720}
              value={newValidHours}
              onChange={(e) => setNewValidHours(e.target.value)}
              className="input mt-1 !w-24"
            />
          </div>
          <button type="submit" className="btn-primary !px-5 !py-2.5 text-xs">
            Activer la caisse
          </button>
        </form>

        {createdToken && (
          <div className="mt-4 rounded-xl border border-primary/25 bg-accent/20 p-4 text-xs">
            <p className="font-semibold text-primary">
              Jeton d’enrôlement unique pour « {createdToken.name} » (affiché une seule fois) :
            </p>
            <code className="mt-1 block break-all rounded bg-white p-2 font-mono text-[11px]">
              {createdToken.token}
            </code>
          </div>
        )}
      </section>

      <section className="mt-8">
        <h2 className="font-display text-lg font-semibold">État des caisses</h2>
        {loading && <p className="mt-3 text-sm text-ink-mute">Chargement…</p>}
        <div className="mt-3 grid gap-3 md:grid-cols-2">
          {registers.map((r) => (
            <div key={r.id} className="card p-5 space-y-3">
              <div className="flex flex-wrap items-start justify-between gap-2">
                <div>
                  <h3 className="font-display text-base font-semibold">{r.name}</h3>
                  <div className="mt-1 flex flex-wrap gap-1.5">
                    <span
                      className={`chip ${
                        r.revocationState === 'active'
                          ? 'bg-emerald-100 text-emerald-900'
                          : r.revocationState === 'pending_revocation'
                            ? 'bg-amber-100 text-amber-900'
                            : 'bg-red-100 text-red-900'
                      }`}
                    >
                      {r.revocationState === 'active'
                        ? 'Active'
                        : r.revocationState === 'pending_revocation'
                          ? 'Retrait en attente'
                          : 'Révoquée'}
                    </span>
                    <span className="chip bg-paper-tint text-ink-mute">
                      {r.reachability === 'reachable'
                        ? 'État actuel : joignable'
                        : 'Injoignable — dernier état connu'}
                    </span>
                    {r.offlineAuthExpired && r.canSellOffline && (
                      <span className="chip bg-amber-100 text-amber-900">
                        Autorisation hors ligne expirée (quota retenu)
                      </span>
                    )}
                  </div>
                </div>
                <div className="text-right text-xs text-ink-mute">
                  <p>Dernière comm. : {r.lastSeenAt ? new Date(r.lastSeenAt).toLocaleString('fr-FR') : 'Jamais'}</p>
                  <p>Ventes consolidées : {r.syncedSalesCount}</p>
                </div>
              </div>

              <div className="rounded-xl bg-paper p-3 text-xs space-y-1">
                <p>
                  Droits : <strong>{r.canSellOnline ? 'En ligne autorisé' : 'En ligne désactivé'}</strong> ·{' '}
                  <strong>{r.canSellOffline ? 'Hors ligne autorisé' : 'Hors ligne désactivé'}</strong>
                </p>
                {r.offlineAuthExpiresAt && (
                  <p>
                    Expiration hors ligne : {new Date(r.offlineAuthExpiresAt).toLocaleString('fr-FR')}
                  </p>
                )}
                <p className={r.pendingOlderThan15Min ? 'font-semibold text-red-800' : ''}>
                  Ventes en attente ({r.stateSource === 'current' ? 'actuel' : 'dernier état connu'}) :{' '}
                  <strong>{r.lastKnownPendingCount}</strong>
                  {r.lastKnownPendingCount > 0 && ` (plus ancienne : ${r.oldestPendingAgeMinutes} min)`}
                </p>
              </div>

              {r.revocationState !== 'revoked' && (
                <div className="flex flex-wrap gap-2">
                  <button
                    type="button"
                    onClick={() => {
                      const nextName = window.prompt('Nouveau nom de la caisse :', r.name);
                      if (nextName && nextName.trim()) {
                        void patchRegister({ registerId: r.id, name: nextName.trim() }, 'Caisse renommée.');
                      }
                    }}
                    className="btn-ghost !min-h-[36px] !px-3 !py-1 text-xs"
                  >
                    Renommer
                  </button>
                  <button
                    type="button"
                    onClick={() =>
                      void patchRegister(
                        { registerId: r.id, canSellOnline: !r.canSellOnline },
                        'Droit en ligne mis à jour.'
                      )
                    }
                    className="btn-ghost !min-h-[36px] !px-3 !py-1 text-xs"
                  >
                    {r.canSellOnline ? 'Couper en ligne' : 'Autoriser en ligne'}
                  </button>
                  <button
                    type="button"
                    onClick={() =>
                      void patchRegister(
                        r.canSellOffline
                          ? { registerId: r.id, canSellOffline: false }
                          : { registerId: r.id, canSellOffline: true, offlineAuthValidHours: 24 },
                        'Droit hors ligne mis à jour.'
                      )
                    }
                    className="btn-ghost !min-h-[36px] !px-3 !py-1 text-xs"
                  >
                    {r.canSellOffline ? 'Couper hors ligne' : 'Autoriser hors ligne (24h)'}
                  </button>
                  {r.revocationState === 'active' ? (
                    <button
                      type="button"
                      onClick={() =>
                        void patchRegister(
                          { registerId: r.id, action: 'revoke' },
                          'Retrait demandé (mis en attente si la caisse est déconnectée ou détient des quotas).'
                        )
                      }
                      className="inline-flex min-h-[36px] items-center rounded-full border border-red-200 bg-red-50 px-3 py-1 text-xs font-semibold text-red-800 hover:bg-red-100"
                    >
                      Retirer
                    </button>
                  ) : (
                    <button
                      type="button"
                      onClick={() =>
                        void patchRegister(
                          { registerId: r.id, action: 'complete_revocation' },
                          'Retrait finalisé et quotas résiduels restitués.'
                        )
                      }
                      className="inline-flex min-h-[36px] items-center rounded-full bg-red-700 px-3 py-1 text-xs font-semibold text-white hover:bg-red-800"
                    >
                      Finaliser le retrait (libérer quotas)
                    </button>
                  )}
                </div>
              )}
            </div>
          ))}
        </div>
      </section>

      <section className="mt-10">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <div>
            <h2 className="font-display text-lg font-semibold">Quotas hors ligne par produit</h2>
            <p className="text-xs text-ink-mute">
              Les réservations hors ligne sont déduites du stock disponible en ligne. L’expiration ne libère pas un quota avant rapprochement.
            </p>
          </div>
          <button type="button" onClick={distributeDefault} className="btn-primary !px-4 !py-2 text-xs">
            Répartir par défaut
          </button>
        </div>

        <div className="mt-4 overflow-x-auto rounded-2xl border border-black/[0.06] bg-white shadow-soft">
          <table className="w-full text-left text-xs">
            <thead className="border-b border-black/[0.06] bg-paper/70 text-[11px] uppercase tracking-wider text-ink-mute">
              <tr>
                <th className="p-3">Produit</th>
                <th className="p-3">Stock physique</th>
                <th className="p-3">Réservé hors ligne</th>
                <th className="p-3">Dispo en ligne</th>
                <th className="p-3">Quotas par caisse</th>
              </tr>
            </thead>
            <tbody>
              {quotaItems.map((item) => (
                <tr key={item.product.id} className="border-b border-black/[0.04] last:border-0">
                  <td className="p-3">
                    <div className="font-semibold text-ink">{item.product.name}</div>
                    <div className="text-[11px] text-ink-mute">{item.product.internalCode}</div>
                    {item.lowStock && (
                      <span className="mt-1 inline-block rounded-full bg-amber-100 px-2 py-0.5 text-[10px] font-semibold text-amber-900">
                        Stock faible
                      </span>
                    )}
                  </td>
                  <td className="num p-3 font-semibold">
                    {item.physicalStockScaled / item.product.quantityScale} {item.product.unit}
                  </td>
                  <td className="num p-3">
                    {item.totalReservedScaled / item.product.quantityScale} {item.product.unit}
                  </td>
                  <td className="num p-3 font-semibold text-primary">
                    {item.onlineAvailableScaled / item.product.quantityScale} {item.product.unit}
                  </td>
                  <td className="p-3">
                    <div className="flex flex-wrap gap-2">
                      {item.quotas.map((q) => {
                        const key = `${q.registerId}:${item.product.id}`;
                        return (
                          <div key={q.registerId} className="flex items-center gap-1.5 rounded-lg border border-black/10 bg-paper/60 px-2 py-1">
                            <span className="font-medium">{q.registerName}:</span>
                            <input
                              aria-label={`Quota ${item.product.name} pour ${q.registerName}`}
                              type="number"
                              min={0}
                              step="any"
                              value={quotaDrafts[key] ?? '0'}
                              onChange={(e) =>
                                setQuotaDrafts((prev) => ({ ...prev, [key]: e.target.value }))
                              }
                              className="w-16 rounded border border-black/15 bg-white px-1.5 py-0.5 text-xs"
                            />
                            <button
                              type="button"
                              onClick={() => void saveQuota(q.registerId, item)}
                              className="rounded bg-primary px-2 py-0.5 text-[11px] font-semibold text-[#eaffd0]"
                            >
                              OK
                            </button>
                          </div>
                        );
                      })}
                    </div>
                  </td>
                </tr>
              ))}
              {!quotaItems.length && !loading && (
                <tr>
                  <td colSpan={5} className="p-6 text-center text-ink-faint">
                    Aucun produit actif dans le catalogue.
                  </td>
                </tr>
              )}
            </tbody>
          </table>
        </div>
      </section>

      <BottomNav />
    </main>
  );
}
