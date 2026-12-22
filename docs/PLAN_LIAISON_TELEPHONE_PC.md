# Plan d’implémentation — liaison téléphone–PC

Date de recherche : 17 novembre 2026. Statut : proposition à qualifier ; aucune fonctionnalité multiappareil n’est déclarée opérationnelle par ce document.

## 1. Objectif et résultat attendu

Un opérateur identifie un produit avec la caméra du téléphone et le responsable suit l’activité sur un PC du même magasin. Le réseau local doit suffire : aucune exposition de la base PostgreSQL sur Internet, aucun cloud ni ouverture de port sur le routeur ne sont requis. La liaison doit expliciter quel magasin, quel appareil et quelle session sont concernés ; elle ne doit jamais présenter comme validée une opération seulement scannée, en attente ou rejetée.

**Périmètre du premier livrable :** associer un téléphone autorisé à une session PC, transmettre des scans de catalogue et les afficher sur le PC. Un scan est un événement d’identification, pas une vente, une réception, un comptage ou un mouvement de stock. Le flux caméra reste sur le téléphone ; seuls le code et les métadonnées minimales nécessaires sont transmis. L’ajout au panier sur PC relève d’une action explicite et ne valide aucun paiement.

## 2. État actuel observé dans le dépôt

- `ARCHITECTURE.md` décrit l’application Flutter Android-first avec Drift/SQLite, autonome et sans réseau ; sa synchronisation est hors MVP. Cette décision existe indépendamment du prototype web.
- `web/` est une application Next.js distincte avec PostgreSQL serveur et cache Dexie dans chaque navigateur. Le scanner `/stock/scan` identifie un produit dans le catalogue de son serveur mais ne transmet pas d’événement à un autre appareil. Son historique est local à l’écran.
- Les API web de catalogue, vente et synchronisation examinées n’appliquent pas la vérification de session ; la simple présence de la route de connexion ne protège pas ces API.
- `web/src/lib/sync.ts` et `web/src/app/api/sync/push/route.ts` ne constituent pas une synchronisation métier fiable : accusé de réception de réceptions sans traitement, vente minimale sans lignes ni mouvements et suppression possible d’opérations de l’outbox. Le client de vente utilise des identifiants de démonstration et peut signaler une référence après une réponse en erreur.
- La page d’accueil lit les données serveur à la requête ; elle ne se met pas à jour automatiquement. La base web temporaire démarrée pour les essais est distincte de toute base Flutter existante.

Conséquence : ne pas brancher la nouvelle liaison sur l’outbox métier existante ni ouvrir le prototype sur le LAN comme s’il était sécurisé. Les corrections de l’interface ne prouvent pas la sécurité, l’intégrité, ni la compatibilité entre les deux applications.

## 3. Choix d’architecture et décision à prendre

| Option | Principe | Intérêt | Limite |
| --- | --- | --- | --- |
| A. Serveur local web commun | PC/hôte local exécute l’application et PostgreSQL ; le téléphone utilise le navigateur. | Chemin le plus direct pour le prototype web et l’affichage PC. | Le serveur local est nécessaire pour valider des échanges ; ne reprend pas automatiquement les données SQLite Android. |
| B. Android maître | Flutter reste autorité locale et publie une interface sécurisée pour le PC, ou synchronise vers un service local. | S’accorde davantage avec l’architecture Android-first et son autonomie existante. | Nouveau service/protocole ou synchronisation à concevoir ; Android peut être arrêté, en veille ou hors réseau. |
| C. Cloud | Service distant commun. | Accès hors magasin possible. | Dépendance Internet et exploitation distante ; ne répond pas au besoin local initial. |

**Recommandation de travail : option A pour un pilote web isolé de scan et de supervision, sans migrer ni fusionner les données Flutter.** Elle est le chemin le plus court à partir du code web présent. Ce choix est provisoire pour le produit global : avant tout raccordement aux données, ventes ou stocks réels, décider explicitement si l’autorité métier reste sur Android ou devient le serveur local, et écrire une décision d’architecture ainsi qu’un plan de migration/retour arrière. Ne jamais faire fonctionner SQLite Android et PostgreSQL comme deux maîtres sans protocole de réconciliation validé. L’absence du serveur PC doit rester un état compréhensible, pas une promesse d’opérations métier hors ligne.

