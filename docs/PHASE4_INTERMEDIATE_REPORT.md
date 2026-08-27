# Rapport intermédiaire — Phase 4 (en cours)

**Date :** 2026-08-26  
**Projet :** Tsenako — application de gestion de mini-marché (Flutter + Drift/SQLite local)  
**Phase en cours :** Phase 4 — Stock, réception et lots  
**Tâches #25 et #26 :** Terminées et validées  
**Tâche #27 :** En attente (calcul de stock par lots et allocation FEFO à la vente)

---

## 1. Résumé exécutif

Après la clôture de la Phase 3 (ventes, journal de caisse, sessions de caisse), la Phase 4 a démarré avec la mise en place du module de réception de stock.

- Le domaine de réception et le repository d'écriture atomique sont finalisés.
- L'écran de réception de stock est complet et testé.
- L'accès à la réception a été ajouté dans le menu **Plus**.
- Les 146 tests passent, l'analyse statique est propre, l'APK debug se construit.

La prochaine étape concrète est l'intégration du stock par lots au moment de la vente (allocation FEFO, décrémentation des lots, blocage si pas de stock).

---

## 2. Livrables de la Phase 4 (jusqu'à la tâche #26)

### 2.1 Domaine et modèle

- `lib/features/receiving/domain/receiving_model.dart`
  - `ReceivingLineInput` : produit, quantité, coût unitaire, numéro de lot optionnel, date de péremption optionnelle.
  - `ReceivingInput` : magasin, fournisseur optionnel, numéro de document, date de réception, lignes.

### 2.2 Repository d'écriture unique

- `lib/features/receiving/data/stock_receipt_repository.dart`
  - `createReceipt(ReceivingInput)` : validation métier puis transaction atomique.
  - Écritures groupées dans `stock_receipts`, `stock_batches`, `stock_receipt_lines`, `stock_movements`.
  - Erreurs métier : vide, document manquant, produit introuvable, quantité invalide, expiration requise, expiration passée, erreur base.

### 2.3 Présentation (Riverpod + StateNotifier)

- `lib/features/receiving/presentation/receiving_controller.dart`
  - État immuable `ReceivingDraftState` et lignes `ReceivingDraftLine`.
  - Méthodes : choix fournisseur, numéro de document, date, ajout/suppression de produit, quantité, coût unitaire, lot, péremption, validation, reset.
- `lib/features/receiving/presentation/receiving_screen.dart`
  - Sélecteur de fournisseur optionnel.
  - Champ numéro de document.
  - Sélecteur de date.
  - FAB pour ajouter un produit via `ProductsListScreen(pickerMode: true)`.
  - Liste des lignes avec quantité, coût unitaire, lot, péremption conditionnelle.
  - Validation en une étape déclenchant `createReceipt`.

### 2.4 Intégration au reste de l'application

- `lib/app/providers.dart` : `stockReceiptRepositoryProvider`, `receivingControllerProvider`, `suppliersProvider`.
- `lib/features/onboarding/data/settings_repository.dart` : `listSuppliers(storeId)`.
- `lib/core/app_strings.dart` : libellés localisés de la réception.
- `lib/features/more/presentation/more_screen.dart` : entrée « Réception de stock » dans la section Stock.

### 2.5 Tests

- `test/features/receiving/stock_receipt_repository_test.dart` : 5 tests repository.
- `test/features/receiving/receiving_screen_test.dart` : 3 tests widget (état vide, ajout produit, validation complète).

---

## 3. Résultats des gates de qualité

| Gate | Résultat |
|------|----------|
| `dart format --set-exit-if-changed lib test` | ✅ 75 fichiers formatés |
| `flutter analyze` | ✅ 0 issue |
| `flutter test` | ✅ **146 tests passent** |
| `flutter build apk --debug` | ✅ APK généré (≈214 Mo, APK debug) |

> Note : la taille élevée de l'APK debug est normale en raison des symboles et de la compilation non optimisée. Un build release réduira significativement ce volume.

---

## 4. Fonctionnalités désormais disponibles

### Phase 1
- Onboarding complet (magasin, devise, langue, fuseau horaire, seuils de péremption, PIN propriétaire haché).
- Modèle de données Drift/SQLite avec clés étrangères.
- Navigation à 5 onglets.

### Phase 2
- Catalogue catégories / produits / codes-barres.
- Scanner de codes-barres.
- Liste et recherche de produits.

### Phase 3
- Vente au panier avec paiement comptant.
- Journal de caisse.
- Sessions de caisse (ouverture/clôture).

### Phase 4 (en cours, partie disponible)
- Réception de stock avec document, fournisseur optionnel, date.
- Création automatique de lots (`stock_batches`) et mouvements d'entrée (`stock_movements`).
- Gestion optionnelle des numéros de lot et dates de péremption par produit.
- Accès depuis le menu **Plus → Réception de stock**.

---

## 5. Décisions et limitations actuelles

- **Stock par lots :** les lots sont créés à la réception, mais le processus de vente ne les consomme pas encore. La Phase 4 repose entièrement sur `stock_movements` append-only ; le stock disponible sera calculé dans la tâche #27.
- **Allocation FEFO :** non implémentée. Les ventes actuelles enregistrent un mouvement `sale_out` global par produit sans lier de `batchId`.
- **Prix de vente / coût :** le coût de réception est enregistré par lot, séparé du prix de vente du produit.
- **Quantités :** toujours stockées en unités mineures selon `quantityScale` (défaut 1000).
- **Mode hors-ligne :** aucune synchronisation réseau n'est prévue dans cette phase.
- **Fournisseurs :** créés pendant l'onboarding, listés via `SettingsRepository.listSuppliers`.

---

## 6. Mise à jour du README

Le fichier `README.md` a été mis à jour pour refléter les phases 2, 3 et 4 partiellement livrées.

---

## 7. Prochaine action

**Tâche #27 : Intégrer le calcul de stock par lots et l'allocation FEFO à la vente.**

Cela inclut :
- Calculer le stock disponible d'un produit = somme des lots actifs non expirés.
- Empêcher l'ajout au panier si la quantité demandée dépasse le stock.
- Lors de la vente, allouer les lots par ordre FEFO (First Expired, First Out).
- Enregistrer les mouvements `sale_out` liés aux lots consommés.
- Adapter le `SaleRepository` et le `CartController` pour prendre en compte les lots.
- Ajouter des tests repository et widget sur les ventes avec stock par lots.
