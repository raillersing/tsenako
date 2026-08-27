# Dépendances — Tsenako

Dernière vérification : 2026-08-26.

## Dépendances de production

| Package | Version | Licence | Usage |
| --- | --- | --- | --- |
| flutter | 3.47.1 (SDK) | BSD-3-Clause | Framework UI |
| flutter_localizations | SDK | BSD-3-Clause | Localisation |
| drift | 2.34.3 | MIT | ORM SQLite type |
| drift_flutter | 0.3.1 | MIT | Exécuteur Drift natif |
| flutter_riverpod | 2.6.1 | MIT | Gestion d'état |
| go_router | 18.0.0 | BSD-3-Clause | Navigation |
| intl | 0.20.3 | BSD-3-Clause | Formatage dates/nombres |
| uuid | 4.6.0 | MIT | UUID v4 locaux |
| crypto | 3.0.7 | BSD-3-Clause | Hachage PIN / checksums |
| path_provider | 2.1.6 | BSD-3-Clause | Chemins de stockage privé |

## Dépendances de développement

| Package | Version | Licence | Usage |
| --- | --- | --- | --- |
| flutter_test | SDK | BSD-3-Clause | Tests widget |
| flutter_lints | 6.0.0 | BSD-3-Clause | Lints Flutter |
| build_runner | 2.16.0 | BSD-3-Clause | Génération de code |
| drift_dev | 2.34.5 | MIT | Générateur Drift |

## Dépendances transitives notables

- `sqlite3` 3.5.2 (MIT/Apache-2.0 selon composants) — bindings SQLite.
- `sqlite3_flutter_libs` 0.6.0+eol — bibliothèques SQLite natives pour Android/iOS.

## Outils de build Android

- Eclipse Temurin OpenJDK 17.0.12+7 (GPL v2 with Classpath Exception).
- Android SDK Command Line Tools 11076708 (Google).
- Android SDK Platform 36, Build-Tools 36.0.0, NDK 28.2 (téléchargés via sdkmanager).
- Gradle wrapper fourni par le template Flutter.

## Mise à jour

Avant toute montée de version majeure, exécuter :

```bash
.tooling/flutter/bin/flutter pub outdated
.tooling/flutter/bin/flutter analyze
.tooling/flutter/bin/flutter test
.tooling/flutter/bin/flutter build apk --debug
```
