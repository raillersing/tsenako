# UX — Tsenako

## Navigation

La barre basse contient Accueil, Vendre, Stock, Alertes et Plus. Reception est disponible depuis Accueil et Stock. Le scanner est un bouton explicitement libelle dans chaque contexte, jamais une action flottante ambiguë.

## Parcours prioritaires

| Parcours | Etapes |
| --- | --- |
| Premiere ouverture | magasin, MGA, langue FR, fuseau, seuils, semaine/exercice, comptes, PIN optionnel, premier produit ou demo |
| Vente | champ scanner/saisie toujours focus, camera, recherche, panier, paiement, succes et recu interne |
| Reception | fournisseur optionnel, scan/recherche, creation rapide sans perte du brouillon, quantite/cout/lot/expiration, validation unique |
| Inventaire | brouillon, scan/saisie, ecart, validation cree mouvements motives |
| Alertes | expire, aujourd'hui, 3/7/14/30 jours, rupture et stock faible, action par lot |

## Design system

Material 3 personnalise: fond neutre clair, vert profond comme couleur principale, ambre pour avertissement, rouge uniquement pour erreur/destruction. Tokens centralises pour couleurs, typographie, espacements, rayons, elevations et durees d'animation (150–250 ms). Contraste WCAG: 4.5:1 texte normal, 3:1 grand texte. Cibles >=48dp; icone et libelle pour toute action importante.

Chaque ecran possede et teste les etats chargement, vide avec action utile, contenu, erreur recuperable et erreur bloquante. Les textes sont externalises: francais fourni, cles preparees pour malgache et anglais sans traductions inventees. Taille systeme augmente, semantics, focus logique et claviers adaptes font partie de l'acceptation.

