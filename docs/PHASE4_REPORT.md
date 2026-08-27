# Rapport final — Phase 4 : Stock, réception et lots

**Date :** 2026-08-26  
**Projet :** Tsenako — application de gestion de mini-marché (Flutter + Drift/SQLite local)  
**Phase :** Phase 4 — Stock, réception et lots  
**Tâches :** #25, #26, #27 — Terminées et validées

---

## 1. Résumé exécutif

La Phase 4 est terminée. Le module stock intègre désormais :

- La réception de stock avec création atomique de lots et de mouvements d'entrée.
- Le calcul du stock disponible par produit, en excluant les lots expirés.
- L'allocation FEFO (First Expired, First Out) lors de la vente.
- Le blocage des ventes et des ajouts au panier en cas de stock insuffisant.
- L'enregistrement des mouvements de sortie liés aux lots consommés.

Les 156 tests passent, l'analyse statique est propre et l'APK debug se construit.

---

## 2. Livrables

### 2.1 Réception de stock

- `lib/features/receiving/domain/receiving_model.dart`
  - `ReceivingLineInput` et `ReceivingInput`.
- `lib/features/receiving/data/stock_receipt_repository.dart`
  - `createReceipt` : validation + transaction atomique.
  - Crée `stock_receipts`, `stock_batches`, `stock_receipt_lines`, `stock_movements`.
- `lib/features/receiving/presentation/receiving_controller.dart`
  - Brouillon immuable avec fournisseur, document, date, lignes, lots, péremption.
- `lib/features/receiving/presentation/receiving_screen.dart`
  - Écran complet de réception avec sélecteur de produits.

### 2.2 Stock et allocation FEFO

- `lib/features/stock/data/stock_repository.dart`
  - `getAvailableBatches` : lots disponibles triés par expiration croissante.
  - `getAvailableQuantity` : stock total non expiré.
  - `allocateFefo` : allocation FEFO d'une quantité demandée.
- `lib/features/sales/data/sale_repository.dart`
  - `createSaleFromCart` : pré-allocation FEFO, création de vente, enregistrement des `sale_batch_allocations`, mouvements `sale_out`, paiement et écriture caisse.
  - `SaleError.insufficientStock` en cas de rupture.
- `lib/features/sales/presentation/cart_controller.dart`
  - `addProduct`, `incrementLine`, `setQuantity` prennent en compte le stock disponible.
  - `CartError.outOfStock` bloque l'ajout si dépassement.
- `lib/features/sales/presentation/sales_screen.dart`
  - Vérifie le stock avant ajout au panier (scan, catalogue, incrémentation).
  - Affiche un message si rupture.

### 2.3 Intégration

- `lib/app/providers.dart` : `stockRepositoryProvider`, `stockReceiptRepositoryProvider`, `receivingControllerProvider`, `suppliersProvider`.
- `lib/features/onboarding/data/settings_repository.dart` : `listSuppliers(storeId)`.
- `lib/features/more/presentation/more_screen.dart` : accès **Plus → Réception de stock**.
- `lib/core/app_strings.dart` : libellés de réception et de rupture de stock.

---

## 3. Tests

| Fichier | Couverture |
|---------|------------|
| `test/features/receiving/stock_receipt_repository_test.dart` | 5 tests repository de réception |
| `test/features/receiving/receiving_screen_test.dart` | 3 tests widget de l'écran de réception |
| `test/features/stock/stock_repository_test.dart` | 6 tests de calcul de stock et allocation FEFO |
| `test/features/sales/sale_repository_test.dart` | 4 tests de vente avec FEFO, stock insuffisant, ordre FEFO |
| `test/features/sales/cart_controller_test.dart` | 11 tests incluant refus de rupture |
| `test/features/sales/sales_screen_test.dart` | 5 tests widget du flux de vente |

---

## 4. Résultats des gates de qualité

| Gate | Résultat |
|------|----------|
| `dart format --set-exit-if-changed lib test` | ✅ Formaté |
| `flutter analyze` | ✅ 0 issue |
| `flutter test` | ✅ **156 tests passent** |
| `flutter build apk --debug` | ✅ APK généré |

---

## 5. Fonctionnalités disponibles

### Phase 4 complète
- Réception de stock : document, fournisseur optionnel, date, quantité, coût unitaire, lot, péremption.
- Création atomique de réceptions, lots et mouvements d'entrée.
- Calcul du stock disponible par lots, excluant les lots expirés.
- Allocation FEFO à la vente.
- Blocage des ventes sans stock.
- Enregistrement du coût de revient moyen pondéré par ligne de vente.
- Accès depuis le menu **Plus → Réception de stock**.

### Phases 1, 2 et 3
- Onboarding, catalogue, ventes, journal de caisse, sessions de caisse.

---

## 6. Règles métier clés

- Stock append-only : toute entrée/sortie est un mouvement.
- FEFO : priorité au lot dont la date de péremption est la plus proche.
- Les lots expirés ne sont plus considérés disponibles.
- Les quantités restent en unités mineures selon `quantityScale`.
- Les montants restent en `int64` unités mineures.
- Aucun serveur/cloud : tout est local SQLite.

---

## 7. Prochaine étape possible

La Phase 4 est terminée. La suite logique serait la **Phase 5**, qui pourrait porter sur :
- Écran de stock avec visualisation des lots, alertes de péremption et seuils.
- Rapports de marge et valorisation de stock (coût moyen).
- Sauvegarde/export local.

Voir le backlog produit ou la roadmap pour la priorisation.
