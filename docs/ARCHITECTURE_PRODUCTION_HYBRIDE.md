# Architecture cible de mise en production — Tsenako hybride local + caisses Android hors ligne

Statut : **Lot 0 — Architecture et périmètre** (date : 29 novembre 2026).  
Références : `docs/reponses_formulaire.txt`, `docs/ADR_PILOTE_SCAN_WEB_LOCAL.md`, `docs/PLAN_LIAISON_TELEPHONE_PC.md`, `BUSINESS_RULES.md`, `DATA_MODEL.md`.

---

## 1. Architecture cible et source de vérité

Tsenako adopte une architecture **locale au magasin (LAN, sans dépendance cloud)** combinant :

1. **Caisses Android (Flutter + Drift/SQLite privé)** :
   - Chaque caisse enregistre ses ventes **localement dans une transaction SQLite unique** (vente, lignes avec instantané nom/prix/coût, paiement, écriture caisse, mouvements de stock, consommation de quota hors ligne, entrée en file durable `sync_outbox` portant un `operation_id` UUID généré avant l’écriture).
   - Elle peut encaisser **même pendant une coupure réseau**, strictement dans les limites de son autorisation hors ligne valide et de ses **quotas réservés par produit**.
   - Une synchronisation automatique en arrière-plan pousse la file `sync_outbox` vers le serveur local dès que le réseau revient, et récupère les versions validées du catalogue, des prix, des droits et des quotas.

2. **Serveur local du magasin (Next.js + PostgreSQL)** :
   - **Autorité de consolidation** pour le magasin : reçoit les ventes des caisses par protocole transactionnel idempotent (`/api/registers/sync/push`), arbitre le stock disponible en ligne, gère les réceptions, inventaires, retours, annulations, clôtures, utilisateurs, caisses autorisées et quotas hors ligne.
   - **Autorité de distribution descendante** (`/api/registers/sync/pull`) : publie de façon paginée et reprise sans perte (curseur serveur monotone `catalogVersion` + `id`) les produits, codes-barres, prix validés, droits de chaque caisse et quotas hors ligne attribués.
   - Les anciens endpoints `/api/sync/push` et `/api/sync/pull` restent **désactivés (HTTP 503)** afin de ne jamais réactiver un mécanisme non transactionnel.

3. **Interface PC (navigateur local sur `127.0.0.1`)** :
   - Poste d’administration et de supervision du gérant (tableau de bord, gestion des caisses et quotas, réceptions, inventaire, retours/annulations, import Excel guidé, clôture, sauvegarde/restauration) et caisse web en ligne.

4. **Scanner partagé téléphone–PC (navigateur Android ou iPhone via Caddy HTTPS local)** :
   - Conserve strictement son rôle du pilote (`docs/ADR_PILOTE_SCAN_WEB_LOCAL.md`) : **identifier un produit et afficher la lecture sur le PC**.
   - Un scan partagé ne déclenche **ni vente, ni paiement, ni mouvement de stock, ni ajout automatique au panier**.

```text
  Caisse Android 1..N (Flutter + SQLite)          Scanner téléphone (Android/iOS HTTPS)
    │ Écriture vente locale atomique + outbox         │ Identification produit uniquement
    │ Push idempotent / Pull versionné                │ (jamais de vente / panier auto)
    ▼                                                 ▼
  ┌─────────────────────────────────────────────────────────────────────┐
  │  Proxy TLS privé (Caddy, LAN uniquement) → Serveur local Next.js   │
  │                        ↕                                            │
  │               PostgreSQL local (autorité de consolidation)          │
  │                        ↕                                            │
  │          Poste PC gérant (127.0.0.1 — supervision & gestion)        │
  └─────────────────────────────────────────────────────────────────────┘
```

---

## 2. Propriété des données, sens de circulation et résolution des divergences

**Règle d’or anti-divergence :** deux bases ne modifient **jamais indépendamment la même opération de vente**. Une vente créée sur une caisse est **immuable** et identifiée par son `operation_id` UUID ; toute correction ultérieure (retour ou annulation) est une **nouvelle opération compensatoire** liée à la vente d’origine, exécutée exclusivement côté serveur par un utilisateur habilité.

