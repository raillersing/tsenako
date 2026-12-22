import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/database/app_database.dart';

void main() {
  group('Migrations et schéma', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase.inMemory();
    });

    tearDown(() async {
      await db.close();
    });

    test('schemaVersion est 3', () {
      expect(db.schemaVersion, 3);
    });

    test('onCreate crée toutes les tables', () async {
      final tables = await db
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type='table' ORDER BY name",
          )
          .get();
      final names = tables.map((r) => r.read<String>('name')).toList();

      for (final expected in [
        'stores',
        'app_settings',
        'local_users',
        'cash_accounts',
        'categories',
        'products',
        'product_barcodes',
        'suppliers',
        'expense_categories',
        'stock_batches',
        'stock_receipts',
        'stock_receipt_lines',
        'stock_movements',
        'sales',
        'sale_lines',
        'sale_batch_allocations',
        'payments',
        'cash_ledger_entries',
        'cash_transfers',
        'cash_sessions',
        'supplier_payments',
        'operating_expenses',
        'inventory_counts',
        'inventory_count_lines',
        'audit_events',
        'alert_acknowledgements',
        'sync_outbox',
        'offline_quotas',
      ]) {
        expect(names, contains(expected));
      }
    });

    test('PRAGMA foreign_keys est activé', () async {
      final result = await db.customSelect('PRAGMA foreign_keys').getSingle();
      expect(result.read<int>('foreign_keys'), 1);
    });

    test('violation de clé étrangère est rejetée', () async {
      await expectLater(
        db.customInsert(
          "INSERT INTO stock_movements (id, store_id, product_id, batch_id, movement_type, quantity_signed_scaled, operation_id, source_id, movement_date, created_at_utc) VALUES ('x', 'bad-store', 'bad-product', NULL, 'receipt_in', 1000, 'op', NULL, '2026-08-26', '2026-08-26')",
        ),
        throwsA(isA<Exception>()),
      );
    });
  });
}
