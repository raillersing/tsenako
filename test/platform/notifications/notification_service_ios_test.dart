import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/platform/notifications/notification_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'iOS initialise et transmet les permissions et notifications natives',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      IOSFlutterLocalNotificationsPlugin.registerWith();
      const channel = MethodChannel(
        'dexterous.com/flutter/local_notifications',
      );
      final calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return true;
      });
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        messenger.setMockMethodCallHandler(channel, null);
      });

      final service = NotificationService.instance;
      expect(await service.requestPermission(), isTrue);
      expect(calls.first.method, 'initialize');
      final permission = calls.singleWhere(
        (c) => c.method == 'requestPermissions',
      );
      expect(permission.arguments['alert'], isTrue);
      expect(permission.arguments['sound'], isTrue);
      expect(permission.arguments['badge'], isTrue);

      await service.showImmediate(title: 'Stock faible', body: 'QA-RIZ');
      final notification = calls.singleWhere((c) => c.method == 'show');
      expect(notification.arguments['title'], 'Stock faible');
      expect(notification.arguments['platformSpecifics'], isNotNull);

      await service.scheduleDailySummary(expiringCount: 1, stockCount: 2);
      final scheduled = calls.singleWhere((c) => c.method == 'zonedSchedule');
      expect(scheduled.arguments['body'], contains('2 produit(s)'));
      expect(scheduled.arguments['platformSpecifics'], isNotNull);
    },
  );
}