### Vue cible du pilote web

```text
Téléphone : navigateur / caméra locale
       │ HTTPS privé + session téléphone
       │ scan = code + identifiant d’événement
       ▼
Proxy TLS local → application web/API → PostgreSQL local
                         │ événements validés
                         ▼
                PC : tableau de bord / caisse
```

Le PC utilise le même magasin et une session distincte ; la base n’écoute pas sur l’interface réseau. Le proxy seul écoute sur le réseau privé choisi. Aucune dépendance au réseau Internet pour les opérations après installation et établissement de confiance.

## 4. Décisions techniques proposées

### Réseau et HTTPS

- Choisir une adresse stable du serveur sur le LAN (nom local et résolution vérifiés, ou adresse réservée), certificat correspondant exactement au nom/adresse utilisé, port dédié et pare-feu limité au réseau du magasin. Traiter les réseaux Wi-Fi invités isolant les clients, l’hôte WSL/Windows, les changements d’adresse, la veille du PC et les conflits de ports.
- Prototype de référence : proxy Caddy avec autorité locale, clé privée conservée sur l’hôte et jamais exportée ; distribuer uniquement le certificat racine public par un canal contrôlé. Tester explicitement l’installation de confiance sur chaque combinaison Android/iOS et navigateur prévue. Caddy documente l’installation de l’autorité sur les autres appareils : <https://caddyserver.com/docs/running>. L’installation d’une autorité donne une confiance large à cette autorité ; l’expliquer avant consentement, préserver sa clé privée et documenter retrait et remplacement. Une autorité locale n’est pas automatiquement reconnue par le téléphone.
- Étudier, au jalon de qualification, une alternative avec certificat public et DNS privé/split DNS si l’exploitation et le renouvellement conviennent ; documenter la dépendance éventuelle à Internet pour émission/renouvellement, sans publier le serveur. Ne pas contourner les avertissements TLS ni utiliser une option de navigateur qui désactive la sécurité.
- La caméra web requiert un contexte sécurisé et une autorisation : <https://developer.mozilla.org/en-US/docs/Web/API/MediaDevices/getUserMedia>. `localhost` sur le téléphone désigne le téléphone, pas le PC.

### Association et autorisations

- Un responsable authentifié sur le PC ouvre une session de liaison et affiche un QR code d’association. Le QR contient une URL HTTPS et un secret aléatoire à usage unique, court et expirant ; ne jamais y mettre mot de passe, cookie durable ni données clients. Éviter toute journalisation du secret, limiter les tentatives, interdire le cache et les fuites par referrer ; préférer un fragment et un échange POST dédié. Invalider le secret après consommation atomique, expiration, annulation ou association.
- Le téléphone affiche le nom du magasin et demande confirmation ; le PC affiche une demande à accepter, avec nom de l’appareil et code de vérification partagé pour éviter une association involontaire. Définir comment un téléphone prouve la possession du challenge, notamment contre rejeu et courses concurrentes.
- Créer une session distincte révocable liée à l’utilisateur, au magasin, à l’appareil et au périmètre `scan`. Le téléphone ne reçoit pas les droits propriétaire, de vente ou d’administration par défaut. Rotation à la connexion, expiration côté serveur, déconnexion et révocation depuis le PC ; les sessions révoquées ne peuvent plus écrire ni écouter les événements.
- Contrôler systématiquement identité, magasin, rôle et propriété de session sur chaque API et chaque abonnement ; refuser par défaut. Cookies `Secure`, `HttpOnly`, `SameSite` adaptés, protection CSRF et vérification d’origine pour les mutations, HTTPS complet. Éviter les jetons persistants accessibles à JavaScript. Sources : <https://cheatsheetseries.owasp.org/cheatsheets/Authorization_Cheat_Sheet.html>, <https://cheatsheetseries.owasp.org/cheatsheets/Session_Management_Cheat_Sheet.html>.
- La protection doit couvrir **toutes** les routes exposées par le même serveur, y compris sauvegarde, import, synchronisation et accès direct, pas seulement les nouvelles routes de scan. Aucun lancement LAN tant que cette couverture n’est pas démontrée.

