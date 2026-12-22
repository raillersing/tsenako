#!/usr/bin/env bash
set -euo pipefail

# Read-only: never installs a certificate, migrates a database or opens ports.
: "${DATABASE_URL:?DATABASE_URL requis}"
: "${PHONE_SCAN_ORIGIN:?PHONE_SCAN_ORIGIN requis}"
: "${PHONE_SCAN_ADMIN_ORIGIN:?PHONE_SCAN_ADMIN_ORIGIN requis}"
: "${AUTH_SECRET:?AUTH_SECRET requis}"
: "${PHONE_SCAN_HOST:?PHONE_SCAN_HOST requis}"
if (( ${#AUTH_SECRET} < 32 )); then
  printf '%s\n' 'AUTH_SECRET doit contenir au moins 32 caractères.' >&2
  exit 1
fi
node <<'NODE'
const phone = new URL(process.env.PHONE_SCAN_ORIGIN);
const admin = new URL(process.env.PHONE_SCAN_ADMIN_ORIGIN);
const upstream = new URL(`http://${process.env.PHONE_SCAN_UPSTREAM || '127.0.0.1:3006'}`);
if (phone.protocol !== 'https:' || phone.username || phone.password || phone.pathname !== '/' || phone.search || phone.hash) throw Error('PHONE_SCAN_ORIGIN doit être une origine HTTPS sans chemin');
if (phone.hostname !== process.env.PHONE_SCAN_HOST || (phone.port || '443') !== (process.env.PHONE_SCAN_HTTPS_PORT || '8443')) throw Error('Le nom ou port Caddy ne correspond pas à PHONE_SCAN_ORIGIN');
if (!['127.0.0.1', 'localhost'].includes(upstream.hostname) || (upstream.port || '80') !== (admin.port || '80')) throw Error('PHONE_SCAN_UPSTREAM doit cibler le port local de PHONE_SCAN_ADMIN_ORIGIN');
if (admin.protocol !== 'http:' || !['127.0.0.1', 'localhost'].includes(admin.hostname) || admin.pathname !== '/' || admin.search || admin.hash) throw Error('PHONE_SCAN_ADMIN_ORIGIN doit être une origine HTTP locale');
NODE
if ! command -v caddy >/dev/null 2>&1; then
  printf '%s\n' 'Caddy est absent du PATH.' >&2
  exit 1
fi
printf '%s\n' 'Validation de la configuration Caddy…'
caddy validate --config deploy/phone-scan/Caddyfile --adapter caddyfile
printf '%s\n' 'Vérification des migrations (lecture seule)…'
npx prisma migrate status
printf '%s\n' 'Configuration contrôlée. Tester séparément la confiance TLS, le pare-feu et le téléphone physique.'
