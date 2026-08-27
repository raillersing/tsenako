import 'dart:convert';

/// Modèle de données collecté pendant l'onboarding.
class OnboardingInput {
  OnboardingInput({
    required this.storeName,
    this.currencyCode = 'MGA',
    this.locale = 'fr',
    this.timezone,
    this.firstDayOfWeek = 'monday',
    this.fiscalYearStart,
    this.expiryThresholds = const [3, 7, 14, 30],
    this.cashAccounts = const [
      ('Caisse', 'cash'),
      ('Mobile Money', 'mobile_money'),
      ('Banque', 'bank'),
      ('Autre', 'other'),
    ],
    this.ownerPin,
    this.loadDemo = false,
  });

  final String storeName;
  final String currencyCode;
  final String locale;
  final String? timezone;
  final String firstDayOfWeek;
  final DateTime? fiscalYearStart;
  final List<int> expiryThresholds;
  final List<(String name, String type)> cashAccounts;
  final String? ownerPin;
  final bool loadDemo;

  Map<String, dynamic> toJson() => {
    'storeName': storeName,
    'currencyCode': currencyCode,
    'locale': locale,
    'timezone': timezone,
    'firstDayOfWeek': firstDayOfWeek,
    'fiscalYearStart': fiscalYearStart?.toIso8601String(),
    'expiryThresholds': expiryThresholds,
    'cashAccounts': cashAccounts
        .map((e) => {'name': e.$1, 'type': e.$2})
        .toList(),
    'hasOwnerPin': ownerPin != null,
    'loadDemo': loadDemo,
  };

  String toJsonString() => jsonEncode(toJson());
}
