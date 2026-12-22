# Accès privé au scanner (pilote)

Ne pas exposer le serveur Next.js ou PostgreSQL sur le réseau. Le Caddyfile est un exemple pour un proxy installé sur la même machine que Next.js ; il ne publie que la page téléphone, les ressources statiques et l’API de scan. Le PC utilise l’application sur 127.0.0.1:3006. Le port HTTPS doit être filtré pour le réseau privé du magasin ; aucune ouverture Internet. Ce fichier ne configure pas le pare-feu.

1. Définir une adresse privée stable, installer Caddy et configurer `PHONE_SCAN_HOST` et, si besoin, `PHONE_SCAN_HTTPS_PORT` ; contrôler que le certificat correspond à l’adresse utilisée. Le proxy et Next doivent partager le même namespace réseau. `PHONE_SCAN_UPSTREAM` vaut par défaut `127.0.0.1:3006` et doit rester en boucle locale.
2. Configurer l’application avec `PHONE_SCAN_ORIGIN=https://ADRESSE:8443`, `PHONE_SCAN_ADMIN_ORIGIN=http://127.0.0.1:3006`, `AUTH_SECRET` aléatoire de 32 caractères ou plus, et une base dédiée migrée. Remplacer l’adresse et le port par ceux choisis. L’accès au navigateur PC local est de confiance seulement sur le poste local ; ne pas le publier.
3. Exécuter `deploy/phone-scan/preflight.sh` depuis `web/` avec les variables ci-dessus ainsi que `PHONE_SCAN_HOST` et `PHONE_SCAN_HTTPS_PORT`. Il ne change pas la base ni la confiance système. Lancer ensuite Caddy avec ce Caddyfile. Le certificat racine public de son autorité interne doit être installé et approuvé sur le téléphone par son propriétaire ; suivre https://caddyserver.com/docs/running. Ne jamais transférer la clé privée de l’autorité. Une fois la confiance installée, vérifier la validité TLS dans le navigateur sans contournement.
4. Se connecter comme propriétaire sur le PC, ouvrir `/scan-link`, puis scanner le QR et confirmer le code affiché sur les deux appareils. L’accès du téléphone est limité aux scans ; aucune vente ou modification de stock n’est réalisée.

La mise en service LAN exige des tests sur téléphone physique, l’audit du pare-feu et la validation du certificat. Le QR est à usage unique et expire en deux minutes ; relancer l’association après expiration ou rechargement de la page téléphone. En cas de perte de téléphone, terminer la liaison sur le PC. Le PC reprend les événements par curseur et affiche les 500 dernières lectures. Les scans en attente sont conservés dans IndexedDB sur le téléphone et repris tant que la session reste valide ; ils ne sont jamais automatiquement transférés vers une nouvelle session. Ne pas effacer les données du navigateur et garder la page ouverte pour une reprise active. Ce pilote n’intègre pas les données Flutter ni les ventes et réceptions hors ligne.

## État et limites au 18 novembre 2026

Implémenté : échange QR à usage unique, confirmation croisée, session de scan révocable, contrôle d’origine et identité propriétaire, recherche limitée au magasin associé, événements persistés et idempotents, affichage PC par interrogation périodique. Une nouvelle session révoque la précédente pour le même propriétaire. Les événements sont conservés jusqu’à suppression de leur session/magasin ; une politique de purge reste à définir. Les lectures sans accusé de réception sont conservées dans IndexedDB avec leur identifiant ; elles sont reprises à l’ouverture et au retour réseau tant que la session reste valide. Le navigateur peut effacer ce stockage ; un scan en attente n’est pas une confirmation serveur. Les scans d’une session expirée restent visibles mais ne sont pas réaffectés automatiquement.

La sécurité de l’ensemble des API métier historiques, la révocation globale des sessions propriétaire, la synchronisation métier et les conflits de stock ne sont pas traités par ce pilote. Le proxy doit rester limité aux chemins indiqués ; n’exposez pas le serveur Next directement. L’autorité Flutter/SQLite et la migration des données n’ont pas été décidées. Aucune qualification en conditions réelles n’est acquise avant tests HTTPS, pare-feu et caméra sur les appareils du magasin.

Pour tester le protocole sur une base jetable, démarrer un serveur isolé configuré avec son propre `DATABASE_URL`, `AUTH_SECRET`, `PHONE_SCAN_ORIGIN` et `PHONE_SCAN_ADMIN_ORIGIN`, appliquer les migrations à cette base et lancer :

```sh
PHONE_SCAN_DISPOSABLE_TEST=yes PHONE_SCAN_TEST_BASE=http://127.0.0.1:3017 python3 tests/integration/phone_scan_smoke.py
```

Le test crée des magasins et produits : ne jamais le pointer sur une base contenant des données à conserver.

## Reprise et synchronisation métier

Les scans utilisent une file IndexedDB distincte, isolée par identifiant de session. Le client reprend avec le même identifiant après une réponse perdue ; le serveur enregistre un numéro de séquence transactionnel par session. Le PC récupère les événements en pages de 100, puis affiche les 500 derniers. Un code-barres associé à plusieurs produits est signalé comme ambigu, sans sélection arbitraire.

Les anciens endpoints `/api/sync/push` et `/api/sync/pull` répondent désormais 503 : leur protocole précédent pouvait acquitter des opérations non exécutées ou perdre des données. Les entrées d’outbox existantes et leurs curseurs ne sont pas supprimés. Les réceptions créées par l’ancienne interface restent en attente locale et ne sont pas validées par le serveur ; aucun mécanisme de synchronisation métier complet n’est fourni par ce pilote.
