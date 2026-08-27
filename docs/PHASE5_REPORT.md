# Rapport de livraison — Phase 5

Date : 2026-08-26
Projet : Tsenako
Flutter : 3.47.1 + Dart 3.13.1

## Objectif de la phase

Ajouter trois fonctionnalités de pilotage autour du stock existant :

1. **Alertes** : informer l'utilisateur des lots proches de la péremption et des produits en rupture / stock critique.
2. **Reporting de marge** : donner une vision simple du chiffre d'affaires, du coût des marchandises vendues et de la marge brute.
3. **Sauvegarde / Export** : permettre une copie locale de la base SQLite et un export CSV des ventes.

## Livrables

### 1. Système d'alertes

- `lib/features/alerts/data/alert_repository.dart`
  - Détecte les alertes de péremption à J, J+3, J+7, J+14, J+30.
  - Détecte les alertes de stock : rupture (`quantityAvailable <= 0`), stock critique (`<= seuil critique`) et stock faible (`<= seuil d'alerte`).
  - Filtre les alertes déjà accusées via la table `AlertAcknowledgements`.
  - Exclut les produits et lots archivés en post-traitement Dart (Drift ne supporte pas directement la combinaison `&` de prédicats booléens dans cette configuration).

- `lib/features/alerts/presentation/alerts_controller.dart`
  - `StateNotifier<AlertsState>` exposant `load()` et `acknowledge(Alert)`.
  - Types de données exportés : `Alert`, `AlertType`, `AlertSeverity`.

- `lib/features/alerts/presentation/alerts_screen.dart`
  - Écran principal accessible depuis l'onglet **Alertes** de la barre de navigation.
  - Regroupe les alertes par catégorie (péremption / stock) avec badges de sévérité.
  - Permet d'accuser réception d'une alerte pour la masquer.

- Intégration : `AppShell` remplace l'ancien placeholder par `AlertsScreen`.

### 2. Rapport de marge brute

- `lib/features/reports/data/profit_report_repository.dart`
  - Calcule, sur une période sélectionnée :
    - `totalRevenue` : somme des ventes finalisées.
    - `totalCogs` : coût des lots alloués par FEFO via `sale_line_batch_allocations`.
    - `grossProfit` : `revenue - cogs`.
    - `marginPercent` : ratio arrondi à deux décimales.
  - Détail par vente avec sa marge individuelle.
  - Utilise `OrderingTerm` (Drift) pour trier les ventes par date décroissante.