### Protocole de scan et supervision

- Table `scan_session` : magasin, responsable, statut, expiration et révocation ; table `scan_event` : identifiant UUID généré côté appareil, session, appareil, code normalisé, horodatage de réception serveur, résultat d’identification, statut et éventuellement référence produit. Journaliser la transition sans stocker d’image. Durée de rétention et accès aux journaux à définir avec le responsable.
- `POST /api/scan-sessions` : crée une session autorisée ; endpoints distincts d’association, confirmation, fermeture et révocation. `POST /api/scan-sessions/{id}/events` reçoit les scans ; `GET` paginé fournit l’état. Les noms finaux sont des contrats à valider, pas des API existantes.
- Accusé de réception uniquement après transaction validée. Identifiant unique lié au magasin/session/appareil et au contenu : répétition identique retourne le même résultat ; même identifiant et contenu différent renvoie un conflit. Éviter un filtre de doublons qui empêcherait de scanner volontairement deux fois le même produit : suppression des lectures consécutives caméra pendant une courte fenêtre, puis nouvel identifiant après geste ou délai explicite.
- Un code inconnu, une recherche indisponible et une session expirée sont trois états différents. Des scans simultanés, hors ordre ou répétés restent distinguables. Associer la sélection et la caisse à une session PC précise ; ne jamais ajouter à un panier par simple diffusion globale.
- Pour l’affichage PC, débuter par interrogation HTTP périodique bornée avec curseur serveur et rafraîchissement au retour de l’onglet ; envisager SSE après mesure si la latence est insuffisante. SSE est unidirectionnel et prévoit reconnexion/identifiant d’événement, mais exige gestion de reconnexion, reprise depuis curseur durable et limites de connexions : <https://developer.mozilla.org/en-US/docs/Web/API/Server-sent_events/Using_server-sent_events>. Le client téléphone écrit en HTTP ; pas de WebSocket ni WebRTC nécessaires au premier lot.
- Mise à jour du tableau de bord à partir d’événements ou de relectures serveur confirmées, pas à partir d’un scan brut. Afficher l’heure de dernière mise à jour, connexion perdue et données potentiellement anciennes. Ne pas promettre du temps réel avant mesure.

### Déconnexion et cohérence des données

- Phase initiale : scan en ligne uniquement ; si serveur inaccessible, conserver la saisie visible sans prétendre l’avoir transmise, et permettre la nouvelle lecture ou copie manuelle. Aucun paiement ni mouvement de stock hors ligne via ce nouveau parcours.
- Phase ultérieure, après protocole éprouvé : journal local IndexedDB limité aux événements de scan non sensibles, statut `en attente / transmis / confirmé / rejeté`, compteur et bouton de reprise ; renvoi du même identifiant à l’ouverture et au retour du réseau, essais bornés avec délai et traitement explicite des erreurs permanentes. Avertir que fermer le navigateur ou effacer ses données peut empêcher ou perdre la reprise ; tester le stockage et ses quotas. Ne pas dépendre du seul Background Sync : disponibilité limitée selon navigateurs : <https://developer.mozilla.org/en-US/docs/Web/API/Background_Synchronization_API>.
- Aucune mise à jour métier ne doit reposer sur l’outbox actuelle. Avant tout usage de vente/réception synchronisée, refondre les commandes en transactions serveur complètes, validation des prix et quantités côté serveur, vérification des droits et du magasin, idempotence avec conservation du résultat et rejet des opérations inconnues. Résoudre les ventes concurrentes par verrouillage documenté ou isolation sérialisable et reprise bornée des conflits ; voir <https://www.postgresql.org/docs/current/transaction-iso.html>. Tester les pannes après commit et avant réponse, les duplications et les stocks insuffisants.
- Définir un curseur de synchronisation **fourni par le serveur**, ordonné et stable, avec pagination, tombstones et reprise transactionnelle ; ne pas utiliser l’horloge du client comme borne. Documenter les migrations et éviter toute modification du magasin Flutter existant avant la décision d’autorité.

## 5. Lots, dépendances et critères de réception

