import { describe, expect, it } from 'vitest';
import {
  addProductToCart,
  clearDraftCart,
  clearPendingSale,
  decrementCartLine,
  filterProducts,
  getCartSummary,
  incrementCartLine,
  loadDraftCart,
  loadPendingSale,
  removeCartLine,
  saveDraftCart,
  savePendingSale,
  type SellProduct,
} from '../src/lib/sell-cart';

function memoryStorage(): Storage {
  const data = new Map<string, string>();
  return {
    get length() {
      return data.size;
    },
    clear() {
      data.clear();
    },
    getItem(key: string) {
      return data.has(key) ? data.get(key)! : null;
    },
    key(index: number) {
      return [...data.keys()][index] ?? null;
    },
    removeItem(key: string) {
      data.delete(key);
    },
    setItem(key: string, value: string) {
      data.set(key, String(value));
    },
  };
}

const prodA: SellProduct = { id: 'a', name: 'Riz Makalioka 1kg', salePriceMinor: 4500, internalCode: 'RIZ-01' };
const prodB: SellProduct = { id: 'b', name: 'Huile 1L', salePriceMinor: 9000, internalCode: 'HUI-02' };

describe('sell cart mutations', () => {
  it('supports adding 2x A and 1x B, decrementing A to 1, keeping qty >= 1 on minus, then removing A explicitly', () => {
    let cart = addProductToCart([], prodA);
    cart = addProductToCart(cart, prodA);
    cart = addProductToCart(cart, prodB);
    expect(getCartSummary(cart)).toEqual({ count: 3, total: 18000 });

    cart = decrementCartLine(cart, prodA.id);
    expect(cart.find((l) => l.product.id === prodA.id)?.qty).toBe(1);
    expect(getCartSummary(cart)).toEqual({ count: 2, total: 13500 });

    // Decrement at 1 unit must keep 1 unit so removal stays explicit.
    cart = decrementCartLine(cart, prodA.id);
    expect(cart.find((l) => l.product.id === prodA.id)?.qty).toBe(1);
    expect(getCartSummary(cart)).toEqual({ count: 2, total: 13500 });

    cart = removeCartLine(cart, prodA.id);
    expect(cart).toEqual([{ product: prodB, qty: 1 }]);
    expect(getCartSummary(cart)).toEqual({ count: 1, total: 9000 });

    cart = incrementCartLine(cart, prodB.id);
    expect(getCartSummary(cart)).toEqual({ count: 2, total: 18000 });
  });
});

describe('sell product filtering', () => {
  it('filters by name or internal code case-insensitively and handles missing terms', () => {
    expect(filterProducts([prodA, prodB], '')).toEqual([prodA, prodB]);
    expect(filterProducts([prodA, prodB], '   ')).toEqual([prodA, prodB]);
    expect(filterProducts([prodA, prodB], 'makalioka')).toEqual([prodA]);
    expect(filterProducts([prodA, prodB], 'hui-02')).toEqual([prodB]);
    expect(filterProducts([prodA, prodB], 'introuvable')).toEqual([]);
  });
});

describe('sell cart browser persistence and store isolation', () => {
  it('isolates draft carts per store and never restores emptied or cleared carts', () => {
    const storage = memoryStorage();
    const linesA = addProductToCart(addProductToCart([], prodA), prodB);
    saveDraftCart(storage, 'store-a', linesA);

    expect(loadDraftCart(storage, 'store-a')).toEqual(linesA);
    expect(loadDraftCart(storage, 'store-b')).toEqual([]);
    expect(loadDraftCart(storage, null)).toEqual([]);

    // Emptying removes the entry so it is not restored.
    saveDraftCart(storage, 'store-a', []);
    expect(loadDraftCart(storage, 'store-a')).toEqual([]);

    // Explicit clear after payment removes the entry.
    saveDraftCart(storage, 'store-a', linesA);
    clearDraftCart(storage, 'store-a');
    expect(loadDraftCart(storage, 'store-a')).toEqual([]);
  });

  it('ignores corrupted storage entries safely', () => {
    const storage = memoryStorage();
    storage.setItem('tsenako_sell_cart_v1:store-a', '{bad json');
    expect(loadDraftCart(storage, 'store-a')).toEqual([]);
    storage.setItem('tsenako_sell_cart_v1:store-a', JSON.stringify([{ product: prodA, qty: 0 }]));
    expect(loadDraftCart(storage, 'store-a')).toEqual([]);
  });

  it('isolates pending sales per store and clears them cleanly', () => {
    const storage = memoryStorage();
    const lines = addProductToCart([], prodA);
    savePendingSale(storage, 'store-a', { operationId: 'op-1', lines });

    expect(loadPendingSale(storage, 'store-a')).toEqual({ operationId: 'op-1', lines, storeId: 'store-a' });
    expect(loadPendingSale(storage, 'store-b')).toBeNull();
    expect(loadPendingSale(storage, null)).toBeNull();

    clearPendingSale(storage, 'store-a');
    expect(loadPendingSale(storage, 'store-a')).toBeNull();
  });
});