| Type de donnée | Qui peut modifier | Sens de circulation | Traitement des divergences / conflits |
| --- | --- | --- | --- |
| **Catalogue (produits, catégories, codes-barres)** | Gérant (serveur local) | Serveur → Caisses (`pull` versionné) | Le serveur fait foi. Une mise à jour de prix/nom incrémente `catalogVersion` et n’altère jamais les ventes déjà enregistrées (instantanés `productNameSnapshot`, `unitPriceMinor`). |
| **Droits, caisses autorisées, limite `maxRegisters`** | Gérant (serveur local) | Serveur → Caisses (`pull`) | Le serveur fait foi. Si une caisse est retirée alors qu’elle est hors ligne, son statut passe en `retrait en attente` (`pendingRevocationAt`) : ses ventes déjà enregistrées restent rapprochables, mais toute nouvelle vente hors ligne est bloquée dès réception de la mise à jour ou à expiration. |
| **Quotas hors ligne par caisse et produit** | Gérant (attribution / restitution sur serveur) ; Caisse (débit local uniquement sur son propre quota) | Serveur → Caisse (attribution) ; Caisse → Serveur (consommation déclarée par les ventes poussées) | Transactions serveur verrouillées (`SELECT ... FOR UPDATE` sur le magasin). Les quotas actifs (y compris d’une caisse expirée ou en retrait en attente non encore rapprochée) sont déduits du stock disponible en ligne et des autres caisses. L’expiration interdit de nouvelles ventes hors ligne mais **ne libère pas automatiquement le quota** avant rapprochement ou restitution explicite. |
| **Ventes hors ligne / caisses Android** | Caisse créatrice uniquement (append-only, immuable) | Caisse → Serveur (`push` idempotent) | Clé d’idempotence `operation_id` + empreinte SHA-256 du contenu. Même `operation_id` + même contenu = accusé idempotent (`duplicate: true`, aucun doublon). Même `operation_id` + contenu différent = rejet `409 conflict` conservé visible côté caisse et journalisé pour traitement gérant. |
| **Ventes en ligne (PC / caisse connectée)** | Serveur local (arbitrage stock temps réel) | Serveur uniquement (visible en consolidation) | Le serveur déduit le stock physique FEFO en excluant les quotas hors ligne réservés aux caisses. Refus atomique `409 insufficient_stock` en cas de concurrence. |
| **Réceptions de stock et lots (FEFO)** | Gérant / utilisateur habilité (serveur) | Serveur → Caisses (disponibilité / quotas) | Atomique sur le serveur avec `operation_id` idempotent. Aucune réception concurrente sur SQLite caisse en mode multi-caisses. |
| **Retours et annulations de ventes** | Gérant / utilisateur habilité (serveur uniquement) | Serveur (opération compensatoire liée à `parentSaleId`) | Jamais de suppression de la vente d’origine. Vérifie que la quantité retournée cumulée ne dépasse pas la quantité vendue. Crée mouvements `return_in` / `cancel_in` et écriture caisse négative en une transaction idempotente. |
| **Inventaires physiques** | Gérant / utilisateur habilité (serveur) | Serveur (ajustements motivés et audités) | Calcul d’écart transactionnel sous verrou magasin ; création de mouvements d’ajustement motivés. |
| **Clôtures de session de caisse** | Gérant / utilisateur habilité | Serveur | Calcul du solde attendu depuis les écritures validées (ventes, retours, dépenses). Signale explicitement si des caisses ont encore des ventes en attente non répliquées. |
| **Import Excel (catalogue / stock initial)** | Gérant uniquement (serveur) | Fichier → Prévisualisation → Confirmation → Serveur → Caisses | Catalogue et stock initial séparés ; clé de rapprochement explicite ; lignes ambiguës signalées (jamais fusionnées silencieusement) ; réimport idempotent par clé d’opération. |
| **Scans partagés téléphone–PC** | Téléphone associé (écriture d’événements) ; PC (lecture) | Téléphone → Serveur → PC | Journal séparé (`ScanSession` / `ScanEvent`). Jamais de mutation de vente, panier ou stock. |

