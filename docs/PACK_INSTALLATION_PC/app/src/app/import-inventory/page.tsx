'use client';

import { useEffect, useRef, useState } from 'react';
import { BottomNav } from '@/components/BottomNav';
import { escapeCsvCell } from '@/lib/csv';
import type { ColumnMapping, ImportKind, ImportMatchKey, ImportPreviewReport } from '@/lib/excel-import';

interface Preset {
  id: string;
  name: string;
  importKind: ImportKind;
  matchKey: ImportMatchKey;
  mapping: ColumnMapping;
}

export default function ImportPage() {
  const [importKind, setImportKind] = useState<ImportKind>('catalog');
  const [matchKey, setMatchKey] = useState<ImportMatchKey>('internalCode');
  const [headers, setHeaders] = useState<string[]>([]);
  const [rows, setRows] = useState<Record<string, unknown>[]>([]);
  const [mapping, setMapping] = useState<ColumnMapping>({});
  const [presets, setPresets] = useState<Preset[]>([]);
  const [presetName, setPresetName] = useState('');
  const [preview, setPreview] = useState<ImportPreviewReport | null>(null);
  const [confirmed, setConfirmed] = useState(false);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState('');
  const [error, setError] = useState('');
  const pendingOpRef = useRef<string | null>(null);

  async function loadPresets() {
    try {
      const res = await fetch('/api/import/inventory', { cache: 'no-store' });
      if (res.ok) {
        const data = await res.json();
        setPresets(data.presets ?? []);
      }
    } catch {}
  }

  useEffect(() => {
    void loadPresets();
  }, []);

  async function onFile(file: File) {
    setError('');
    setMessage('');
    setPreview(null);
    setConfirmed(false);
    const XLSX = await import('xlsx');
    const buf = await file.arrayBuffer();
    const wb = XLSX.read(buf);
    const ws = wb.Sheets[wb.SheetNames[0]];
    const parsed = XLSX.utils.sheet_to_json<Record<string, unknown>>(ws, { defval: '' });
    const cols = parsed.length > 0 ? Object.keys(parsed[0]) : [];
    setHeaders(cols);
    pendingOpRef.current = null;
    if (parsed.length > 2000) {
      setError(`Attention : ce fichier contient ${parsed.length} lignes. Seules les 2 000 premières ont été chargées.`);
    }
    setRows(parsed.slice(0, 2000));

    // Auto-suggest obvious mappings while keeping them editable by the manager
    const findCol = (patterns: RegExp[]) => cols.find((c) => patterns.some((p) => p.test(c))) ?? '';
    setMapping({
      internalCode: findCol([/^code/i, /ref/i, /sku/i, /internal/i]),
      barcode: findCol([/bar/i, /ean/i, /gtin/i]),
      name: findCol([/nom/i, /name/i, /produit/i, /libelle/i, /designation/i]),
      salePriceMinor: findCol([/prix/i, /price/i, /tarif/i]),
      unit: findCol([/unit/i]),
      quantityScale: findCol([/scale/i, /echelle/i]),
      initialQuantity: findCol([/qt/i, /quant/i, /stock/i]),
      unitCostMinor: findCol([/cout/i, /cost/i, /achat/i]),
      lotNumber: findCol([/lot/i]),
      expiryDate: findCol([/exp/i, /peremp/i, /dlc/i]),
    });
  }

  async function savePreset() {
    if (!presetName.trim()) {
      setError('Indique un nom pour enregistrer la correspondance de colonnes.');
      return;
    }
    setError('');
    const res = await fetch('/api/import/inventory', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        action: 'save_preset',
        presetName: presetName.trim(),
        importKind,
        matchKey,
        mapping,
      }),
    });
    if (!res.ok) {
      setError('Enregistrement du modèle de colonnes refusé.');
      return;
    }
    setMessage(`Correspondance « ${presetName.trim()} » enregistrée.`);
    setPresetName('');
    await loadPresets();
  }

  async function runPreview() {
    if (!rows.length) {
      setError('Charge d’abord un classeur Excel (.xlsx ou .csv).');
      return;
    }
    setBusy(true);
    setError('');
    setMessage('');
    setConfirmed(false);
    try {
      const res = await fetch('/api/import/inventory', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          action: 'preview',
          importKind,
          matchKey,
          mapping,
          rows,
        }),
      });
      const data = await res.json();
      if (!res.ok) {
        setError('Prévisualisation refusée. Vérifie ta connexion gérant et le fichier.');
        return;
      }
      setPreview(data.preview);
    } catch {
      setError('Connexion au serveur indisponible.');
    } finally {
      setBusy(false);
    }
  }

  async function commitImport() {
    if (!preview || !confirmed) return;
    setBusy(true);
    setError('');
    setMessage('');
    const operationId = pendingOpRef.current ?? crypto.randomUUID();
    pendingOpRef.current = operationId;
    try {
      const res = await fetch('/api/import/inventory', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          action: 'commit',
          confirmed: true,
          operationId,
          importKind,
          matchKey,
          mapping,
          rows,
        }),
      });
      const data = await res.json();
      if (!res.ok) {
        if (res.status >= 400 && res.status < 500) {
          pendingOpRef.current = null;
        }
        setError('Import refusé. Aucune donnée n’a été écrite.');
        return;
      }
      pendingOpRef.current = null;
      setPreview(data.report);
      setConfirmed(false);
      setMessage(
        `Import terminé : ${data.createdCount} création(s), ${data.updatedCount} mise(s) à jour, ${data.skippedCount} ignorée(s) (doublons/ambiguïtés), ${data.rejectedCount} rejet(s).`
      );
    } catch {
      setError('Connexion interrompue pendant l’import.');
    } finally {
      setBusy(false);
    }
  }

  function downloadRejectsCsv() {
    if (!preview) return;
    const issues = preview.rows.filter((r) => r.action === 'rejected' || r.action === 'ambiguous');
    const lines = [
      'ligne;statut;code_interne;code_barres;nom;motif',
      ...issues.map((r) =>
        [
          escapeCsvCell(r.rowIndex, ';'),
          escapeCsvCell(r.action, ';'),
          escapeCsvCell(r.internalCode ?? '', ';'),
          escapeCsvCell(r.barcode ?? '', ';'),
          escapeCsvCell(r.name ?? '', ';'),
          escapeCsvCell(r.reason ?? '', ';'),
        ].join(';')
      ),
    ];
    const blob = new Blob([lines.join('\n')], { type: 'text/csv;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `rapport-rejets-${importKind}.csv`;
    a.click();
    URL.revokeObjectURL(url);
  }

  const fields: Array<{ key: keyof ColumnMapping; label: string }> =
    importKind === 'catalog'
      ? [
          { key: 'internalCode', label: 'Code interne *' },
          { key: 'barcode', label: 'Code-barres' },
          { key: 'name', label: 'Nom du produit *' },
          { key: 'salePriceMinor', label: 'Prix de vente (Ar) *' },
          { key: 'unit', label: 'Unité' },
          { key: 'quantityScale', label: 'Échelle quantité' },
        ]
      : [
          { key: 'internalCode', label: 'Code interne (clé)' },
          { key: 'barcode', label: 'Code-barres (clé)' },
          { key: 'initialQuantity', label: 'Quantité initiale *' },
          { key: 'unitCostMinor', label: 'Coût unitaire (Ar)' },
          { key: 'lotNumber', label: 'N° de lot' },
          { key: 'expiryDate', label: 'Péremption (AAAA-MM-JJ)' },
        ];

  return (
    <main className="mx-auto min-h-dvh max-w-5xl px-6 pt-10 safe-main">
      <header className="flex flex-wrap items-end justify-between gap-4">
        <div>
          <p className="mono-label">Lot 6 · Import guidé &amp; idempotent</p>
          <h1 className="display-2 mt-2">Import Excel guidé</h1>
        </div>
        <a href="/stock" className="btn-ghost !px-4 !py-2 text-xs">
          ← Stock
        </a>
      </header>

      <section className="mt-6 card p-6 space-y-4">
        <div className="flex flex-wrap gap-3">
          <button
            type="button"
            onClick={() => {
              setImportKind('catalog');
              setPreview(null);
            }}
            className={importKind === 'catalog' ? 'btn-primary !px-4 !py-2 text-xs' : 'btn-ghost !px-4 !py-2 text-xs'}
          >
            1. Catalogue produits
          </button>
          <button
            type="button"
            onClick={() => {
              setImportKind('initial_stock');
              setPreview(null);
            }}
            className={importKind === 'initial_stock' ? 'btn-primary !px-4 !py-2 text-xs' : 'btn-ghost !px-4 !py-2 text-xs'}
          >
            2. Stock initial (séparé)
          </button>
        </div>

        <p className="text-xs text-ink-mute">
          Le catalogue et le stock initial sont importés séparément. Les lignes ambiguës (clé absente ou multiple) sont signalées et jamais fusionnées automatiquement.
        </p>

        <div className="flex flex-wrap items-center gap-4">
          <div>
            <label htmlFor="excel-file" className="block text-xs font-semibold text-ink-mute">
              Classeur (.xlsx ou .csv)
            </label>
            <input
              id="excel-file"
              type="file"
              accept=".xlsx,.xls,.csv"
              onChange={(e) => e.target.files?.[0] && void onFile(e.target.files[0])}
              className="mt-1 text-xs"
            />
          </div>
          <div>
            <label htmlFor="match-key" className="block text-xs font-semibold text-ink-mute">
              Clé de rapprochement
            </label>
            <select
              id="match-key"
              value={matchKey}
              onChange={(e) => setMatchKey(e.target.value as ImportMatchKey)}
              className="input mt-1 !py-2"
            >
              <option value="internalCode">Code interne</option>
              <option value="barcode">Code-barres</option>
            </select>
          </div>
          {presets.filter((p) => p.importKind === importKind).length > 0 && (
            <div>
              <label htmlFor="load-preset" className="block text-xs font-semibold text-ink-mute">
                Charger un modèle sauvegardé
              </label>
              <select
                id="load-preset"
                defaultValue=""
                onChange={(e) => {
                  const found = presets.find((p) => p.id === e.target.value);
                  if (found) {
                    setMatchKey(found.matchKey);
                    setMapping(found.mapping);
                    setMessage(`Modèle « ${found.name} » appliqué.`);
                  }
                }}
                className="input mt-1 !py-2"
              >
                <option value="">Choisir un modèle…</option>
                {presets
                  .filter((p) => p.importKind === importKind)
                  .map((p) => (
                    <option key={p.id} value={p.id}>
                      {p.name}
                    </option>
                  ))}
              </select>
            </div>
          )}
        </div>

        {headers.length > 0 && (
          <div className="border-t border-black/[0.06] pt-4 space-y-3">
            <p className="text-xs font-semibold text-ink">
              Association des colonnes ({rows.length} ligne{rows.length > 1 ? 's' : ''} détectée{rows.length > 1 ? 's' : ''})
            </p>
            <div className="grid gap-3 sm:grid-cols-2 md:grid-cols-3">
              {fields.map((f) => (
                <div key={f.key}>
                  <label className="block text-[11px] font-semibold text-ink-mute">{f.label}</label>
                  <select
                    value={mapping[f.key] ?? ''}
                    onChange={(e) => setMapping((prev) => ({ ...prev, [f.key]: e.target.value }))}
                    className="input mt-1 !py-2 text-xs"
                  >
                    <option value="">— Non associée —</option>
                    {headers.map((h) => (
                      <option key={h} value={h}>
                        {h}
                      </option>
                    ))}
                  </select>
                </div>
              ))}
            </div>

            <div className="flex flex-wrap items-center gap-2 pt-2">
              <input
                value={presetName}
                onChange={(e) => setPresetName(e.target.value)}
                placeholder="Nom de la correspondance…"
                className="input !w-60 !py-2 text-xs"
              />
              <button type="button" onClick={savePreset} className="btn-ghost !px-4 !py-2 text-xs">
                Sauvegarder correspondance
              </button>
              <button
                type="button"
                disabled={busy}
                onClick={runPreview}
                className="btn-primary !px-5 !py-2 text-xs"
              >
                {busy ? 'Analyse…' : 'Prévisualiser l’import'}
              </button>
            </div>
          </div>
        )}
      </section>

      {error && (
        <p role="alert" className="mt-4 rounded-xl bg-red-50 p-4 text-sm text-red-900">
          {error}
        </p>
      )}
      {message && (
        <p role="status" className="mt-4 rounded-xl bg-emerald-50 p-4 text-sm text-emerald-900">
          {message}
        </p>
      )}

      {preview && (
        <section className="mt-6 card p-6 space-y-4">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <h2 className="font-display text-lg font-semibold">Aperçu avant écriture</h2>
            {(preview.summary.rejected > 0 || preview.summary.ambiguous > 0) && (
              <button type="button" onClick={downloadRejectsCsv} className="btn-ghost !px-4 !py-2 text-xs">
                Télécharger rapport rejets/ambiguïtés (CSV)
              </button>
            )}
          </div>

          <div className="grid grid-cols-2 gap-2 sm:grid-cols-5 text-center text-xs">
            <div className="rounded-xl bg-emerald-50 p-3">
              <div className="num text-lg font-bold text-emerald-900">{preview.summary.create}</div>
              <div>Créations</div>
            </div>
            <div className="rounded-xl bg-blue-50 p-3">
              <div className="num text-lg font-bold text-blue-900">{preview.summary.update}</div>
              <div>Mises à jour</div>
            </div>
            <div className="rounded-xl bg-gray-100 p-3">
              <div className="num text-lg font-bold text-gray-800">{preview.summary.duplicate}</div>
              <div>Doublons</div>
            </div>
            <div className="rounded-xl bg-amber-50 p-3">
              <div className="num text-lg font-bold text-amber-900">{preview.summary.ambiguous}</div>
              <div>Ambiguïtés</div>
            </div>
            <div className="rounded-xl bg-red-50 p-3">
              <div className="num text-lg font-bold text-red-900">{preview.summary.rejected}</div>
              <div>Rejets</div>
            </div>
          </div>

          <div className="max-h-72 overflow-y-auto rounded-xl border border-black/[0.06]">
            <table className="w-full text-left text-xs">
              <thead className="bg-paper text-[11px] uppercase text-ink-mute">
                <tr>
                  <th className="p-2">Ligne</th>
                  <th className="p-2">Action</th>
                  <th className="p-2">Clé / Nom</th>
                  <th className="p-2">Détail</th>
                </tr>
              </thead>
              <tbody>
                {preview.rows.slice(0, 100).map((r) => (
                  <tr key={r.rowIndex} className="border-t border-black/[0.04]">
                    <td className="num p-2">{r.rowIndex}</td>
                    <td className="p-2 font-semibold">{r.action}</td>
                    <td className="p-2">
                      {r.internalCode || r.barcode || '—'} {r.name ? `· ${r.name}` : ''}
                    </td>
                    <td className="p-2 text-ink-mute">{r.reason ?? 'Prêt'}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>

          <div className="flex flex-wrap items-center justify-between gap-3 border-t border-black/[0.06] pt-4">
            <label className="inline-flex items-center gap-2 text-xs font-medium">
              <input
                type="checkbox"
                checked={confirmed}
                onChange={(e) => setConfirmed(e.target.checked)}
              />
              Je confirme l’application des lignes valides ({preview.summary.create + preview.summary.update}) sans fusionner les lignes ambiguës.
            </label>
            <button
              type="button"
              disabled={!confirmed || busy || preview.summary.create + preview.summary.update === 0}
              onClick={commitImport}
              className="btn-primary !px-5 !py-2 text-xs disabled:opacity-40"
            >
              {busy ? 'Import…' : 'Confirmer et importer'}
            </button>
          </div>
        </section>
      )}
      <BottomNav />
    </main>
  );
}
