'use client';

import { useCallback, useEffect, useRef, useState } from 'react';
import { Money } from '@/domain/money';
import { BottomNav } from '@/components/BottomNav';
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
  type CartLine,
  type SellProduct,
} from '@/lib/sell-cart';

type CatalogStatus = 'loading' | 'ready' | 'error';
type CatalogErrorKind = 'unauthorized' | 'network' | null;

export function SellClient({ storeId }: { storeId: string | null }) {
  const [query, setQuery] = useState('');
  const [products, setProducts] = useState<SellProduct[]>([]);
  const [catalogStatus, setCatalogStatus] = useState<CatalogStatus>('loading');
  const [catalogErrorKind, setCatalogErrorKind] = useState<CatalogErrorKind>(null);
  const [cart, setCart] = useState<CartLine[]>([]);
  const [paid, setPaid] = useState<string | null>(null);
  const [paymentError, setPaymentError] = useState('');
  const [paying, setPaying] = useState(false);
  const [uncertain, setUncertain] = useState(false);

  const pendingOperation = useRef<string | null>(null);
  const cartRef = useRef<CartLine[]>([]);
  const searchInputRef = useRef<HTMLInputElement | null>(null);

  const cartLocked = paying || uncertain;

  const commitCart = useCallback(
    (updater: (current: CartLine[]) => CartLine[]) => {
      const next = updater(cartRef.current);
      cartRef.current = next;
      setCart(next);
      if (storeId && typeof window !== 'undefined') {
        saveDraftCart(window.localStorage, storeId, next);
      }
    },
    [storeId]
  );

  // Restore store-isolated pending sale or draft cart on mount / store change.
  useEffect(() => {
    pendingOperation.current = null;
    setUncertain(false);
    setPaymentError('');
    setPaid(null);

    if (!storeId) {
      cartRef.current = [];
      setCart([]);
      return;
    }

    try {
      const pending = loadPendingSale(window.localStorage, storeId);
      if (pending) {
        pendingOperation.current = pending.operationId;
        cartRef.current = pending.lines;
        setCart(pending.lines);
        setUncertain(true);
        setPaymentError('Une vente précédente attend sa confirmation. Réessaie sans modifier le panier.');
        return;
      }
    } catch {
      setPaymentError('Impossible de lire la vente en attente sur cet appareil.');
    }

    const restored = loadDraftCart(window.localStorage, storeId);
    cartRef.current = restored;
    setCart(restored);
  }, [storeId]);

  const loadCatalog = useCallback(async (search = '') => {
    setCatalogStatus('loading');
    setCatalogErrorKind(null);
    try {
      const trimmed = search.trim();
      const url = trimmed
        ? `/api/products?limit=200&q=${encodeURIComponent(trimmed)}`
        : '/api/products?limit=200';
      const response = await fetch(url, { cache: 'no-store' });
      if (response.status === 401 || response.status === 403) {
        setProducts([]);
        setCatalogStatus('error');
        setCatalogErrorKind('unauthorized');
        return;
      }
      if (!response.ok) {
        setProducts([]);
        setCatalogStatus('error');
        setCatalogErrorKind('network');
        return;
      }
      const list = await response.json();
      if (!Array.isArray(list)) {
        setProducts([]);
        setCatalogStatus('error');
        setCatalogErrorKind('network');
        return;
      }
      setProducts(
        list.map((p: any) => ({
          id: p.id,
          name: p.name,
          salePriceMinor: p.salePriceMinor,
          internalCode: p.internalCode,
        }))
      );
      setCatalogStatus('ready');
    } catch {
      setProducts([]);
      setCatalogStatus('error');
      setCatalogErrorKind('network');
    }
  }, []);

  useEffect(() => {
    const timer = setTimeout(() => {
      void loadCatalog(query);
    }, query.trim() ? 180 : 0);
    return () => clearTimeout(timer);
  }, [loadCatalog, query]);

  const filtered = query.trim() ? products : filterProducts(products, query);
  const { count, total } = getCartSummary(cart);

  function handleAddProduct(product: SellProduct) {
    if (cartLocked) return;
    setPaid(null);
    setPaymentError('');
    commitCart((current) => addProductToCart(current, product));
  }

  function handleIncrement(productId: string) {
    if (cartLocked) return;
    setPaymentError('');
    commitCart((current) => incrementCartLine(current, productId));
  }

  function handleDecrement(productId: string) {
    if (cartLocked) return;
    setPaymentError('');
    commitCart((current) => decrementCartLine(current, productId));
  }

  function handleRemove(productId: string) {
    if (cartLocked) return;
    setPaymentError('');
    commitCart((current) => removeCartLine(current, productId));
  }

  function handleClearCart() {
    if (cartLocked) return;
    setPaymentError('');
    commitCart(() => []);
  }

  function handleClearSearch() {
    setQuery('');
    searchInputRef.current?.focus();
  }

  async function pay() {
    const currentCart = cartRef.current;
    if (!currentCart.length || paying) return;
    const operationId = pendingOperation.current ?? crypto.randomUUID();
    try {
      savePendingSale(window.localStorage, storeId, { operationId, lines: currentCart });
    } catch {
      setPaymentError('Impossible de conserver la référence de vente. Libère de l’espace avant de réessayer.');
      return;
    }
    pendingOperation.current = operationId;
    setPaying(true);
    setPaymentError('');
    try {
      const res = await fetch('/api/sales', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ lines: currentCart, operationId }),
      });
      let result: any = {};
      try {
        result = await res.json();
      } catch {}
      if (!res.ok || !result.id) {
        if (res.status >= 400 && res.status < 500 && !uncertain) {
          clearPendingSale(window.localStorage, storeId);
          pendingOperation.current = null;
          setUncertain(false);
          setPaymentError(
            result.error === 'insufficient_stock'
              ? 'Stock insuffisant : la vente n’a pas été enregistrée.'
              : result.error === 'price_changed'
                ? 'Le prix a changé. Actualise les produits et vérifie le panier.'
                : result.error === 'unauthorized'
                  ? 'Connecte-toi comme propriétaire avant de payer.'
                  : 'Vente refusée. Vérifie la caisse et les produits.'
          );
        } else {
          setUncertain(true);
          setPaymentError('Résultat non confirmé. Réessaie sans modifier le panier.');
        }
        return;
      }
      clearPendingSale(window.localStorage, storeId);
      clearDraftCart(window.localStorage, storeId);
      pendingOperation.current = null;
      setUncertain(false);
      setPaid(result.id);
      cartRef.current = [];
      setCart([]);
    } catch {
      setUncertain(true);
      setPaymentError('Connexion interrompue. Réessaie sans modifier le panier pour vérifier la vente.');
    } finally {
      setPaying(false);
    }
  }

  return (
    <main className={`relative mx-auto min-h-dvh max-w-5xl px-6 pt-10 ${cart.length > 0 ? 'pb-80' : 'safe-main'}`}>
      <header className="flex flex-col gap-4 md:flex-row md:items-end md:justify-between animate-fade-up">
        <div>
          <p className="mono-label">Caisse — paiement comptant</p>
          <h1 className="display-2 mt-2">Vendre</h1>
        </div>
        <div className="flex w-full flex-col gap-2 sm:flex-row sm:flex-wrap sm:items-center md:w-auto md:justify-end">
          <div className="w-full sm:flex-1 sm:min-w-[15rem] md:w-72">
            <label htmlFor="sell-search" className="sr-only">
              Rechercher un produit par code ou nom
            </label>
            <input
              id="sell-search"
              ref={searchInputRef}
              type="search"
              value={query}
              onChange={(e) => setQuery(e.target.value)}
              placeholder="Scanner, code ou nom…"
              autoFocus
              className="input"
            />
          </div>
          <div className="flex flex-wrap items-center gap-2">
            <a
              href="/stock/scan"
              className="btn-primary flex-1 sm:flex-none !px-4 !py-2.5 text-xs text-center whitespace-nowrap focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-primary focus-visible:ring-offset-2"
            >
              Scanner sur cet appareil
            </a>
            <a
              href="/scan-link?from=sell"
              className="btn-ghost flex-1 sm:flex-none !px-4 !py-2.5 text-xs text-center whitespace-nowrap focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-primary focus-visible:ring-offset-2"
            >
              Associer un téléphone
            </a>
          </div>
        </div>
      </header>

      <section aria-label="Catalogue de produits" className="mt-8 grid grid-cols-2 gap-3 md:grid-cols-3 animate-fade-up [animation-delay:120ms]">
        {catalogStatus === 'loading' && (
          <div role="status" aria-live="polite" className="col-span-full card p-8 text-center">
            <p className="font-display text-sm font-semibold text-ink">Chargement du catalogue…</p>
            <p className="mt-1 text-xs text-ink-mute">Récupération des produits disponibles pour ce magasin.</p>
          </div>
        )}

        {catalogStatus === 'error' && (
          <div role="alert" className="col-span-full rounded-2xl border border-red-200 bg-red-50 p-6 text-center">
            <p className="font-display text-sm font-semibold text-red-900">
              {catalogErrorKind === 'unauthorized'
                ? 'Connexion propriétaire requise'
                : 'Impossible de charger le catalogue'}
            </p>
            <p className="mt-1 text-xs text-red-800">
              {catalogErrorKind === 'unauthorized'
                ? 'Connecte-toi comme propriétaire pour consulter les produits et encaisser.'
                : 'La liste des produits n’a pas pu être récupérée. Vérifie la connexion puis réessaie.'}
            </p>
            <div className="mt-4 flex flex-wrap justify-center gap-2">
              {catalogErrorKind === 'unauthorized' && (
                <a
                  href="/login"
                  className="btn-primary !px-4 !py-2 text-xs focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-primary focus-visible:ring-offset-2"
                >
                  Se connecter
                </a>
              )}
              <button
                type="button"
                onClick={() => void loadCatalog(query)}
                className="btn-ghost !px-4 !py-2 text-xs focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-primary focus-visible:ring-offset-2"
              >
                Réessayer
              </button>
            </div>
          </div>
        )}

        {catalogStatus === 'ready' && products.length === 0 && !query.trim() && (
          <div className="col-span-full card p-8 text-center">
            <p className="font-display text-sm font-semibold text-ink">Catalogue vide</p>
            <p className="mt-1 text-xs text-ink-mute">Aucun produit — crée le premier depuis Stock.</p>
            <div className="mt-4">
              <a
                href="/stock/new"
                className="btn-primary !px-4 !py-2 text-xs focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-primary focus-visible:ring-offset-2"
              >
                Créer un produit
              </a>
            </div>
          </div>
        )}

        {catalogStatus === 'ready' && filtered.length === 0 && query.trim() && (
          <div role="status" aria-live="polite" className="col-span-full card p-8 text-center">
            <p className="font-display text-sm font-semibold text-ink">Aucun résultat pour cette recherche</p>
            <p className="mt-1 text-xs text-ink-mute">
              Aucun produit ne correspond à « {query.trim()} ».
            </p>
            <div className="mt-4">
              <button
                type="button"
                onClick={handleClearSearch}
                className="btn-ghost !px-4 !py-2 text-xs focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-primary focus-visible:ring-offset-2"
              >
                Effacer la recherche
              </button>
            </div>
          </div>
        )}

        {catalogStatus === 'ready' &&
          filtered.map((p) => (
            <button
              key={p.id}
              type="button"
              disabled={cartLocked}
              onClick={() => handleAddProduct(p)}
              className="card card-hover p-4 text-left group disabled:cursor-not-allowed disabled:opacity-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-primary focus-visible:ring-offset-2"
            >
              <div className="font-display text-[15px] font-semibold tracking-tight leading-snug group-hover:text-primary transition-colors">
                {p.name}
              </div>
              <div className="mt-2 flex items-center justify-between gap-2">
                <span className="chip bg-accent/30 text-primary-dim truncate">{p.internalCode}</span>
                <span className="num text-[13px] font-semibold text-ink-mute shrink-0">
                  {Money.formatMinor(p.salePriceMinor, 'Ar')}
                </span>
              </div>
            </button>
          ))}
      </section>

      {paymentError && (
        <p role="alert" className="mt-6 rounded-xl bg-amber-100 p-4 text-sm text-amber-900">
          {paymentError}
        </p>
      )}

      {paid && cart.length === 0 && (
        <div className="pointer-events-none fixed above-nav inset-x-4 z-40 flex justify-center">
          <div
            role="status"
            aria-live="polite"
            className="pointer-events-auto animate-scale-in rounded-full bg-primary px-5 py-2.5 text-center text-xs font-semibold text-[#eaffd0] shadow-lift"
          >
            {paid.startsWith('PENDING')
              ? 'Vente non confirmée — référence en attente'
              : 'Vente enregistrée — référence'}{' '}
            : {paid.slice(0, 20)}…
          </div>
        </div>
      )}

      {cart.length > 0 && (
        <section
          aria-label="Panier en cours"
          className="fixed above-nav inset-x-4 z-40 mx-auto max-w-[46rem]"
        >
          <div className="glass animate-scale-in rounded-2xl p-3">
            <div className="flex flex-wrap items-center justify-between gap-2 px-1">
              <div>
                <p className="text-[10px] font-bold uppercase tracking-[0.14em] text-ink-faint">
                  Panier — {count} article{count > 1 ? 's' : ''}
                </p>
                <p className="num mt-0.5 text-xl font-semibold">{Money.formatMinor(total, 'Ar')}</p>
                {uncertain && (
                  <p className="mt-0.5 text-[11px] font-medium text-amber-900">
                    Panier verrouillé pendant la vérification de la vente
                  </p>
                )}
              </div>
              <div className="flex items-center gap-2">
                <button
                  type="button"
                  disabled={cartLocked}
                  onClick={handleClearCart}
                  className="btn-ghost !px-4 !py-2 text-xs disabled:cursor-not-allowed disabled:opacity-40 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-primary focus-visible:ring-offset-2"
                >
                  Vider
                </button>
                <button
                  type="button"
                  disabled={paying}
                  onClick={pay}
                  className="btn-primary !px-5 !py-2 text-xs disabled:cursor-not-allowed disabled:opacity-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-primary focus-visible:ring-offset-2"
                >
                  {paying ? 'En cours…' : uncertain ? 'Vérifier la vente' : 'Payer →'}
                </button>
              </div>
            </div>
            <ul aria-label="Articles du panier" className="mt-2.5 max-h-48 space-y-1.5 overflow-y-auto px-1">
              {cart.map((l) => (
                <li
                  key={l.product.id}
                  className="flex flex-wrap items-center justify-between gap-2 rounded-xl border border-black/[0.05] bg-white/80 px-2.5 py-2 text-xs"
                >
                  <div className="min-w-0 flex-1">
                    <p className="truncate font-semibold text-ink">{l.product.name}</p>
                    <p className="num mt-0.5 text-[11px] font-semibold text-ink-mute">
                      {Money.formatMinor(l.product.salePriceMinor * l.qty, 'Ar')}
                    </p>
                  </div>
                  <div className="flex shrink-0 items-center gap-1.5">
                    <button
                      type="button"
                      disabled={cartLocked || l.qty <= 1}
                      onClick={() => handleDecrement(l.product.id)}
                      aria-label={`Diminuer la quantité de ${l.product.name}`}
                      className="inline-flex h-8 w-8 items-center justify-center rounded-lg border border-black/15 bg-white text-sm font-bold text-ink transition-colors hover:border-primary/40 hover:bg-paper disabled:cursor-not-allowed disabled:opacity-40 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-primary"
                    >
                      −
                    </button>
                    <span
                      className="num min-w-[1.75rem] text-center text-xs font-semibold text-ink"
                      aria-label={`Quantité de ${l.product.name} : ${l.qty}`}
                    >
                      {l.qty}
                    </span>
                    <button
                      type="button"
                      disabled={cartLocked}
                      onClick={() => handleIncrement(l.product.id)}
                      aria-label={`Augmenter la quantité de ${l.product.name}`}
                      className="inline-flex h-8 w-8 items-center justify-center rounded-lg border border-black/15 bg-white text-sm font-bold text-ink transition-colors hover:border-primary/40 hover:bg-paper disabled:cursor-not-allowed disabled:opacity-40 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-primary"
                    >
                      +
                    </button>
                    <button
                      type="button"
                      disabled={cartLocked}
                      onClick={() => handleRemove(l.product.id)}
                      aria-label={`Supprimer ${l.product.name} du panier`}
                      className="inline-flex h-8 items-center justify-center rounded-lg border border-red-200 bg-red-50 px-2.5 text-[11px] font-semibold text-red-800 transition-colors hover:bg-red-100 disabled:cursor-not-allowed disabled:opacity-40 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-red-600"
                    >
                      Supprimer
                    </button>
                  </div>
                </li>
              ))}
            </ul>
          </div>
        </section>
      )}
      <BottomNav />
    </main>
  );
}