---

## 3. Comportement par appareil pendant une coupure réseau

| Appareil | Ce qu’il PEUT faire pendant une coupure | Ce qu’il NE PEUT PAS faire pendant une coupure | Comportement à la reprise |
| --- | --- | --- | --- |
| **Caisse Android (Flutter/SQLite)** | Rechercher un produit, scanner en local (caméra/douchette), modifier le panier, encaisser **si `canSellOffline = true`, autorisation non expirée et quota produit suffisant**, enregistrer durablement la vente + file `sync_outbox`, survivre à un redémarrage. | Vendre au-delà de son quota réservé ; vendre si l’autorisation hors ligne est absente ou expirée ; modifier les prix catalogue, créer des retours/annulations ou recevoir du stock consolidé ; consommer le quota d’une autre caisse. | Reprise automatique de `push` (idempotent par `operation_id`) puis `pull` (nouveaux prix, droits, quotas) sans intervention du caissier et sans altérer les ventes passées. |
| **Poste PC local (serveur + navigateur `127.0.0.1`)** | Si le serveur local tourne et que seul le Wi-Fi/routeur tombe : le PC continue toutes les opérations locales (caisse web sur stock non réservé, consultation, sauvegarde locale, supervision des caisses déconnectées). Si le PC/serveur lui-même est arrêté : aucune opération web n’est possible. | Ne peut pas connaître l’état temps réel d’une caisse déconnectée (affiche distinctement le **dernier état connu** et signale toute attente > 15 min) ; ne peut pas libérer automatiquement le quota d’une caisse injoignable sans risque de survente. | À la reconnexion Wi-Fi ou au redémarrage automatique du serveur local, les caisses poussent automatiquement leurs ventes et se resynchronisent. |
| **Scanner téléphone (Android / iPhone via navigateur HTTPS)** | Garder la page ouverte, saisir ou scanner des codes qui restent **en attente dans IndexedDB** pour la session courante uniquement (sans prétendre les avoir transmis). | Ne déclenche **jamais** de vente, ni de paiement, ni d’ajout au panier, ni de mouvement de stock ; ne transfère pas ses scans en attente vers une nouvelle session. | Dès le retour du Wi-Fi (session toujours valide), la file IndexedDB renvoie chaque scan avec son UUID stable ; le PC affiche chaque lecture une seule fois. |

---

## 4. Inventaire des fonctions existantes à qualifier avec le gérant

