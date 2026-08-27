# Architecture — Tsenako

## Portee et hypotheses

Tsenako est une application Android-first, mono-magasin, entierement locale pour un mini-market. La devise initiale est MGA, la langue initiale est le francais, le fuseau est configure durant l'onboarding et le lundi est le premier jour de semaine par defaut. Une connexion reseau n'est ni requise ni utilisee par les parcours metier.

Le package Android restera a decider apres choix de l'organisation de publication. Les identifiants metier sont des UUID locaux et les numeros de document sont humains, uniques par magasin et immuables.

## Decisions

| Sujet | Decision | Raison |
| --- | --- | --- |
| UI | Flutter stable, Material 3, portrait prioritaire | Android moderne et UI coherent |
| Etat | Riverpod, controllers par fonctionnalite | previsible, testable, sans logique dans les widgets |
| Navigation | `go_router`, cinq destinations racines | parcours courts mais liens profonds utiles |
| Donnees | Drift sur SQLite prive | SQL type, streams, migrations et transactions |
| Ecriture | repositories seuls autorises a modifier les donnees | integrite et audit centralises |
| Montants | entiers `int64` en unite mineure | aucune erreur de `double` |
| Quantites | entiers mis a l'echelle par produit | support kg/L sans flottant |
| Scan | abstraction `BarcodeScanner`; implementation camera Android hors ligne et saisie clavier | tests sans camera et secours permanent |
| Horodatage | audit UTC; dates de peremption civiles ISO `YYYY-MM-DD` | calcul fiable dans le fuseau du magasin |

Les versions exactes des paquets ne seront ecrites dans `pubspec.yaml` qu'apres verification de compatibilite via `flutter pub get`; `pubspec.lock` sera conserve. Chaque dependance majeure sera inventoriee avec licence et date de verification dans `docs/DEPENDENCIES.md`.

## Organisation

```text
lib/
  app/                 bootstrap, theme, routing, l10n
  core/                money, quantity, time, result, ids
  features/
    onboarding/ catalog/ receiving/ inventory/ sales/ alerts/
    finance/ reports/ backup/ settings/
      presentation/    screens, widgets, controllers
      domain/          entities, use cases, policies
      data/            DAOs, mappers, repository implementation
  platform/            scanner, notifications, files, secure storage
  database/            Drift database, tables, migrations
test/ integration_test/
```

Un widget appelle un controller, un controller appelle un cas d'utilisation ou un repository, et seul le repository ouvre une transaction et ecrit dans Drift. Aucun widget ne construit de SQL et aucune fonction ne modifie un solde de stock calcule sans produire un mouvement.

## Integrite transactionnelle

Chaque connexion SQLite active `PRAGMA foreign_keys = ON`. Une vente, reception, retour, annulation, paiement fournisseur, depense, transfert, inventaire valide, sauvegarde/restauration et correction de cloture utilise une transaction. Chaque transaction porte un `operation_id` UUID unique; une requete repetee avec le meme identifiant est rejetee ou retourne le resultat deja valide.

Les tables de mouvements, audit, paiements et documents finalises sont append-only depuis les parcours normaux. Les corrections sont compensatoires et motivees.

## Evolutivite sans surconstruction

Les conditionnements seront ajoutes par une future table `product_units` et des facteurs de conversion vers `products.base_unit`; le MVP vend et stocke seulement l'unite de base. La synchronisation, multi-magasin, impression Bluetooth, ecommerce et paiement reel restent hors MVP. Aucun client HTTP ou SDK cloud ne sera ajoute.