- `lib/features/reports/presentation/profit_report_controller.dart`
  - `StateNotifier<ProfitReportState>` avec sélection de période prédéfinie (aujourd'hui, 7 jours, 30 jours, cette année, toujours).

- `lib/features/reports/presentation/profit_report_screen.dart`
  - Cartes récapitulatives (CA, COGS, marge, taux de marge).
  - Liste des ventes de la période.
  - Gestion de l'état vide.

- Intégration : menu **Plus → Reporting**.

### 3. Sauvegarde et export

- `lib/features/backup/data/backup_repository.dart`
  - `backupDatabaseTo(Directory)` :
    - Résout le fichier source via `path_provider`.
    - Copie la base SQLite vers le répertoire choisi avec un horodatage dans le nom.
    - Retourne `BackupError.databaseNotFound` si la source est introuvable, `BackupError.permissionDenied` ou `BackupError.databaseError` selon le cas.
  - `exportSalesCsv(Directory, DateTimeRange)` :
    - Lit les ventes et leurs lignes, formate en CSV avec en-tête.
    - Retourne les mêmes catégories d'erreur.

- `lib/features/backup/presentation/backup_controller.dart`
  - `StateNotifier<BackupState>` connectant l'écran au repository.

- `lib/features/backup/presentation/backup_screen.dart`
  - UI avec `file_picker` pour choisir le répertoire de destination.
  - Boutons pour sauvegarder la base et exporter les ventes.
  - Affichage du résultat / erreur.

- Intégration : menu **Plus → Sauvegarde**.
- Dépendance ajoutée : `file_picker: ^10.1.2` (résolu en 10.3.10).

## Fichiers créés / modifiés

### Nouveaux fichiers

- `lib/features/alerts/data/alert_repository.dart`
- `lib/features/alerts/presentation/alerts_controller.dart`
- `lib/features/alerts/presentation/alerts_screen.dart`
- `lib/features/reports/data/profit_report_repository.dart`
- `lib/features/reports/presentation/profit_report_controller.dart`
- `lib/features/reports/presentation/profit_report_screen.dart`
- `lib/features/backup/data/backup_repository.dart`
- `lib/features/backup/presentation/backup_controller.dart`
- `lib/features/backup/presentation/backup_screen.dart`
- `test/features/alerts/alert_repository_test.dart`
- `test/features/alerts/alerts_screen_test.dart`
- `test/features/reports/profit_report_repository_test.dart`
- `test/features/reports/profit_report_screen_test.dart`
- `test/features/backup/backup_repository_test.dart`
- `test/features/backup/backup_screen_test.dart`

### Fichiers modifiés

- `lib/app/providers.dart` : ajout des providers des trois fonctionnalités.
- `lib/app/app_shell.dart` : intégration de `AlertsScreen`.
- `lib/features/more/presentation/more_screen.dart` : entrées Reporting et Sauvegarde.
- `lib/core/app_strings.dart` : nouvelles chaînes pour alertes, reporting et sauvegarde.
- `pubspec.yaml` : ajout de `file_picker`.
- `README.md` : phase 5 complétée et passage à 170 tests.

## Difficultés rencontrées et résolutions

| Problème | Cause | Résolution |
|----------|-------|------------|
| `&` non défini entre `Expression<bool>` dans les requêtes d'alertes | Drift n'expose pas l'opérateur `&` pour booléens dans ce contexte | Filtrage archive / magasin effectué en Dart après récupération des lignes |
| Type `StockBatch` inconnu | Le nom généré par Drift est `StockBatche` | Utilisation de `StockBatche` et suppression des annotations explicites erronées |
| `=003e` dans `alerts_screen.dart` | Artefact d'encodage au lieu de `=>` | Remplacement par `=>` |
| Modification de provider dans `initState` | Riverpod interdit les mutations synchrones pendant le build | Encapsulation dans `Future(() => ref.read(...).load())` |
| `const Text(AppStrings.profitReportTitle)` invalide | Absence d'import `app_strings.dart` et utilisation de `const` incorrecte | Ajout de l'import, suppression du `const` |
| `OrderingTerm` non défini | Import Drift manquant | Ajout de `import 'package:drift/drift.dart';` |
| Test du backup initialisant `path_provider` | Tests purs sans binding Flutter | Ajout de `TestWidgetsFlutterBinding.ensureInitialized()` |
| `databaseError` au lieu de `databaseNotFound` en suite complète | Exception de résolution de chemin remontée comme erreur générique | Séparation des blocs `try/catch` : erreur de résolution → `databaseNotFound`, erreur de copie → `databaseError` |

## Portée test

- **6 tests** sur les alertes (repository + écran).
- **4 tests** sur le reporting de marge (repository + écran).
- **4 tests** sur la sauvegarde/export (repository + écran).
- Total après livraison : **170 tests passent**.

## Validation gate exécutée

```bash
dart format --set-exit-if-changed lib test
flutter analyze
flutter test
flutter build apk --debug
```

Résultat : aucune erreur, APK généré (`build/app/outputs/flutter-apk/app-debug.apk`).

Un warning Gradle est présent concernant `file_picker` et `mobile_scanner` qui appliquent encore Kotlin Gradle Plugin (KGP). Il ne bloque pas le build avec la version actuelle de Flutter mais devra être surveillé lors des futures montées de version.

## Limites et remarques

- La sauvegarde reste **entièrement locale** : l'utilisateur doit choisir un répertoire accessible sur l'appareil.
- L'export CSV ne contient que les ventes et leurs lignes ; les coûts et marges ne sont pas exportés dans cette version.
- Les alertes sont calculées à la volée lors de l'ouverture de l'écran ; il n'y a pas encore de notification push planifiée.
- Le seuil de stock critique et le seuil d'alerte sont ceux définis sur le produit.

## Recommandations pour la suite

- Phase 6 pourrait traiter : notifications locales planifiées, tableau de bord d'accueil, ou import/synchronisation de la sauvegarde.
- Prévoir une montée de version de `file_picker` et `mobile_scanner` pour supprimer le warning KGP avant la prochaine version majeure de Flutter.
