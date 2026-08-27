import 'package:intl/intl.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Utilitaires de temps conformes aux règles métier de Tsenako.
/// - Les dates de péremption sont des dates civiles ISO (YYYY-MM-DD).
/// - Les horodatages d'audit sont en UTC.
abstract class TimeUtils {
  static final _civilFormat = DateFormat('yyyy-MM-dd');
  static bool _tzInitialized = false;

  static void _ensureTzInitialized() {
    if (_tzInitialized) return;
    try {
      tzdata.initializeTimeZones();
      _tzInitialized = true;
    } catch (_) {}
  }

  /// Instant UTC actuel pour l'audit.
  static DateTime nowUtc() => DateTime.now().toUtc();

  /// Date civile actuelle dans le fuseau fourni (IANA, ex: Indian/Antananarivo).
  /// Fallback sur heure locale si fuseau inconnu.
  static DateTime todayInZone(String timeZoneName) {
    _ensureTzInitialized();
    try {
      final location = tz.getLocation(_normalizeZone(timeZoneName));
      final now = tz.TZDateTime.now(location);
      return DateTime(now.year, now.month, now.day);
    } catch (_) {
      final local = DateTime.now().toLocal();
      return DateTime(local.year, local.month, local.day);
    }
  }

  static String _normalizeZone(String raw) {
    final v = raw.trim();
    if (v.isEmpty || v.toUpperCase() == 'UTC') return 'UTC';
    // Mapping courant : Madagascar -> Indian/Antananarivo
    if (v == 'Indian/Antananarivo' || v == 'Africa/Nairobi') return v;
    // Fuseaux stockés comme "UTC" dans onboarding par défaut
    return v;
  }

  /// Convertit une date civile en texte ISO.
  static String civilToIso(DateTime date) => _civilFormat.format(date);

  /// Parse une date civile ISO ; retourne null si invalide.
  static DateTime? parseCivilIso(String value) {
    try {
      return _civilFormat.parseStrict(value);
    } on FormatException {
      return null;
    }
  }

  /// Nombre de jours civils entre la date du magasin et la date de péremption.
  /// Négatif = expiré ; zéro = expire aujourd'hui.
  static int daysUntilExpiry(String expiryIso, String timeZoneName) {
    final expiry = parseCivilIso(expiryIso);
    if (expiry == null) return 0;
    final today = todayInZone(timeZoneName);
    return expiry.difference(today).inDays;
  }
}
