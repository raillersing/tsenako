# Plan — Traduction prototypes UX → Flutter (Tsenako bento editorial)

**Contexte:** APK `build/app/outputs/flutter-apk/app-debug.apk:194M` (v2.5 `aeb853d`) utilise encore `lib/features/home/presentation/home_screen.dart:32` `Scaffold+CustomScrollView` 4 Cards + `ActionChip`. Tokens `lib/app/theme.dart:8` (`#0B6B4D`/`#FCFCF9`/`radius 20`) partiellement appliqués. Prototypes `docs/UX_PROTOTYPE.html` v4 (bento, glass 14px, blur, hash, scan pulse/shutter, swipe, Fraunces/Space Grotesk) + `docs/UX_PROTOTYPE_REPORTING.html` (4 onglets bar 7j/4s/12m + top produits) restés en HTML statique.

**Objectif:** que l'app installée ressemble aux prototypes, sans régression `analyze 0` / `188 tests`.

## Phase A — Fondations design system (1–2j)
- `pubspec.yaml:71` `flutter` `fonts:` ajouter `Fraunces 900`, `Space Grotesk 400/600`, `IBM Plex Mono 500` (assets `assets/fonts/` + `LICENSE`).
- `lib/app/theme.dart:27` étendre `_buildTheme`: `textTheme` (Fraunces pour `headline/display`, Space Grotesk pour `title/label`), `cardTheme` shadow `0 8px 24px rgba(10,15,30,.06)` `blur 14px` via `Material` `elevation 0` + `BackdropFilter` helper, `divider` `EAE8E0`, `hash` pattern widget.
- Vérif: `flutter pub get` + `analyze`.

## Phase B — Home bento (2–3j)
- `lib/features/home/presentation/home_screen.dart:38` remplacer `_body` par `BentoGrid` 2×2: `HeroScanCard` (pulse + shutter, `onTap → SalesScreen` scan-first), `KpiCard` CA/jour, `KpiCard` marge, `AlertsCard` + `Shortcuts` en grille 2×2 (pas `ActionChip`). Réutiliser `lib/app/app_shell.dart:10` bottom `NavigationBar` glass.
- `lib/features/home/presentation/widgets/*` nouveaux: `BentoCard`, `GlassCard`, `HashPattern`, `ScanPulse`.
- Risque: `HomeController` summary inchangé; mapper `summary.topProducts` → tuiles numérotées 1..3 avec avatar `primaryContainer`.
- Test: `test/features/home/home_screen_test.dart` mettre à jour sélecteurs (bento vs Sliver).

## Phase C — Scan & Sales (1j)
- `lib/features/sales/presentation/sales_screen.dart` : intégrer `mobile_scanner` fullscreen + overlay pulse, shutter animation, hash border; fallback saisie manuelle.
- Conserver `CartController` + `SaleRepository` FEFO (déjà vert).

## Phase D — Reporting 4 onglets (1–2j)
- `lib/features/reports/presentation/profit_report_screen.dart:1` conserver logique `ProfitReport` 8 pills (`ReportPeriod` `lib/features/reports/presentation/profit_report_controller.dart`) + ajouter `TabBar` 4 onglets `Journalier/Hebdo/Mensuel/Annuel` avec `fl_chart` bars 7j/4s/12m (déjà `topByQuantity/topByProfit` `lib/features/reports/data/profit_report_repository.dart:64`).
- `lib/features/reports/data/profit_pdf_exporter.dart:15` déjà étendu `TOP_QUANTITY/TOP_PROFIT`; ajouter graphe bars dans PDF.

## Phase E — Fiche produit & Compta polish (1j)
- `lib/features/catalog/presentation/product_form_screen.dart:1` déjà `imageUrl` 96×96 + marge live; ajouter `Fraunces` titre + `GlassCard` + `hash` fond.
- `lib/features/accounting/presentation/accounting_screen.dart:1` passer 4 tabs en bento trésorerie (déjà `CashJournalEntry.entry`/`CashSessionView.session` fix).

## Phase F — Vérif & livraison (0.5j)
- `flutter analyze` 0, `flutter test` 188, `flutter build apk --debug` avec JDK17 `/tmp/jdk17` + SDK 37.0 (déjà `android/app/build.gradle.kts:9` `compileSdk 37` + desugaring 2.1.4). Tag `v2.6` + release APK.
- Mettre à jour `docs/UX_PROTOTYPE*.html` → `docs/INTERMEDIATE_REPORT_2025_08_27.html` + `docs/FEATURES.html`.

**Dépendances:** `fl_chart 1.2.0` déjà, `timezone`, `mobile_scanner 7.4.0`. Pas de nouvelle permission.

**Critères sortie:** visuel APK = prototype (comparaison côte-à-côte), `analyze`/`tests` verts, APK `~190-200M` installable.
