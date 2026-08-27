# Tsenako

Application Android-first, entièrement locale, de gestion pour épicerie / mini-market.

## Caractéristiques actuelles (Phases 1 à 5)

### Phase 1 — Fondations
- Onboarding complet et persistant (nom du magasin, devise MGA, langue FR, fuseau horaire, seuils de péremption, premier jour de semaine, début d'exercice, comptes de trésorerie, PIN propriétaire optionnel haché).
- Modèle de données Drift/SQLite avec clés étrangères activées et contraintes de base.
- Navigation Material 3 à 5 onglets : Accueil, Vendre, Stock, Alertes, Plus.

### Phase 2 — Catalogue
- Catégories et produits (CRUD).
- Codes-barres associés aux produits.
- Scanner de codes-barres (recherche, création rapide).

### Phase 3 — Vente et caisse
- Panier de vente avec paiement comptant.
- Journal de caisse.
- Sessions de caisse (ouverture, clôture, solde).

### Phase 4 — Stock, réception et lots
- Réception de stock : document, fournisseur optionnel, date, quantité, coût unitaire, lot, péremption.
- Création atomique de réceptions, lots et mouvements d'entrée.
- Calcul du stock disponible par lots, excluant les lots expirés.
- Allocation FEFO (First Expired, First Out) lors de la vente.
- Blocage des ventes sans stock suffisant.
- Accès via le menu **Plus → Réception de stock**.

### Phase 5 — Alertes, reporting et sauvegarde
- Alertes de péremption (aujourd'hui, 3/7/14/30 jours) et de stock critique/faible/épuisé.
- Accusé de réception des alertes pour masquer celles traitées.
- Écran **Alertes** intégré dans la barre de navigation principale.
- Rapport de marge brute (revenus, coût des marchandises vendues, marge %).
- Accès via le menu **Plus → Reporting**.
- Sauvegarde locale de la base SQLite et export CSV des ventes.
- Accès via le menu **Plus → Sauvegarde**.

### Qualité
- Tests unitaires, tests de migration, tests de clés étrangères, tests repository, tests widget.
- **170 tests passent** (2026-08-26).
- Compilation APK debug (voir procédure ci-dessous).

## Prérequis

- Linux / WSL avec bash.
- Connexion internet pour le premier téléchargement des outils.

## Installation locale

```bash
# Flutter est déjà fourni dans .tooling/flutter/bin/flutter
# JDK 17 portable dans .tooling/jdk-17/jdk-17.0.12+7
# Android SDK dans .tooling/android-sdk

export JAVA_HOME=/home/raillersing/projects/tsenako/.tooling/jdk-17/jdk-17.0.12+7
export ANDROID_HOME=/home/raillersing/projects/tsenako/.tooling/android-sdk
export PATH=$JAVA_HOME/bin:$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$PATH

.tooling/flutter/bin/flutter pub get
.tooling/flutter/bin/flutter pub run build_runner build --delete-conflicting-outputs
.tooling/flutter/bin/flutter analyze
.tooling/flutter/bin/flutter test
.tooling/flutter/bin/flutter build apk --debug
```

> L'APK de sortie est `build/app/outputs/flutter-apk/app-debug.apk`.

## Périmètre non certifié

Tsenako est un outil de pilotage interne. Elle n'est **pas** une caisse fiscale certifiée, un logiciel comptable agréé ou une solution réglementaire nationale.

## Architecture

- `lib/app/` : bootstrap, thème, providers, shell de navigation.
- `lib/core/` : money, quantity, time, result, ids, strings.
- `lib/database/` : tables Drift, migrations, base de données.
- `lib/features/onboarding/` : onboarding, repository de configuration.
- `lib/platform/` : scanner, stockage sécurisé, notifications (stubs pour les phases futures).
- `test/` : tests unitaires, migrations, repository, widget.

## Dépendances principales

Voir `docs/DEPENDENCIES.md` pour la liste complète avec licences.

- Flutter 3.47.1, Dart 3.13.1
- drift / drift_flutter (SQLite local)
- flutter_riverpod (état)
- go_router (navigation, prêt pour les phases futures)
- intl, uuid, crypto, path_provider, file_picker

## Règles métier clés

- Données entièrement locales, aucun serveur/cloud/API distante.
- Montants en entiers `int64`, quantités mises à l'échelle.
- Stock calculé par mouvements append-only.
- Clés étrangères activées (`PRAGMA foreign_keys = ON`).
- PIN propriétaire haché avec sel unique (SHA-256 + salt).
