import 'package:uuid/uuid.dart';

/// Générateur d'identifiants uniques locaux.
abstract class IdUtils {
  static const _uuid = Uuid();
  static String newId() => _uuid.v4();
  static String newOperationId() => _uuid.v4();
}
