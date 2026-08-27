# Rapport de fin de phase — Phase 2 : Catalogue et scan

**Date** : 2026-08-26
**Branche** : `main`
**Flutter** : 3.47.1 (stable) — Dart 3.13.1
**Objectif** : Développer le catalogue produits (catégories, produits, codes-barres) et intégrer le scan caméra avec validation EAN/UPC/GS1.

---

## 1. Fichiers créés / modifiés

### Nouveaux fichiers de code
- `lib/features/catalog/data/category_repository.dart`
- `lib/features/catalog/data/product_repository.dart`
- `lib/features/catalog/data/barcode_utils.dart`
- `lib/features/catalog/presentation/categories_list_controller.dart`
- `lib/features/catalog/presentation/categories_list_screen.dart`
- `lib/features/catalog/presentation/category_form_screen.dart`
- `lib/features/catalog/presentation/products_list_controller.dart`
- `lib/features/catalog/presentation/products_list_screen.dart`
- `lib/features/catalog/presentation/barcode_scanner_screen.dart`

### Nouveaux tests
- `test/features/catalog/category_repository_test.dart`
- `test/features/catalog/product_repository_test.dart`
- `test/features/catalog/barcode_utils_test.dart`
- `test/features/catalog/presentation/categories_list_screen_test.dart`
- `test/features/catalog/presentation/products_list_screen_test.dart`
- `test/features/catalog/presentation/barcode_scanner_screen_test.dart`

### Fichiers modifiés
- `pubspec.yaml` — ajout de `mobile_scanner: ^6.0.7`.
- `lib/app/providers.dart` — ajout des providers catalogue (`categoryRepositoryProvider`, `productRepositoryProvider`, `currentStoreProvider`, `categoriesListControllerProvider`, `productsListControllerProvider`).
- `lib/app/app_shell.dart` — onglet Accueil = catalogue produits, onglet Stock = catégories.
- `pubspec.lock` — résolution des dépendances.

---

## 2. Fonctionnalités réellement disponibles

| Domaine | Disponible | Détail |
|---|---|---|
| `CategoryRepository` | ✅ | CRUD, validation nom, unicité insensible à la casse, suppression logique, transactions. |
| `ProductRepository` | ✅ | CRUD produits, codes-barres multiples, internal code unique par magasin, prix minor unit, catégorie optionnelle, archivage logique, recherche par nom / code interne / code-barre. |
| Validation codes-barres | ✅ | EAN-8, EAN-13, UPC-A, GTIN-14 : normalisation, checksum, classification. Parsing GS1 basique `(01)GTIN`. |
| Écran liste catégories | ✅ | Liste, état vide, FAB, formulaire ajout/modif, couleur hex, suppression logique. |
| Écran catalogue produits | ✅ | Liste, recherche textuelle, filtres par catégories, prix MGA, état vide contextuel. |
| Scan caméra | ✅ | Écran `BarcodeScannerScreen` avec aperçu, cadre de visée, torche, recherche automatique du produit. |
| Liaison scan → catalogue | ✅ | Bouton scan dans l’AppBar, dialogue produit trouvé / code inconnu / SnackBar code invalide. |
| Tests | ✅ | 82 tests passent. |
| Build Android debug | ✅ | APK généré. |

**Non disponibles (hors scope Phase 2 ou à venir)** : fiche produit complète avec formulaire de création/édition, gestion des lots et stock, vente en caisse, écran d’authentification PIN.

---

## 3. Commandes exécutées et résultats PASS/FAIL

| Commande | Résultat | Détail |
|---|---|---|
| `flutter pub get` | ✅ PASS | `mobile_scanner` installé. |
| `flutter pub run build_runner build --delete-conflicting-outputs` | ✅ PASS (non nécessaire cette phase) | Schéma inchangé. |
| `dart format --set-exit-if-changed lib test` | ✅ PASS | 40 fichiers, 0 changement. |
| `flutter analyze` | ✅ PASS | `No issues found!` |
| `flutter test` | ✅ PASS | **82/82 tests passent** |
| `flutter build apk --debug` | ✅ PASS | APK généré (`build/app/outputs/flutter-apk/app-debug.apk`) |

### Synthèse des tests par fichier
- **Core** : 11 tests (`Money`, `Quantity`, `TimeUtils`).
- **Migration / schema** : 11 tests (version, tables, FK, violation FK).
- **Onboarding** : 14 tests (repository + controller + widget).
- **Catalog repository** : 27 tests (`CategoryRepository`, `ProductRepository`, `BarcodeUtils`).
- **Catalog UI** : 19 tests (catégories, produits, scan).

---

## 4. Limitations restantes

1. **Fiche produit complète non implémentée** : on peut voir la liste mais pas créer/éditer de produit via l’UI. Le FAB “+” affiche un SnackBar “Fiche produit à venir”.
2. **Scan non testé sur appareil physique** : `mobile_scanner` fonctionne en théorie, mais seuls des tests unitaires et widget basiques existent.
3. **Avertissement Kotlin Gradle Plugin (KGP)** : `mobile_scanner` applique KGP non built-in. Le build debug passe, mais les futures versions de Flutter pourraient échouer.
4. **Avertissement Drift multi-instance** : persiste dans `test/widget_test.dart` ; non bloquant mais à nettoyer.
5. **Navigation entre écrans via Material routes** : pas encore de `go_router` actif (structure prête pour les phases futures).
6. **Gestion des lots / stock** : les tables existent mais aucune UI ni repository métier dédié.
7. **Pas d’authentification PIN** : le PIN est haché en base, mais aucun écran de connexion.
8. **Localisation** : interface uniquement en français.
9. **Icône/logo par défaut** : toujours l’icône Flutter.

---

## 5. Risques identifiés

| Risque | Impact | Mitigation proposée |
|---|---|---|
| `mobile_scanner` avec KGP legacy | Build future cassé | Surveiller les releases de `mobile_scanner` ; migrer vers une version compatible built-in Kotlin ou remplacer le plugin si bloquant. |
| Scan non testé physiquement | Mauvaise UX caméra / permissions | Tester sur un vrai Android dès que possible ; vérifier permissions caméra dans `AndroidManifest.xml`. |
| Fiche produit absente | Utilisateur bloqué après scan d’un code inconnu | Prioriser la fiche produit en début de Phase 3. |
| Avertissement Drift multi-instance | Faux positif en test, mais risque réel en production si on ouvre plusieurs DB | Nettoyer `test/widget_test.dart` et vérifier qu’on n’ouvre qu’une seule `AppDatabase` par processus. |
| Pas de migration v2 encore | Le schéma reste v1 ; toute nouvelle table/colonne future passera par `onUpgrade`. | Documenter chaque changement de schéma dans `docs/MIGRATIONS.md`. |

---

## 6. Prochaine action exacte

**Démarrer la Phase 3 : Vente et caisse.**

Première sous-tâche concrète :

> **Implémenter l’écran d’authentification par PIN** : vérifier le PIN haché du propriétaire dans `SettingsRepository`, afficher un écran de connexion si un PIN est défini, et rediriger vers `AppShell` en cas de succès.

Ensuite viendront dans l’ordre :
1. Création/édition de fiche produit (pour débloquer l’association de codes-barres scannés inconnus).
2. `CartRepository` / controller du panier.
3. Écran de vente avec ajout de produits (par scan, recherche catalogue, code interne).
4. Paiements multiples et clôture de vente.
5. Journal de caisse et sessions.
6. Tests widget et repository associés.

**Validation requise avant de poursuivre Phase 3** : `flutter analyze` propre + tests passent + build debug OK après chaque incrément.

---

*Fin du rapport Phase 2.*