| Fonction | Droits requis | Comportement en ligne | Comportement hors ligne | Scénario de recette |
| --- | --- | --- | --- | --- |
| **Catalogue (créer / modifier / archiver produit, prix, codes-barres)** | `owner` (écriture) ; `cashier` (lecture) | Modification immédiate sur PostgreSQL, incrémente `catalogVersion` distribué aux caisses. | Lecture seule sur caisse Android (dernière version synchronisée). | Modifier un prix sur le PC → vérifier l’arrivée sur la caisse sans modifier le montant d’une vente antérieure. |
| **Vente comptant (caisse Android & PC)** | `owner` ou `cashier` habilité (`canSellOnline` / `canSellOffline`) | Arbitrage stock temps réel sur le serveur (hors quotas réservés) ; écriture atomique. | Caisse Android uniquement : débit du quota réservé + file `sync_outbox` atomique ; blocage explicite si quota épuisé ou expiré. | Coupure réseau → vente → redémarrage caisse → reconnexion + accusé perdu → 1 seule vente, 1 paiement, 1 débit stock côté serveur. |
| **Gestion des caisses et quotas hors ligne** | `owner` (ou rôle habilité gestion) | Création (limite `maxRegisters` configurable), renommage, droits en ligne/hors ligne, durée de validité, répartition défaut + ajustement par produit, retrait. | Non modifiable hors ligne. Retrait d’une caisse déconnectée = `retrait en attente` jusqu’au rapprochement. | Stock 3 → quota 2 (Caisse 1) + 1 (Caisse 2) → ventes hors ligne simultanées → reconnexion dans les 2 ordres + test retrait hors ligne. |
| **Réception de stock (lots, coûts, péremptions)** | `owner` | Création atomique réception + lot + mouvement `receipt_in` (idempotent par `operation_id`). | Non autorisée sur caisse déconnectée en mode consolidé (évite les écarts de lots). | Réceptionner un lot avec péremption → vérifier augmentation du stock disponible et attribution FEFO. |
| **Stock disponible & FEFO** | `owner` et `cashier` (lecture) | Calculé depuis les mouvements append-only sur lots non expirés, en soustrayant les quotas hors ligne actifs. | Caisse Android : affiche le quota restant pour les ventes hors ligne. | Comparer stock physique, quotas réservés et stock disponible en ligne avant et après vente. |
| **Retour / annulation de vente** | `owner` uniquement (`cashier` refusé `403`) | Nouvelle opération compensatoire liée à `parentSaleId` : mouvements `return_in`/`cancel_in` + écriture caisse négative, idempotente. | Bloqué hors ligne (exige arbitrage serveur pour éviter double remboursement). | Retourner 1 unité sur une vente de 2 → vérifier historique conservé, stock +1, caisse diminuée, refus d’un caissier (`403`), refus de sur-retour (`409`). |
| **Inventaire physique** | `owner` | Calcul des écarts sous verrou magasin et création atomique de mouvements d’ajustement motivés et audités. | Non validable hors ligne. | Compter un écart sur un produit fictif → valider → vérifier mouvement d’ajustement et nouveau stock. |
| **Sessions et journal de caisse (ouverture / clôture)** | `owner` (clôture/contrôle) | Ouverture unique par compte, clôture calculant solde attendu (ventes - retours) et écart. | Journal local consultable sur caisse ; clôture consolidée sur serveur. | Journée complète : ouverture → réception → ventes → retour → clôture ; vérifier solde attendu = réel. |
| **Alertes (péremption, stock faible, sync > 15 min)** | `owner` (acquittement & suivi) | Alertes stock/péremption + alerte caisses avec ventes non répliquées > 15 min et dernière sauvegarde vérifiée. | Alertes locales sur caisse Android. | Simuler une vente en attente > 15 min → vérifier l’alerte sur l’écran gérant avec le nom de la caisse. |
| **Reporting marge brute** | `owner` | CA net (ventes - retours), COGS, marge estimée (marquée estimée si coût manquant). | Non consolidé hors ligne. | Contrôler CA net et COGS après vente et retour fictifs. |
| **Import Excel guidé (catalogue / stock initial)** | `owner` | Association de colonnes sauvegardable, séparation catalogue / stock initial, aperçu (créations, maj, doublons, ambiguïtés, rejets), confirmation explicite, réimport idempotent. | Non disponible hors ligne. | Importer un classeur fictif avec erreurs → corriger les rejets → réimporter → zéro doublon article ou quantité. |
| **Sauvegarde et restauration** | `owner` / exploitation | Sauvegarde PostgreSQL automatisée + vérification périodique par restauration sur base distincte (`lastVerifiedBackupAt`), export CSV ventes. | Sauvegarde serveur ne couvre pas les ventes restées uniquement sur une caisse hors ligne (voir Lot 7 / compromis RPO 15 min). | Sauvegarder puis restaurer dans une base isolée en chronométrant ; vérifier l’horodatage de dernière sauvegarde vérifiée dans l’écran gérant. |
| **Scan partagé téléphone–PC** | `owner` (création/approbation) ; téléphone associé (`scan` uniquement) | Association QR usage unique (2 min) + confirmation 6 chiffres, identification produit affichée sur PC. | File IndexedDB par session sur le téléphone, reprise au retour Wi-Fi. | Associer un téléphone physique en HTTPS, scanner connu/inconnu, couper/rétablir Wi-Fi, révoquer. |
