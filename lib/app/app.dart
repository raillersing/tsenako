import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/app_strings.dart';
import '../features/onboarding/data/settings_repository.dart';
import '../features/onboarding/presentation/onboarding_screen.dart';
import '../features/pin_login/presentation/pin_login_screen.dart';
import 'app_shell.dart';
import 'providers.dart';
import 'theme/app_theme.dart';

class TsenakoApp extends ConsumerWidget {
  const TsenakoApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeState = ref.watch(themePreferenceControllerProvider);

    return MaterialApp(
      title: AppStrings.appName,
      debugShowCheckedModeBanner: false,
      locale: const Locale('fr'),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('fr'), Locale('mg'), Locale('en')],
      theme: AppTheme.lightTheme(),
      darkTheme: AppTheme.darkTheme(),
      themeMode: themeState.mode.flutterMode,
      home: const AppEntryPoint(),
    );
  }
}

class AppEntryPoint extends ConsumerWidget {
  const AppEntryPoint({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repository = ref.watch(settingsRepositoryProvider);
    // Maintient le magasin résolu et vivant pour toute la session : les
    // controllers du shell le lisent à leur création (voir providers.dart).
    final storeAsync = ref.watch(currentStoreProvider);

    return FutureBuilder<(bool onboardingComplete, bool pinRequired)>(
      future: _resolveEntryPoint(repository),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final (onboardingComplete, pinRequired) = snapshot.data!;
        if (!onboardingComplete) return const OnboardingScreen();
        // Le shell et ses écrans ont besoin du magasin configuré : sans
        // cette porte, les controllers se créent avec un storeId vide
        // pendant que currentStoreProvider charge, et l'accueil reste
        // bloqué en chargement.
        if (storeAsync.isLoading || storeAsync.hasError) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        return pinRequired ? const PinLoginScreen() : const AppShell();
      },
    );
  }

  Future<(bool, bool)> _resolveEntryPoint(SettingsRepository repository) async {
    final onboardingComplete =
        await repository.getValue('onboarding_complete') == 'true';
    final pinRequired = onboardingComplete && await repository.hasPin();
    return (onboardingComplete, pinRequired);
  }
}
