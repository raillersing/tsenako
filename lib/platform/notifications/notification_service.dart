import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

/// Service de notifications locales planifiées pour les alertes.
/// Conforme à docs/PHASE5_REPORT.md Recommandations : notifications locales.
class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized) return;
    try {
      tz.initializeTimeZones();
      const android = AndroidInitializationSettings('@mipmap/ic_launcher');
      const settings = InitializationSettings(
        android: android,
        iOS: DarwinInitializationSettings(),
      );
      await _plugin.initialize(settings);
      _initialized = true;
    } catch (_) {
      // Test env ou plateforme non supportée — on ignore silencieusement
      _initialized = true;
    }
  }

  Future<bool> requestPermission() async {
    try {
      await initialize();
      final iosImpl = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      if (iosImpl != null) {
        return await iosImpl.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            ) ??
            false;
      }
      final androidImpl = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (androidImpl == null) return false;
      final granted = await androidImpl.requestNotificationsPermission();
      return granted ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> showImmediate({
    required String title,
    required String body,
  }) async {
    await initialize();
    const details = NotificationDetails(
      iOS: DarwinNotificationDetails(),
      android: AndroidNotificationDetails(
        'tsenako_alerts',
        'Alertes Tsenako',
        channelDescription: 'Alertes de péremption et stock',
        importance: Importance.high,
        priority: Priority.high,
      ),
    );
    await _plugin.show(0, title, body, details);
  }

  /// Planifie une notification quotidienne à 08:00 avec le résumé d'alertes.
  Future<void> scheduleDailySummary({
    required int expiringCount,
    required int stockCount,
  }) async {
    try {
      await initialize();
      await _plugin.cancel(1);
      if (expiringCount == 0 && stockCount == 0) return;

      const details = NotificationDetails(
        iOS: DarwinNotificationDetails(),
        android: AndroidNotificationDetails(
          'tsenako_daily',
          'Résumé quotidien Tsenako',
          channelDescription: 'Résumé quotidien des alertes',
          importance: Importance.defaultImportance,
        ),
      );

      final now = DateTime.now();
      var scheduled = DateTime(now.year, now.month, now.day, 8, 0);
      if (scheduled.isBefore(now)) {
        scheduled = scheduled.add(const Duration(days: 1));
      }
      final tzScheduled = tz.TZDateTime.from(scheduled, tz.local);

      await _plugin.zonedSchedule(
        1,
        'Tsenako — alertes du jour',
        _summaryBody(expiringCount, stockCount),
        tzScheduled,
        details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (_) {}
  }

  String _summaryBody(int expiring, int stock) {
    final parts = <String>[];
    if (expiring > 0) parts.add('$expiring lot(s) à péremption proche');
    if (stock > 0) parts.add('$stock produit(s) en stock faible/rupture');
    return parts.join(' — ');
  }

  Future<void> cancelAll() async {
    await _plugin.cancelAll();
  }
}

/// Abstraction pour tests
abstract class NotificationServiceInterface {
  Future<void> scheduleDailySummary({
    required int expiringCount,
    required int stockCount,
  });
  Future<void> showImmediate({required String title, required String body});
}
