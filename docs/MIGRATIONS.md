# Journal des migrations — Tsenako

## Version 1 — Fondation Phase 1

Date : 2026-08-26.

### Tables créées

- `stores` : magasin unique local.
- `app_settings` : paramètres clé/valeur.
- `local_users` : utilisateurs locaux (propriétaire, caissier).
- `cash_accounts` : comptes de trésorerie.
- `categories` : catégories de produits.
- `products` : catalogue produits.
- `product_barcodes` : codes-barres multiples par produit.
- `suppliers` : fournisseurs.
- `expense_categories` : catégories de dépenses.
- `stock_batches` : lots de stock.
- `stock_receipts` : réceptions.
- `stock_receipt_lines` : lignes de réception.
- `stock_movements` : mouvements append-only.
- `sales`, `sale_lines`, `sale_batch_allocations` : ventes et allocations FEFO.
- `payments` : paiements de vente.
- `cash_ledger_entries`, `cash_transfers`, `cash_sessions` : trésorerie.
- `supplier_payments` : paiements fournisseurs.
- `operating_expenses` : dépenses d'exploitation.
- `inventory_counts`, `inventory_count_lines` : inventaire.
- `audit_events` : audit.
- `alert_acknowledgements` : acquittements d'alertes.

### Contraintes et règles

- Toutes les clés primaires sont des UUID texte.
- Clés étrangères activées par `PRAGMA foreign_keys = ON` à chaque ouverture.
- Montants en entiers `INTEGER` (int64).
- Quantités en entiers mis à l'échelle par `products.quantity_scale`.
- Dates de péremption civiles (`DateTime` sans heure, stockées ISO).
- Horodatages d'audit en UTC.

### Méthode de migration

Drift gère `onCreate` et `beforeOpen`. Le schéma est créé en une seule transaction par `m.createAll()`.
Les migrations futures seront testées sur une base de version précédente exportée.

### Commandes de test

```bash
.tooling/flutter/bin/flutter pub run build_runner build --delete-conflicting-outputs
.tooling/flutter/bin/flutter test test/database/migration_test.dart
```
