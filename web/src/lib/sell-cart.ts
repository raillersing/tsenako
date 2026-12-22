export interface SellProduct {
  id: string;
  name: string;
  salePriceMinor: number;
  internalCode: string;
}

export interface CartLine {
  product: SellProduct;
  qty: number;
}

export interface PendingSale {
  operationId: string;
  lines: CartLine[];
  storeId?: string;
}

const DRAFT_CART_PREFIX = 'tsenako_sell_cart_v1:';
const PENDING_SALE_PREFIX = 'tsenako_pending_sale_v1:';
const LEGACY_PENDING_SALE_KEY = 'tsenako_pending_sale';

export function addProductToCart(cart: CartLine[], product: SellProduct): CartLine[] {
  const index = cart.findIndex((line) => line.product.id === product.id);
  if (index >= 0) {
    return cart.map((line, i) => (i === index ? { ...line, qty: line.qty + 1 } : line));
  }
  return [...cart, { product, qty: 1 }];
}

export function incrementCartLine(cart: CartLine[], productId: string): CartLine[] {
  return cart.map((line) =>
    line.product.id === productId ? { ...line, qty: line.qty + 1 } : line
  );
}

export function decrementCartLine(cart: CartLine[], productId: string): CartLine[] {
  return cart.map((line) =>
    line.product.id === productId && line.qty > 1 ? { ...line, qty: line.qty - 1 } : line
  );
}

export function removeCartLine(cart: CartLine[], productId: string): CartLine[] {
  return cart.filter((line) => line.product.id !== productId);
}

export function getCartSummary(cart: CartLine[]): { count: number; total: number } {
  let count = 0;
  let total = 0;
  for (const line of cart) {
    count += line.qty;
    total += line.product.salePriceMinor * line.qty;
  }
  return { count, total };
}

export function filterProducts(products: SellProduct[], query: string): SellProduct[] {
  const normalized = query.trim().toLowerCase();
  if (!normalized) return products;
  return products.filter(
    (p) =>
      p.name.toLowerCase().includes(normalized) ||
      p.internalCode.toLowerCase().includes(normalized)
  );
}

function isValidProduct(value: unknown): value is SellProduct {
  if (!value || typeof value !== 'object') return false;
  const p = value as Record<string, unknown>;
  return (
    typeof p.id === 'string' &&
    p.id.length > 0 &&
    typeof p.name === 'string' &&
    typeof p.internalCode === 'string' &&
    typeof p.salePriceMinor === 'number' &&
    Number.isSafeInteger(p.salePriceMinor) &&
    p.salePriceMinor >= 0
  );
}

function parseCartLines(value: unknown): CartLine[] | null {
  if (!Array.isArray(value)) return null;
  const lines: CartLine[] = [];
  for (const item of value) {
    if (!item || typeof item !== 'object') return null;
    const raw = item as Record<string, unknown>;
    if (
      !isValidProduct(raw.product) ||
      typeof raw.qty !== 'number' ||
      !Number.isSafeInteger(raw.qty) ||
      raw.qty < 1
    ) {
      return null;
    }
    lines.push({
      product: {
        id: raw.product.id,
        name: raw.product.name,
        internalCode: raw.product.internalCode,
        salePriceMinor: raw.product.salePriceMinor,
      },
      qty: raw.qty,
    });
  }
  return lines;
}

export function draftCartStorageKey(storeId: string): string {
  return `${DRAFT_CART_PREFIX}${storeId}`;
}

export function pendingSaleStorageKey(storeId: string): string {
  return `${PENDING_SALE_PREFIX}${storeId}`;
}

export function loadDraftCart(storage: Storage, storeId: string | null): CartLine[] {
  if (!storeId) return [];
  try {
    const raw = storage.getItem(draftCartStorageKey(storeId));
    if (!raw) return [];
    const parsed = parseCartLines(JSON.parse(raw));
    if (!parsed || parsed.length === 0) {
      storage.removeItem(draftCartStorageKey(storeId));
      return [];
    }
    return parsed;
  } catch {
    try {
      storage.removeItem(draftCartStorageKey(storeId));
    } catch {}
    return [];
  }
}

export function saveDraftCart(storage: Storage, storeId: string | null, lines: CartLine[]): void {
  if (!storeId) return;
  const key = draftCartStorageKey(storeId);
  try {
    if (lines.length === 0) {
      storage.removeItem(key);
    } else {
      storage.setItem(key, JSON.stringify(lines));
    }
  } catch {}
}

export function clearDraftCart(storage: Storage, storeId: string | null): void {
  if (!storeId) return;
  try {
    storage.removeItem(draftCartStorageKey(storeId));
  } catch {}
}

export function loadPendingSale(storage: Storage, storeId: string | null): PendingSale | null {
  if (!storeId) return null;
  try {
    const raw = storage.getItem(pendingSaleStorageKey(storeId));
    if (raw) {
      const saved = JSON.parse(raw);
      const lines = parseCartLines(saved?.lines);
      if (saved && typeof saved.operationId === 'string' && lines && lines.length > 0) {
        return { operationId: saved.operationId, lines, storeId };
      }
    }
    const legacyRaw = storage.getItem(LEGACY_PENDING_SALE_KEY);
    if (legacyRaw) {
      const saved = JSON.parse(legacyRaw);
      const lines = parseCartLines(saved?.lines);
      if (
        saved &&
        typeof saved.operationId === 'string' &&
        lines &&
        lines.length > 0 &&
        (!saved.storeId || saved.storeId === storeId)
      ) {
        return { operationId: saved.operationId, lines, storeId };
      }
    }
  } catch {
    return null;
  }
  return null;
}

export function savePendingSale(storage: Storage, storeId: string | null, pending: PendingSale): void {
  const key = storeId ? pendingSaleStorageKey(storeId) : LEGACY_PENDING_SALE_KEY;
  try {
    storage.setItem(key, JSON.stringify({ ...pending, ...(storeId ? { storeId } : {}) }));
  } catch {}
}

export function clearPendingSale(storage: Storage, storeId: string | null): void {
  if (storeId) {
    storage.removeItem(pendingSaleStorageKey(storeId));
  }
  try {
    const legacyRaw = storage.getItem(LEGACY_PENDING_SALE_KEY);
    if (legacyRaw) {
      const saved = JSON.parse(legacyRaw);
      if (!saved?.storeId || !storeId || saved.storeId === storeId) {
        storage.removeItem(LEGACY_PENDING_SALE_KEY);
      }
    }
  } catch {
    storage.removeItem(LEGACY_PENDING_SALE_KEY);
  }
}
