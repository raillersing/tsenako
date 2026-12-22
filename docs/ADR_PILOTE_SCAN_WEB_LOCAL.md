# Décision d’architecture — pilote web de scan local

Statut : accepté pour le pilote web isolé ; la source de vérité du produit global reste à décider avant toute utilisation de données réelles. Date : 22 novembre 2026.

Le pilote associe un navigateur téléphone à une session PC via le serveur web local et PostgreSQL du même magasin. Ce serveur est seul à accepter les événements de scan de ce pilote. Les scans identifient un produit ; ils ne valident ni vente, ni réception, ni inventaire. Le téléphone conserve temporairement ses envois en attente dans son navigateur. Le proxy privé n’expose que la page et l’API du scanner. Le PC reste sur l’interface locale.

L’application Flutter historique conserve sa base SQLite locale et son fonctionnement Android-first. Elle n’est pas synchronisée avec PostgreSQL par ce pilote. Aucun des deux magasins de données n’est considéré comme réplique automatique de l’autre. Aucun import, fusion, écrasement ou migration des données existantes n’est autorisé par cette décision technique.

Avant extension aux données réelles, il faut qualifier la sécurité de toutes les routes, la reprise métier, la sauvegarde/restauration et les conflits, puis choisir explicitement l’autorité métier et formaliser une migration réversible adaptée à l’état des données. Une qualification réelle du réseau et des appareils est aussi nécessaire. Les essais sur l’émulateur et les tests isolés ne remplacent pas ces preuves.
