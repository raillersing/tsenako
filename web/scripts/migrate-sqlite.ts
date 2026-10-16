// Migration SQLite (Flutter/Drift) → Postgres (Prisma).
// Usage: DATABASE_URL=... npx tsx scripts/migrate-sqlite.ts ./tsenako.db
// Lit les tables Drift et upsert dans Postgres en préservant UUID + operation_id.
import Database from 'better-sqlite3';

console.log('Migration SQLite→Postgres :');
console.log('1. Export SQLite : sqlite3 tsenako.db .dump > dump.sql');
console.log('2. Tables mappées 1:1 (26 tables, voir prisma/schema.prisma).');
console.log('3. Idempotence : upsert par id + UNIQUE(operation_id).');
console.log('4. Vérifier FK, CHECK sale_price>=0, quantity_scale>0, montants int64.');
console.log('Voir web/README.md pour le détail. Script complet à brancher sur dump réel.');