| Lot | Livrables | Dépend de | Critère de sortie |
| --- | --- | --- | --- |
| 0 — Cadrage et isolation | Décision d’autorité, parcours choisi, modèle de menace, environnement de test isolé et données fictives ; inventaire des API exposées. | Aucun | Décision documentée ; pas de mutation de données réelles ; rôles et scénario de scan définis. |
| 1 — Socle sécurisé | Authentification et autorisation sur toutes les routes exposées, contrôle magasin, protections sessions/CSRF, refus par défaut, durcissement du proxy. | 0 | Tests de non-régression et refus d’accès sans session, rôle insuffisant, autre magasin, session expirée ou révoquée ; sauvegardes et sync couvertes. |
| 2 — Réseau local et TLS | Adresse et certificat fiables, proxy privé, documentation de confiance et dépannage, aucune exposition PostgreSQL. | 1 pour tout essai LAN | Téléphone et PC atteignent le même service privé en HTTPS valide, caméra autorisée sur appareils testés ; serveur inaccessible depuis réseau non autorisé. |
| 3 — Association | Cycle QR, confirmation croisée, expiration, gestion et révocation des appareils, interface PC/mobile. | 1–2 | Association utilisable ; QR expiré, volé, rejoué ou consommé simultanément refusé ; révocation effective. |
| 4 — Scan partagé en ligne | Commande idempotente, journal par session, catalogue, résultats et affichage PC ; caméra et saisie de secours. | 3 | Scan connu/inconnu/recherche indisponible correctement affiché sur les deux appareils ; session et magasin isolés ; aucun mouvement de stock ni paiement implicite. |
| 5 — Actualisation et résilience | Curseur serveur, reprise après coupure, état de connexion et option de file locale de scans après qualification. | 4 | Aucun doublon après timeout et reprise ; rechargement, redémarrage serveur et réseau instable testés ; messages conformes aux états réels. |
| 6 — Qualification pilote | Scénarios physiques, tests réseau et sécurité, sauvegarde/restauration isolée, documentation d’exploitation et retour arrière. | 1–5 | Preuves sur appareils et versions retenus, critères mesurés, anomalies bloquantes corrigées ; validation du responsable avant données réelles. |
| 7 — Extension métier éventuelle | Transactions vente/réception correctes, concurrence, cohérence et synchronisation après décision d’autorité Flutter/web. | 0 et 1–6, puis décision métier | Tests d’intégrité et de concurrence, migration/retour arrière validés ; activation distincte du simple scan. |

L’ordre permet un pilote de scan sans prétendre résoudre d’emblée la synchronisation des ventes. Les lots peuvent être affinés en tâches et estimés après inventaire et essais TLS ; aucune durée n’est présentée comme un engagement sans mesure.

## 6. Vérification et exploitation

1. **Automatisé :** contrat API, refus systématiques, limites et validation d’entrée, expiration/rejeu/révocation, doublon même et différent contenu, isolation magasin/session, reprise depuis curseur, interruption avant/après commit. Pour toute extension métier : stock concurrent, atomicité des paiements, prix serveur, idempotence et échec de transaction.
2. **Intégration isolée :** base, ports, certificats et volumes dédiés ; tester démarrage, redémarrage, coupure/reprise réseau, PC en veille, DNS/IP modifié, sauvegarde puis restauration dans un environnement distinct. Ne pas arrêter ou réinitialiser des services ou données existants.
3. **Appareils physiques :** au minimum un Android avec Chrome et le navigateur PC effectivement utilisés ; ajouter iPhone/Safari si inclus dans le pilote. Documenter versions, modèle, réseau, certificat, autorisation caméra, luminosité, codes EAN/UPC, codes abîmés, orientation, caméra occupée/refusée, lecture répétée et coupure Wi-Fi. Les émulateurs et réponses HTTP ne remplacent pas ces preuves.
4. **Acceptation mesurée :** définir avec le responsable les cibles de temps d’association, lisibilité, taux de lecture et latence avant de les qualifier ; mesurer par exemple médiane et p95 sur un jeu représentatif et noter les erreurs. Vérifier les états hors ligne, l’accessibilité tactile et la lisibilité mobile.
5. **Exploitation :** procédures pour démarrer et arrêter le seul service dédié, changer d’adresse, révoquer un téléphone, renouveler le certificat, restaurer une sauvegarde testée, gérer perte de téléphone et incident ; surveiller état, âge des données, échecs et file en attente sans exposer les secrets ou données inutiles.

