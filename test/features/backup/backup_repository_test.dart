import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/core/id_utils.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/backup/data/backup_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('BackupRepository', () {
    late AppDatabase db;
    late BackupRepository repository;
    late String storeId;
    late Directory tempDir;

    setUp(() async {
      db = AppDatabase.inMemory();
      storeId = IdUtils.newId();
      tempDir = Directory.systemTemp.createTempSync('backup_test');
      repository = BackupRepository(db);

      final now = TimeUtils.nowUtc();
      await db
          .into(db.stores)
          .insert(
            StoresCompanion.insert(
              id: storeId,
              name: 'Magasin test',
              createdAtUtc: now,
              updatedAtUtc: now,
            ),
          );
    });

    tearDown(() async {
      await db.close();
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    test('exporte les ventes en CSV', () async {
      final now = TimeUtils.nowUtc();
      final saleId = IdUtils.newId();
      final cashAccountId = IdUtils.newId();
      final productId = IdUtils.newId();

      await db
          .into(db.cashAccounts)
          .insert(
            CashAccountsCompanion.insert(
              id: cashAccountId,
              storeId: storeId,
              name: 'Caisse',
              accountType: 'cash',
              createdAtUtc: now,
            ),
          );

      await db
          .into(db.products)
          .insert(
            ProductsCompanion.insert(
              id: productId,
              storeId: storeId,
              internalCode: 'RIZ-1KG',
              name: 'Riz 1kg',
              unit: 'kg',
              quantityScale: const Value(1000),
              salePriceMinor: 5000,
              createdAtUtc: now,
              updatedAtUtc: now,
            ),
          );

      await db
          .into(db.sales)
          .insert(
            SalesCompanion.insert(
              id: saleId,
              storeId: storeId,
              documentNumber: 'V-001',
              operationId: IdUtils.newOperationId(),
              totalMinor: const Value(10000),
              netAmountMinor: const Value(10000),
              saleDate: now,
              createdAtUtc: now,
            ),
          );

      await db
          .into(db.saleLines)
          .insert(
            SaleLinesCompanion.insert(
              id: IdUtils.newId(),
              saleId: saleId,
              productId: productId,
              productNameSnapshot: 'Riz 1kg',
              quantityScaled: 2000,
              unitPriceMinor: 5000,
              lineTotalMinor: 10000,
              createdAtUtc: now,
            ),
          );

      final today = TimeUtils.todayInZone('UTC');
      final result = await repository.exportSalesCsv(
        destination: tempDir,
        storeId: storeId,
        start: today,
        end: today,
      );

      expect(result.isSuccess, isTrue);
      final file = result.value!;
      expect(file.existsSync(), isTrue);
      final content = file.readAsStringSync();
      expect(
        content,
        contains(
          'document_number,sale_date,product_name,quantity,unit,unit_price,line_total',
        ),
      );
      expect(content, contains('V-001'));
      expect(content, contains('Riz 1kg'));
    });

    test('copie la base de données quand le fichier source existe', () async {
      final source = File('${tempDir.path}/tsenako.sqlite');
      source.writeAsStringSync('fake database content');
      final repo = BackupRepository(db, databaseFile: source);

      final result = await repo.backupDatabaseTo(tempDir);

      expect(result.isSuccess, isTrue);
      final file = result.value!;
      expect(file.existsSync(), isTrue);
      expect(file.path, contains('tsenako_backup_'));
      expect(file.readAsStringSync(), 'fake database content');
    });

    test('échoue proprement si la base source est introuvable', () async {
      final result = await repository.backupDatabaseTo(tempDir);

      expect(result.isFailure, isTrue);
      expect(result.error, BackupError.databaseNotFound);
    });
  });
}
