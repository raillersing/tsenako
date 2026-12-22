import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/app/providers.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/sync/data/register_sync_service.dart';
import 'package:tsenako/features/sync/presentation/register_enrollment_screen.dart';

void main() {
  testWidgets(
    'RegisterEnrollmentScreen enrôle une caisse avec URL + jeton et synchronise le catalogue',
    (tester) async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      final fakeSync = RegisterSyncService(
        db,
        transport: ({
          required method,
          required uri,
          required headers,
          body,
        }) async {
          expect(headers['Authorization'], 'Bearer tok_enrollment_1234567890');
          return SyncHttpResponse(
            statusCode: 200,
            body: jsonEncode({
              'store': {
                'id': 'store-lan-1',
                'name': 'Magasin PILOTE',
                'currencyCode': 'MGA',
                'locale': 'fr',
                'timezone': 'Indian/Antananarivo',
                'catalogVersion': 1,
              },
              'register': {
                'id': 'reg-android-1',
                'name': 'Caisse Android 1',
                'active': true,
                'canSellOnline': true,
                'canSellOffline': true,
                'offlineAuthExpiresAt': TimeUtils.nowUtc()
                    .add(const Duration(hours: 24))
                    .toIso8601String(),
                'pendingRevocationAt': null,
                'revokedAt': null,
              },
              'cashAccounts': [
                {
                  'id': 'cash-1',
                  'name': 'Caisse',
                  'accountType': 'cash',
                  'openingBalanceMinor': 0,
                },
              ],
              'products': [
                {
                  'id': 'prod-1',
                  'internalCode': 'RIZ-01',
                  'name': 'Riz 1kg',
                  'unit': 'kg',
                  'quantityScale': 1000,
                  'salePriceMinor': 4500,
                  'minStockScaled': 1000,
                  'trackExpiry': false,
                  'archived': false,
                  'syncVersion': 1,
                  'updatedAtUtc': TimeUtils.nowUtc().toIso8601String(),
                  'barcodes': [],
                },
              ],
              'quotas': [
                {
                  'productId': 'prod-1',
                  'allocatedScaled': 3000,
                  'consumedOfflineScaled': 0,
                  'remainingScaled': 3000,
                  'version': 1,
                },
              ],
              'cursor': {'version': 1, 'id': '', 'hasMore': false},
            }),
          );
        },
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            registerSyncServiceProvider.overrideWithValue(fakeSync),
          ],
          child: const MaterialApp(home: RegisterEnrollmentScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Non reliée au serveur local (mode autonome uniquement)'),
        findsOneWidget,
      );

      await tester.enterText(
        find.byWidgetPredicate(
          (w) =>
              w is TextField &&
              w.decoration?.labelText == 'Adresse du serveur local',
        ),
        'https://192.168.0.101:8447',
      );
      await tester.enterText(
        find.byWidgetPredicate(
          (w) =>
              w is TextField &&
              w.decoration?.labelText == 'Jeton d\'enrôlement unique',
        ),
        'tok_enrollment_1234567890',
      );

      await tester.tap(find.text('Enrôler et synchroniser'));
      await tester.pumpAndSettle();

      expect(find.text('Reliée : Caisse Android 1'), findsOneWidget);
      expect(
        find.textContaining('1 produit(s), 1 quota(s) reçus'),
        findsOneWidget,
      );
    },
  );
}
