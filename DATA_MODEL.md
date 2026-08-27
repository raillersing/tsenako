# Modele de donnees et integrite

## Conventions

Toutes les PK sont des UUID texte. `*_at_utc` est un instant UTC ISO-8601. `business_date` et `expiry_date` sont des dates civiles ISO-8601. Les montants sont des `INTEGER` int64 et les quantites des `INTEGER` `*_scaled`; `products.quantity_scale` definit le facteur d'affichage. Les FK sont actives sur chaque connexion.

```text
stores ──< local_users, categories, products, suppliers, cash_accounts
products ──< product_barcodes, stock_batches, stock_movements
stock_receipts ──< stock_receipt_lines ──> stock_batches
sales ──< sale_lines ──< sale_batch_allocations ──> stock_batches
sales ──< payments ──> cash_accounts
cash_accounts ──< cash_ledger_entries; cash_transfers = sortie + entree
inventory_counts ──< inventory_count_lines ──> stock_movements
```

## Tables metier

| Groupe | Tables et regles principales |
| --- | --- |
| Configuration | `stores(id,name,currency_code,locale,timezone,created_at_utc)`, `app_settings(key,value_json,updated_at_utc)`, `local_users(id,display_name,role,pin_hash,active,created_at_utc,updated_at_utc)` |
| Catalogue | `categories`, `products`, `product_barcodes`, `suppliers`. `internal_code` est unique; un barcode actif normalise n'appartient qu'a un produit; un produit utilise est archive, jamais supprime. |
| Stock | `stock_batches(product_id,lot_number,expiry_date,received_date,unit_cost_minor,...)`, `stock_receipts`, `stock_receipt_lines`, `stock_movements`. Le stock est derive des mouvements signes. |
| Ventes | `sales`, `sale_lines`, `sale_batch_allocations`, `payments`. Prix, nom, remise et cout alloue sont des instantanes historiques. |
| Inventaire | `inventory_counts`, `inventory_count_lines`; la validation cree des mouvements d'ajustement seulement. |
| Tresorerie | `cash_accounts`, `cash_ledger_entries`, `cash_transfers`, `cash_sessions`, `supplier_payments`. Un transfert lie exactement une sortie et une entree de meme valeur. |
| Finances | `expense_categories`, `operating_expenses`, `financial_report_snapshots`. Un paiement fournisseur est distinct d'une reception et d'une depense d'exploitation. |
| Tracabilite | `audit_events`, `alert_acknowledgements`. Chaque action sensible contient utilisateur, motif lorsque requis et `operation_id`. |

## Contraintes indispensables

- `CHECK(sale_price_minor >= 0)`, `CHECK(quantity_scale > 0)`, `CHECK(quantity_signed_scaled <> 0)`.
- `CHECK(role IN ('owner','cashier'))`, enumerations verifiees pour statuts, types de mouvements et comptes.
- `UNIQUE(store_id, internal_code)`; index unique partiel pour `product_barcodes(normalized_code) WHERE active = 1`.
- `UNIQUE(source_type, source_id, account_id, entry_type)` pour eviter une ecriture de tresorerie source dupliquee.
- allocation obligatoire pour toute sortie lotie; somme des allocations egale a la quantite de ligne vendue.
- stock negatif interdit par le repository, sauf operation proprietaire motivee et auditee.
- index : barcode normalise, recherche nom/code interne, toutes FK, expiry, dates de mouvements, dates financieres, comptes, categories et numeros de document.

## Journal des migrations

Les migrations seront numerotees, reversiblement testees sur une base de version precedente et consignees dans `docs/MIGRATIONS.md`. La version 1 etablira le noyau et les contraintes; aucune mise a jour de schema ne sera cachee dans le demarrage de l'application.

