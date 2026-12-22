import { normalizeBarcode } from '../domain/barcode';

export type ImportKind = 'catalog' | 'initial_stock';
export type ImportMatchKey = 'internalCode' | 'barcode';

export interface ColumnMapping {
  internalCode?: string;
  barcode?: string;
  name?: string;
  salePriceMinor?: string;
  unit?: string;
  quantityScale?: string;
  initialQuantity?: string;
  unitCostMinor?: string;
  lotNumber?: string;
  expiryDate?: string;
}

export interface ExistingProductRef {
  id: string;
  internalCode: string;
  name: string;
  salePriceMinor: number;
  unit?: string;
  quantityScale: number;
  barcodes: string[];
  hasInitialStock: boolean;
}

export type RowAction = 'create' | 'update' | 'duplicate' | 'ambiguous' | 'rejected';

export interface AnalyzedImportRow {
  rowIndex: number; // 1-based data row index
  action: RowAction;
  reason?: string;
  matchedProductId?: string;
  internalCode?: string;
  barcode?: string;
  name?: string;
  salePriceMinor?: number;
  unit?: string;
  quantityScale?: number;
  initialQuantityScaled?: number;
  unitCostMinor?: number;
  lotNumber?: string | null;
  expiryDate?: string | null;
}

export interface ImportPreviewReport {
  importKind: ImportKind;
  matchKey: ImportMatchKey;
  summary: {
    total: number;
    create: number;
    update: number;
    duplicate: number;
    ambiguous: number;
    rejected: number;
  };
  rows: AnalyzedImportRow[];
}

function readCell(raw: Record<string, unknown>, col?: string): string {
  if (!col) return '';
  const val = raw[col];
  if (val == null) return '';
  return String(val).trim();
}

function parseNonNegInt(text: string): number | null {
  if (!text) return null;
  const cleaned = text.replace(/\s+/g, '').replace(',', '.');
  const num = Number(cleaned);
  if (!Number.isFinite(num) || num < 0 || !Number.isInteger(num) || num > 2147483647) return null;
  return num;
}

function parsePositiveDecimal(text: string): number | null {
  if (!text) return null;
  const cleaned = text.replace(/\s+/g, '').replace(',', '.');
  const num = Number(cleaned);
  if (!Number.isFinite(num) || num <= 0) return null;
  return num;
}

