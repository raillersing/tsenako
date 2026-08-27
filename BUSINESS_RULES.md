# Regles metier

## Stock, lots et FEFO

`stock_lot = somme(quantity_signed_scaled)` de ses mouvements. `stock_produit` est la somme des lots et, seulement si explicitement autorise, des mouvements non lotis. Une reception cree en une transaction reception, lignes, lots, mouvements `receipt_in` et audit.

La vente exclut les lots expires. Elle alloue FEFO: date d'expiration la plus proche, puis date de reception la plus ancienne; les lots sans date viennent apres. Une ligne peut etre repartie sur plusieurs lots. Le cout historique de chaque allocation est stocke au moment de la vente. Une annulation ou un retour cree des mouvements inverses et ne supprime jamais la vente initiale.

## Codes et scan

Un code est texte brut, jamais nombre. La normalisation retire uniquement espaces accidentels et encadrements documentes, preserve les zeros initiaux et conserve `raw_code`. EAN/UPC sont verifies par checksum quand applicables. Un code interne non standard exige confirmation controlee.

Le parseur GS1 traite FNC1/GS et longueurs variables; il extrait au minimum 01/GTIN, 10/lot, 15/DDM et 17/expiration et conserve la valeur brute. Le contexte decide l'action: vente ajoute au panier, reception ajoute une ligne, recherche ouvre la fiche, inventaire ajoute/retrouve le comptage.

## Dates

`jours_restants = expiry_date - date_du_jour_du_magasin` en jours civils. Negatif: expire; zero: expire aujourd'hui. L'expiration est obligatoire en reception pour un produit suivi, sauf derogation proprietaire motivee et auditee.

## Argent et tresorerie

Les prix, remises, paiements et couts sont tous des entiers. `CA_net = CA_brut - remises - valeur_nette_retours`; `COGS_net = cout_allocations - cout_retours_restockes`; `benefice_brut = CA_net - COGS_net`. Si le cout manque, le resultat est estime et incomplet, jamais remplace par zero.

Les transferts internes sont neutres dans les flux globaux. Les apports/retraits proprietaire affectent la tresorerie mais ni CA ni depense. Les achats alimentent le stock; les paiements fournisseurs sont des sorties de tresorerie a leur date de paiement.