## 7. Décisions ouvertes

- Le premier déploiement cible-t-il le navigateur web du téléphone ou l’application Flutter existante ?
- L’autorité finale du magasin doit-elle être Android/SQLite ou le serveur local PostgreSQL ? Existe-t-il des données à reprendre ?
- Quel est le geste attendu après lecture : simple identification et supervision, ajout à un panier sur le PC, réception ou inventaire ? Ces opérations ont des droits et risques différents.
- Quels appareils et versions, réseau Wi-Fi et système hôte sont disponibles ? Quelle interruption du PC est acceptable ?
- Quelle politique de confiance TLS est acceptable pour les téléphones gérés, et qui conserve/révoque l’autorité locale ?
- Quels rôles, durée de session, rétention et critères de réception opérationnelle le responsable souhaite-t-il ?

## 8. État d’exécution au 18 novembre 2026

- **Lots 3 et 4 :** association, confirmation, révocation et identification partagée implémentées et testées par API sur base isolée. Le proxy de test limite les chemins publiés ; les contrôles portent sur le circuit scanner, pas sur toutes les API historiques.
- **Lot 5, partiel :** séquence transactionnelle par session, pages de 100, reprise PC par curseur et file IndexedDB du téléphone avec identifiants stables. Un test automatisé vérifie la conservation et le renvoi après échec ; le comportement du navigateur physique et ses limites de stockage restent à qualifier. La file ne se transfère jamais automatiquement vers une autre session.
- **Lot 2, partiel :** Caddy et la chaîne HTTPS ont été testés sur boucle locale avec une autorité de test, sans désactiver la vérification de certificat. Les routes métier historiques et la page PC étaient inaccessibles via le proxy de test. Aucun certificat n’a été installé sur le téléphone, aucun pare-feu de magasin ni chemin Windows/WSL vers le Wi-Fi n’a été modifié ou validé.
- **Sécurité des données :** les anciennes routes de synchronisation métier répondent 503, sans acquittement et sans avancer le curseur ; l’outbox existante est conservée. Les autres API métier et la logique de vente restent à sécuriser et qualifier ; ne pas exposer directement Next.js sur le réseau.
- **Lots 0, 1, 6 et 7 non clos :** décision de source de vérité Flutter/web, couverture d’autorisation des API historiques, tests opérationnels sur appareils et réseau du magasin, et éventuelle extension aux transactions restent ouverts. Aucun rapprochement avec des données réelles ou activation réseau du pilote n’a été réalisé. Les migrations du scanner ont été appliquées à la base locale dédiée après sauvegarde préalable dans `/tmp/tsenako-local-before-phone-20261118.dump` ; ce fichier temporaire n’est pas une sauvegarde durable.

## 9. Essai sur émulateur Android — 21 novembre 2026

- Émulateur Android 14 x86_64 installé dans un environnement Windows dédié `AndroidPilot20261119`, avec WHPX déclaré utilisable et accélération activée. L’appareil virtuel propre `tsenako_scan_clean` atteint `sys.boot_completed=1` et ADB communique sur un serveur dédié.
- Un serveur web et une base PostgreSQL isolés ont été utilisés, sans données de magasin réelles. Chrome Android a accédé à `/phone-scan` via `adb reverse` et le serveur a reçu une demande d’association depuis le navigateur Android.
- **Résultat incomplet :** Chrome et certains services Android ont affiché des messages « ne répond pas » ; le code de confirmation n’a pas pu être observé et la session de deux minutes a expiré. Aucun scan, ni confirmation croisée complète, ni reprise hors ligne n’ont été qualifiés dans cet essai.
- Ce test utilisait `http://127.0.0.1` via `adb reverse`, pas le Wi-Fi réel ni le certificat HTTPS du téléphone. Aucun test de caméra physique ou de code-barres par caméra n’a été effectué. Le test n’autorise pas à déclarer la liaison opérationnelle en magasin.
- Une première instance Windows présente des données Android corrompues et a été conservée ; l’instance `tsenako_scan_clean` est séparée. Le simulateur iOS officiel exige macOS/Xcode et n’est pas disponible sur l’hôte Windows/WSL.
