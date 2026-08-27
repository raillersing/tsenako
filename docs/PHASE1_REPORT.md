# Rapport de fin de phase — Phase 1 : Fondation Tsenako

**Date** : 2026-08-26
**Branche** : `main`
**Flutter** : 3.47.1 (stable) — Dart 3.13.1
**Objectif** : Poser la fondation offline-first du mini-marché Tsenako (configuration, base de données, onboarding, tests, build Android debug).

---

## 1. Fichiers créés / modifiés

> Tous les fichiers ci-dessous sont nouveaux dans ce dépôt (aucun commit effectué à ce stade, conformément à la consigne de ne pas faire d’opérations git destructives sans demande explicite).

### Configuration & build
- `pubspec.yaml` — dépendances Drift, Riverpod, go_router, intl, uuid, crypto, path_provider.
- `pubspec.lock`
- `analysis_options.yaml`
- `android/` — manifest, Gradle, icônes par défaut.
- `tsenako.iml`, `.metadata`
- `.gitignore`

### Documentation produit
- `README.md` — installation, architecture, commandes, avertissements de portée.
- `ARCHITECTURE.md`
- `BUSINESS_RULES.md`
- `DATA_MODEL.md`
- `FINANCIAL_REPORTING.md`
- `SECURITY_AND_BACKUP.md`
- `UX_SPEC.md`
- `docs/DEPENDENCIES.md` — packages, versions, licences, outils Android.
- `docs/MIGRATIONS.md` — journal de migration v1, tables, contraintes, commandes de test.
- `docs/PHASE1_REPORT.md` — ce rapport.

### Code source (`lib/`)
- `lib/main.dart` — point d’entrée publique, forward vers `app/main.dart`.
- `lib/app/main.dart` — bootstrap, `ProviderScope`, `Zone` pour logs.
- `lib/app/app.dart` — `MaterialApp.router`, initial route, thème.
- `lib/app/app_shell.dart` — shell de navigation (router prêt pour les phases futures).
- `lib/app/theme.dart` — thème Material 3 français/Madagascar.
- `lib/app/providers.dart` — providers Riverpod (database, settings repository, onboarding controller).
- `lib/database/app_database.dart` — schéma Drift complet Phase 1 (26 tables), clés étrangères actives, index.
- `lib/database/app_database.g.dart` — code généré Drift.
- `lib/core/money.dart` — valeur monétaire en minor unit `int64`.
- `lib/core/quantity.dart` — quantités en entiers scalés.
- `lib/core/time_utils.dart` — dates civiles, UTC, calculs de péremption.
- `lib/core/result.dart` — type `AppResult<Success, Failure>`.
- `lib/core/id_utils.dart` — générateur d’IDs courts.
- `lib/core/app_strings.dart` — chaînes FR centralisées.
- `lib/features/onboarding/data/settings_repository.dart` — point d’écriture unique de la config ; onboarding transactionnel.
- `lib/features/onboarding/presentation/onboarding_controller.dart` — StateNotifier Riverpod du parcours.
- `lib/features/onboarding/presentation/onboarding_screen.dart` — UI 6 étapes Material 3.

### Tests (`test/`)
- `test/core/money_test.dart`
- `test/core/quantity_test.dart`
- `test/core/time_utils_test.dart`
- `test/database/migration_test.dart`
- `test/features/onboarding/settings_repository_test.dart`
- `test/features/onboarding/onboarding_controller_test.dart`
- `test/widget_test.dart`

### Environnement local Android (portable, sans `sudo`)
- `.tooling/jdk-17/` — Eclipse Temurin JDK 17.0.12+7.
- `.tooling/android-sdk/` — cmdline-tools, platform `android-36`, build-tools 36.0.0, NDK 28.2.
- `.tooling/flutter/` — Flutter 3.47.1 stable.

---

## 2. Fonctionnalités réellement disponibles

| Domaine | Disponible | Détail |
|---|---|---|
| Base de données locale | ✅ | SQLite via Drift, 26 tables, `PRAGMA foreign_keys = ON` à chaque connexion. |
| Migrations versionnées | ✅ | Schéma v1 généré et testé. |
| Configuration initiale | ✅ | Devise MGA, langue FR, fuseau horaire, seuils de péremption, premier jour de la semaine, début d’exercice comptable. |
| Comptes caisse | ✅ | Création par défaut (Caisse principale + Caisse secondaire) lors de l’onboarding. |
| Utilisateur propriétaire | ✅ | Création avec PIN haché (SHA-256 + sel unique) ; jamais stocké en clair. |
| Onboarding complet | ✅ | Parcours 6 étapes avec validation, récapitulatif, données de démo optionnelles, persistance. |
| Données de démo | ✅ | Insertion labellisée “DÉMO” de catégories, produits, lots, mouvements de stock, ventes, paiements. |
| Audit | ✅ | Table `AuditEvents` ; un événement `ONBOARDING_COMPLETED` est écrit à la fin de l’onboarding. |
| Journal de caisse (tables) | ✅ | Tables `CashLedgerEntries`, `CashTransfers`, `CashSessions`, `Payments` prêtes. |
| Stock (tables) | ✅ | Tables `StockBatches`, `StockReceipts`, `StockReceiptLines`, `StockMovements`, `InventoryCounts`, etc. |
| Analyse statique propre | ✅ | `flutter analyze` : 0 issue. |
| Tests | ✅ | 33 tests passent. |
| Build Android debug | ✅ | APK généré : `build/app/outputs/flutter-apk/app-debug.apk` (155 Mo). |