export function analyzeImportRows(params: {
  importKind: ImportKind;
  matchKey: ImportMatchKey;
  mapping: ColumnMapping;
  rawRows: Record<string, unknown>[];
  existingProducts: ExistingProductRef[];
}): ImportPreviewReport {
  const { importKind, matchKey, mapping, rawRows, existingProducts } = params;

  const byInternalCode = new Map<string, ExistingProductRef[]>();
  const byBarcode = new Map<string, ExistingProductRef[]>();

  for (const prod of existingProducts) {
    const codeKey = prod.internalCode.toLowerCase();
    byInternalCode.set(codeKey, [...(byInternalCode.get(codeKey) ?? []), prod]);
    for (const bc of prod.barcodes) {
      const norm = normalizeBarcode(bc);
      if (norm) byBarcode.set(norm, [...(byBarcode.get(norm) ?? []), prod]);
    }
  }

  const seenKeysInFile = new Set<string>();
  const seenInternalCodesInFile = new Set<string>();
  const seenBarcodesInFile = new Set<string>();
  const analyzed: AnalyzedImportRow[] = [];

  for (let i = 0; i < rawRows.length; i++) {
    const raw = rawRows[i] ?? {};
    const rowIndex = i + 1;
    const internalCode = readCell(raw, mapping.internalCode);
    const barcodeRaw = readCell(raw, mapping.barcode);
    const barcode = barcodeRaw ? normalizeBarcode(barcodeRaw) : '';
    const name = readCell(raw, mapping.name);

    const keyVal = matchKey === 'barcode' ? barcode : internalCode.toLowerCase();
    if (!keyVal) {
      analyzed.push({
        rowIndex,
        action: 'ambiguous',
        reason:
          matchKey === 'barcode'
            ? 'Clé de rapprochement manquante (code-barres vide) : ligne ambiguë.'
            : 'Clé de rapprochement manquante (code interne vide) : ligne ambiguë.',
        internalCode,
        barcode,
        name,
      });
      continue;
    }

    if (seenKeysInFile.has(keyVal)) {
      analyzed.push({
        rowIndex,
        action: 'duplicate',
        reason: `Doublon dans le fichier pour la clé « ${matchKey === 'barcode' ? barcode : internalCode} ».`,
        internalCode,
        barcode,
        name,
      });
      continue;
    }
    seenKeysInFile.add(keyVal);

    const matches =
      matchKey === 'barcode'
        ? (byBarcode.get(barcode) ?? [])
        : (byInternalCode.get(internalCode.toLowerCase()) ?? []);

    if (matches.length > 1) {
      analyzed.push({
        rowIndex,
        action: 'ambiguous',
        reason: `Plusieurs produits existants correspondent à cette clé (${matches.length}) : aucune fusion automatique.`,
        internalCode,
        barcode,
        name,
      });
      continue;
    }

    const matched = matches.length === 1 ? matches[0] : null;

    if (importKind === 'catalog') {
      const priceStr = readCell(raw, mapping.salePriceMinor);
      const price = parseNonNegInt(priceStr);
      const unit = readCell(raw, mapping.unit) || 'pcs';
      const scaleStr = readCell(raw, mapping.quantityScale);
      const quantityScale = scaleStr ? parseNonNegInt(scaleStr) : 1000;

      if (!name || name.length > 150) {
        analyzed.push({
          rowIndex,
          action: 'rejected',
          reason: 'Nom de produit manquant ou trop long.',
          internalCode,
          barcode,
          name,
        });
        continue;
      }
      if (!internalCode || internalCode.length > 100) {
        analyzed.push({
          rowIndex,
          action: 'rejected',
          reason: 'Code interne obligatoire pour le catalogue.',
          internalCode,
          barcode,
          name,
        });
        continue;
      }
      if (price == null) {
        analyzed.push({
          rowIndex,
          action: 'rejected',
          reason: `Prix de vente invalide (« ${priceStr} »).`,
          internalCode,
          barcode,
          name,
        });
        continue;
      }
      if (quantityScale == null || quantityScale <= 0 || quantityScale > 1000000) {
        analyzed.push({
          rowIndex,
          action: 'rejected',
          reason: 'Échelle de quantité invalide.',
          internalCode,
          barcode,
          name,
        });
        continue;
      }

      if (matched) {
        if (
          matchKey === 'barcode' &&
          internalCode &&
          byInternalCode.has(internalCode.toLowerCase()) &&
          !byInternalCode.get(internalCode.toLowerCase())!.some((p) => p.id === matched.id)
        ) {
          analyzed.push({
            rowIndex,
            action: 'rejected',
            reason: `Code interne « ${internalCode} » déjà utilisé par un autre produit.`,
            internalCode,
            barcode,
            name,
          });
          continue;
        }
        const normalizedExistingBarcodes = matched.barcodes.map((b) => normalizeBarcode(b));
        const unchanged =
          matched.name === name &&
          matched.salePriceMinor === price &&
          (matched.unit == null || matched.unit === unit) &&
          matched.quantityScale === quantityScale &&
          (!barcode || normalizedExistingBarcodes.includes(barcode));
        analyzed.push({
          rowIndex,
          action: unchanged ? 'duplicate' : 'update',
          reason: unchanged ? 'Produit déjà à jour (aucune modification).' : undefined,
          matchedProductId: matched.id,
          internalCode,
          barcode,
          name,
          salePriceMinor: price,
          unit,
          quantityScale,
        });
      } else {
        const lowerCode = internalCode.toLowerCase();
        if (seenInternalCodesInFile.has(lowerCode)) {
          analyzed.push({
            rowIndex,
            action: 'duplicate',
            reason: `Doublon de code interne dans le fichier (« ${internalCode} »).`,
            internalCode,
            barcode,
            name,
          });
          continue;
        }
        if (byInternalCode.has(lowerCode)) {
          analyzed.push({
            rowIndex,
            action: 'rejected',
            reason: `Code interne « ${internalCode} » déjà existant dans le catalogue.`,
            internalCode,
            barcode,
            name,
          });
          continue;
        }
        if (barcode && (seenBarcodesInFile.has(barcode) || byBarcode.has(barcode))) {
          analyzed.push({
            rowIndex,
            action: 'rejected',
            reason: `Code-barres « ${barcode} » déjà utilisé par un autre produit.`,
            internalCode,
            barcode,
            name,
          });
          continue;
        }
        seenInternalCodesInFile.add(lowerCode);
        if (barcode) seenBarcodesInFile.add(barcode);
        analyzed.push({
          rowIndex,
          action: 'create',
          internalCode,
          barcode,
          name,
          salePriceMinor: price,
          unit,
          quantityScale,
        });
      }
    } else {
      // initial_stock mode: never creates catalog items silently, never duplicates initial stock!
      if (!matched) {
        analyzed.push({
          rowIndex,
          action: 'rejected',
          reason: 'Produit introuvable dans le catalogue : importer d’abord le catalogue.',
          internalCode,
          barcode,
          name,
        });
        continue;
      }
      if (matched.hasInitialStock) {
        analyzed.push({
          rowIndex,
          action: 'duplicate',
          reason: 'Stock initial déjà importé pour ce produit (non dupliqué).',
          matchedProductId: matched.id,
          internalCode: matched.internalCode,
          barcode,
          name: matched.name,
        });
        continue;
      }

      const qtyStr = readCell(raw, mapping.initialQuantity);
      const qtyDec = parsePositiveDecimal(qtyStr);
      if (qtyDec == null) {
        analyzed.push({
          rowIndex,
          action: 'rejected',
          reason: `Quantité initiale invalide (« ${qtyStr} »).`,
          matchedProductId: matched.id,
          internalCode: matched.internalCode,
          name: matched.name,
        });
        continue;
      }
      const initialQuantityScaled = Math.round(qtyDec * matched.quantityScale);
      if (!Number.isSafeInteger(initialQuantityScaled) || initialQuantityScaled <= 0 || initialQuantityScaled > 2147483647) {
        analyzed.push({
          rowIndex,
          action: 'rejected',
          reason: 'Quantité initiale hors bornes.',
          matchedProductId: matched.id,
          internalCode: matched.internalCode,
          name: matched.name,
        });
        continue;
      }

      const costStr = readCell(raw, mapping.unitCostMinor);
      const unitCostMinor = costStr ? parseNonNegInt(costStr) : 0;
      if (unitCostMinor == null) {
        analyzed.push({
          rowIndex,
          action: 'rejected',
          reason: `Coût unitaire invalide (« ${costStr} »).`,
          matchedProductId: matched.id,
          internalCode: matched.internalCode,
          name: matched.name,
        });
        continue;
      }

      const lotNumber = readCell(raw, mapping.lotNumber) || 'STOCK-INITIAL';
      const expiryRaw = readCell(raw, mapping.expiryDate);
      let expiryDate: string | null = null;
      if (expiryRaw) {
        if (
          !/^\d{4}-\d{2}-\d{2}$/.test(expiryRaw) ||
          Number.isNaN(Date.parse(expiryRaw)) ||
          new Date(expiryRaw).toISOString().slice(0, 10) !== expiryRaw
        ) {
          analyzed.push({
            rowIndex,
            action: 'rejected',
            reason: `Date de péremption invalide (« ${expiryRaw} », attendu AAAA-MM-JJ).`,
            matchedProductId: matched.id,
            internalCode: matched.internalCode,
            name: matched.name,
          });
          continue;
        }
        expiryDate = expiryRaw;
      }

      analyzed.push({
        rowIndex,
        action: 'create',
        matchedProductId: matched.id,
        internalCode: matched.internalCode,
        barcode,
        name: matched.name,
        initialQuantityScaled,
        unitCostMinor,
        lotNumber,
        expiryDate,
      });
    }
  }

  const summary = {
    total: analyzed.length,
    create: analyzed.filter((r) => r.action === 'create').length,
    update: analyzed.filter((r) => r.action === 'update').length,
    duplicate: analyzed.filter((r) => r.action === 'duplicate').length,
    ambiguous: analyzed.filter((r) => r.action === 'ambiguous').length,
    rejected: analyzed.filter((r) => r.action === 'rejected').length,
  };

  return { importKind, matchKey, summary, rows: analyzed };
}
