# Tsenako Web — Next.js + API hybride offline-first

Parité mobile v2.9.1 (Flutter → Next.js). Mono-magasin local + backend Postgres multi-magasin + sync outbox.

## Démarrage

```bash
cd web
cp .env.example .env
npm install
npx prisma generate
npx prisma migrate dev --name init
npm run dev
npm test
```

## Correspondance mobile → web

| Mobile | Web |
|---|---|
| Drift/SQLite 26 tables | Prisma Postgres 26 tables + Dexie IndexedDB miroir |
| Riverpod | TanStack Query + Zustand |
| go_router 5 onglets | App Router + BottomNav |
| mobile_scanner | @zxing/browser + douchette clavier |
| file_picker/image_picker/path_provider | input file + S3 |
| flutter_secure_storage | httpOnly cookies + bcryptjs + jose |
| flutter_local_notifications | Web Push VAPID + cron |
| fl_chart/pdf/excel | recharts/jspdf/xlsx |

## Règles préservées

- int64 minor, quantités scaled, FEFO strict, operation_id idempotent, append-only, audit UTC, dates civiles YYYY-MM-DD.
- Voir `src/domain/` : money, quantity, time, barcode, fefo — portés de `lib/core` + `lib/features/*/data`.