**Non disponibles (hors scope Phase 1)** : écran d’authentification par PIN, catalogue interactif, scan caméra, vente en caisse, rapports, sauvegarde/chiffrement externe.

---

## 3. Commandes exécutées et résultats PASS/FAIL

| Commande | Résultat | Détail |
|---|---|---|
| `flutter --version` | ✅ PASS | Flutter 3.47.1, Dart 3.13.1 |
| `flutter doctor -v` | ✅ PASS | JDK/Android SDK configurés via variables d’environnement locales |
| `flutter pub get` | ✅ PASS | Résolution des dépendances OK |
| `flutter pub run build_runner build --delete-conflicting-outputs` | ✅ PASS | `app_database.g.dart` régénéré sans erreur |
| `flutter analyze` | ✅ PASS | `No issues found!` |
| `flutter test` | ✅ PASS | 33/33 tests passent |
| `flutter build apk --debug` | ✅ PASS | APK généré, exit code 0 |

### Synthèse des 33 tests
- **Migration / schema** : version 1, toutes les tables créées, FK activées, violation FK rejetée.
- **Core** : `Money`, `Quantity`, `TimeUtils` (formatage, calculs de péremption, séparateurs MGA).
- **Onboarding repository** : création magasin/comptes, refus nom vide, refus PIN trop court, insertion démo, hachage PIN.
- **Onboarding controller** : navigation, validation, état, finish.
- **Widget test** : onboarding affiché, application démarre avec DB en mémoire.

> ⚠️ Un avertissement Drift apparaît dans `widget_test.dart` : deux instances `AppDatabase` ouvertes sur le même executor en mémoire. Cela ne fait pas échouer les tests mais doit être nettoyé en début de Phase 2.

---

## 4. Limitations restantes

1. **Fonctionnalités métier non accessibles en UI** : seul l’onboarding est navigable. Catalogue, ventes, caisse, rapports sont des tables vides/prêtes mais sans écran.
2. **Vérification du PIN non branchée** : le PIN est bien haché, mais il n’y a pas encore d’écran de connexion qui le vérifie.
3. **Données démo non exposées** : les produits/lots démo sont en base, sans écran catalogue.
4. **Tests uniquement en mémoire** : aucun test sur SQLite persistant ni sur appareil physique.
5. **Pas de sauvegarde/chiffrement externe** : la base est locale à l’appareil.
6. **APK debug volumineux (155 Mo)** : taille normale pour un debug avec NDK/LLVM ; le build release réduira significativement.
7. **Localisation unique** : interface en français uniquement.
8. **Icône/logo par défaut** : icône Flutter par défaut, à remplacer.
9. **Build release non testé** : configuration de signature release absente.
10. **Avertissement Drift multi-instance** : à corriger dans `test/widget_test.dart`.

---

## 5. Risques identifiés

| Risque | Impact | Mitigation proposée |
|---|---|---|
| Schéma très large mis en place dès Phase 1 | Ajustements de colonnes possibles en Phase 2/3 | Conserver les migrations versionnées ; ne jamais modifier `onCreate` existant ; ajouter `onUpgrade` pour v2+. |
| APK debug 155 Mo | Peur utilisateur ou transfert lent | Ne communiquer que sur builds release ; ajouter `shrinkResources`, `minifyEnabled`, splits ABI. |
| Tests mémoire uniquement | Bugs d’intégration SQLite persistant non détectés | Ajouter un test de migration persistent + exécuter sur émulateur physique en Phase 2. |
| PIN haché mais pas de flux d’auth | Si Phase 2 décale, la sécurité semble partielle | Prioriser l’écran de connexion dès le début de Phase 2. |
| Données démo dans base de production | Risque de confusion si non signalé | L’audit et les libellés démo restent ; prévoir un bouton “Réinitialiser les données démo” en Phase 3. |
| Dépendance à tooling portable | Si les chemins changent, le build casse | Documenter dans `README.md` ; idéalement dockeriser l’environnement de build plus tard. |

---

## 6. Prochaine action exacte

**Démarrer la Phase 2 : Catalogue et scan.**

Première sous-tâche concrète à exécuter :

> **Créer le `CategoryRepository` avec tests** : repository d’écriture unique pour les catégories (`Categories` table), CRUD, validation des règles métier (nom non vide, pas de doublon insensible à la casse), et tests in-memory Drift.

Ensuite viendront dans l’ordre :
1. `ProductRepository` (produits, codes-barres multiples, prix d’achat/vente, seuils).
2. UI liste des catégories et fiche catégorie.
3. UI catalogue produits et fiche produit.
4. Intégration scan caméra (`mobile_scanner`) avec validation EAN/UPC et parsing GS1.
5. Tests widget associés.

**Validation requise avant de poursuivre Phase 2** : `flutter analyze` propre + tests passent + build debug OK après chaque incrément.

---

*Fin du rapport Phase 1.*
