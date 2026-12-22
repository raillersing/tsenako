import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import { describe, expect, it, vi } from 'vitest';

function worker(fetchImpl: typeof fetch) {
  const listeners: Record<string, (event: any) => void> = {};
  const put = vi.fn(); const match = vi.fn();
  const caches = { open: vi.fn(async () => ({ match, put })), keys: vi.fn(async () => []), delete: vi.fn() };
  const self = { addEventListener: (name: string, handler: (event: any) => void) => { listeners[name] = handler; }, skipWaiting: vi.fn(), clients: { claim: vi.fn() } };
  runInNewContext(readFileSync('public/sw.js', 'utf8'), { self, caches, fetch: fetchImpl, Response, URL, location: { origin: 'https://test.invalid' } });
  return { listeners, caches, put, match };
}

describe('service worker isolation', () => {
  it('never caches authenticated API responses', async () => {
    const fetcher = vi.fn(async () => new Response('private data')) as unknown as typeof fetch;
    const w = worker(fetcher); let pending!: Promise<Response>;
    w.listeners.fetch({ request: { method: 'GET', url: 'https://test.invalid/api/products' }, respondWith: (p: Promise<Response>) => { pending = p; } });
    expect(await (await pending).text()).toBe('private data');
    expect(w.caches.open).not.toHaveBeenCalled(); expect(w.put).not.toHaveBeenCalled();
  });
  it('never replays a cached authenticated page when offline', async () => {
    const w = worker(vi.fn(async () => { throw new Error('offline'); }) as unknown as typeof fetch); let pending!: Promise<Response>;
    w.listeners.fetch({ request: { method: 'GET', url: 'https://test.invalid/', mode: 'navigate' }, respondWith: (p: Promise<Response>) => { pending = p; } });
    const res = await pending; expect(res.status).toBe(503); expect(await res.text()).toContain('Connexion indisponible');
    expect(w.caches.open).not.toHaveBeenCalled(); expect(w.match).not.toHaveBeenCalled();
  });
});
