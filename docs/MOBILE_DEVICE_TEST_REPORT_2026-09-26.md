# Tests sur téléphone — 26 septembre 2026

## Périmètre et isolation

Tests par interaction avec l’interface sur un Xiaomi 12 Lite (2203129G), Android 14, écran 1080 × 2400, connecté par USB. Thème sombre observé, taille de police système 0,86.

Les transactions utilisent une installation séparée `com.tsenako.tsenako.mobileqa`, avec un magasin synthétique `QA-MOBILE`. Les données de l’application principale `com.tsenako.tsenako` ne sont pas effacées. Les contrôles SQLite portent exclusivement sur la base de test.

## Parcours vérifié sur l’appareil

| Étape | Résultat observé |
| --- | --- |
| Première utilisation | Création du magasin, puis création immédiate d’un produit |
| Produit | Création de QA-RIZ, unité pièce ; modification du prix à 5 000 Ar ; formulaire ensuite rouvert avec ses valeurs préremplies |
| Réception | Entrée de 10 pièces au coût unitaire de 3 000 Ar, validée depuis l’interface |
| Vente | Ajout d’une pièce au panier, total 5 000 Ar |
| Paiement | Saisie par « Montant exact », puis validation avec le clavier mobile affiché |
| Persistance | Arrêt forcé et relancement : produit, réception, vente et paiement conservés |
| Caméra | Permission accordée, ouverture de la caméra et configuration de la session de capture constatées |

Contrôles de la base après relancement : 1 produit, 1 réception, 1 vente, stock restant de 9 pièces, paiement de 5 000 Ar et écriture de caisse de +5 000 Ar. L’allocation du lot vendu utilise un coût unitaire de 3 000 Ar ; la marge affichée est de 2 000 Ar.

## Défauts découverts et corrections

1. **Premier produit après onboarding : erreur de base de données.** Le magasin courant restait en cache à `null`. Il est maintenant invalidé et résolu après création du magasin. Un test couvre onboarding puis première création persistée ; le parcours a été rejoué sur l’appareil.
2. **Modification d’un produit : champs vides.** Les valeurs sont maintenant initialisées immédiatement, le produit reste transmis pendant la résolution du magasin, et la synchronisation des champs ne déclenche plus de mutation pendant la construction du widget. Test de régression et préremplissage vérifié sur le téléphone.
3. **Réception en thème sombre : texte peu lisible sur fond blanc.** Les surfaces, textes et bouton de validation suivent désormais le thème. Capture après correction : [réception](mobile-qa-2026-09-26/receipt-dark-fixed.png).
4. **Valeur du stock à la pièce : 27 Ar affichés au lieu de 27 000 Ar.** Le calcul utilisait systématiquement une échelle de 1 000. Il utilise maintenant l’échelle du produit ; un test couvre 9 pièces à 3 000 Ar. Après installation de la correction et relancement sur le téléphone, l’accueil affiche bien 27 000 Ar : [capture](mobile-qa-2026-09-26/home-stock-value-fixed.png).

## Vérifications automatiques

- Suite complète : **231 tests réussis** après les trois premières corrections.
- Après correction de la valeur du stock : **6 tests HomeRepository réussis**, dont le nouveau test de valorisation à la pièce.
- `flutter analyze` : aucun problème signalé après les quatre corrections.
- `git diff --check` : réussi.

## Limites

La caméra s’ouvre, mais aucun décodage optique d’un code-barres physique n’a été observé. L’import Excel, l’inventaire, les sauvegardes/restaurations, les parcours avec PIN et tous les cas d’erreur ne sont pas qualifiés sur cet appareil. Les tests automatisés à petite largeur et avec texte agrandi ne constituent pas une qualification de ces configurations sur le téléphone réel.

Les captures et opérations conservées dans ce rapport utilisent uniquement les données synthétiques de l’installation de test.

## Livraison sur le téléphone

APK de débogage recompilé avec les quatre corrections, installé avec remplacement (`install -r`) dans l’application principale, puis lancé. Le téléphone s’est reverrouillé avant la vérification visuelle finale de cette installation ; les vérifications visuelles des corrections ont été effectuées dans la variante QA. L’installation QA a été désinstallée après sauvegarde des preuves. Le réglage temporaire de maintien de l’écran allumé par USB a été rétabli à sa valeur initiale ; la taille de police est restée à 0,86.
