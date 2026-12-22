# Essai du scan téléphone–PC : pilote isolé

Préparé le 22 novembre 2026 pour ce PC. Il s'agit de données fictives dans une base web distincte de la base existante et de l'application Flutter. Ne pas utiliser pour une vente réelle.

## Configuration préparée

- PC : http://127.0.0.1:3027/login ; magasin **Magasin PILOTE FICTIF**. Le PIN figure dans `~/.local/share/tsenako-pilot-20261122/identifiants.txt` (fichier privé).
- Scanner : `https://192.168.0.103:8447/phone-scan`. Le QR du PC comporte cette adresse ; le téléphone et le PC doivent être sur le même Wi-Fi. L'adresse et le relais sont propres au réseau actuel. Un changement d'adresse Wi-Fi ou WSL impose une reconfiguration.
- Deux produits fictifs : `12345678` et `4006381333931`, initialement 10 unités chacun. Le premier peut être saisi à la main ; pour essayer la caméra avec un produit disponible, ajouter son code-barres au catalogue du pilote.
- Seules la page scanner, ses ressources et son API sont exposées par le proxy. Le relais Windows n'accepte que des adresses du sous-réseau `192.168.0.0/24` et s'arrête automatiquement après huit heures. Le pare-feu Windows et la communication depuis un téléphone physique restent à vérifier ; le profil Wi-Fi est actuellement public.
- Certificat racine **public uniquement** : `C:\Users\raillersing\AppData\Local\Tsenako\PilotScan20261122\tsenako-pilot-root.crt`. Empreinte SHA-256 : `5B:0B:B5:9B:85:EE:27:10:66:41:7D:76:F5:F6:51:A6:7E:3F:B2:4D:93:40:20:41:7E:DE:CA:DD:51:9E:62:B0`. La clé privée reste dans le répertoire privé WSL : ne jamais la copier.

L'autorité locale donne une confiance large aux certificats qu'elle émet : ne l'installer que sur un appareil de test de confiance, vérifier l'empreinte par un canal sûr et la retirer après l'essai. Copier le certificat public sur le téléphone par un canal contrôlé, puis l'installer comme autorité de certification dans les réglages de sécurité de l'appareil. Sur iPhone, activer ensuite explicitement la confiance totale dans les réglages de confiance des certificats. Les menus varient selon l'appareil. Ne pas contourner un avertissement TLS. Si l'appareil ou la politique de sécurité interdit les autorités personnelles, il faudra une autre solution de certificat.

## Parcours à exécuter avec le téléphone

1. Sur le PC, ouvrir la page de connexion, choisir le magasin fictif et saisir son PIN. Ouvrir `/scan-link` et cliquer sur **Associer un téléphone**.
2. Après avoir installé le certificat, utiliser la caméra du téléphone pour ouvrir le QR avant son expiration de deux minutes. Vérifier que le magasin et le même code à six chiffres sont affichés sur les deux appareils ; confirmer sur le PC.
3. Autoriser la caméra, scanner un code connu du catalogue et vérifier son nom sur le téléphone et sur le PC. Scanner un code inconnu et vérifier qu'il est indiqué comme tel. Vérifier aussi la saisie manuelle. Un scan identifie un produit : il ne modifie pas le stock.
4. Laisser la page du téléphone ouverte ; couper temporairement son Wi-Fi, saisir un code, vérifier l'état en attente puis rétablir le Wi-Fi. Vérifier l'arrivée d'un seul événement sur le PC. Ne pas effacer les données du navigateur : les scans d'une ancienne session ne sont pas transférés automatiquement à une nouvelle session.
5. Sur le PC, effectuer une réception puis une vente fictives et comparer les quantités et montants. Pour la vente, ouvrir d'abord une session de caisse si l'interface le demande.
6. Terminer la liaison ou se déconnecter sur le PC, puis vérifier que le téléphone ne peut plus transmettre. Retirer l'autorité de test du téléphone après l'essai.

Noter modèle et versions du téléphone/navigateur, réseau, résultats, délais, anomalies et captures sans PIN, QR, cookies ni données personnelles. La connexion HTTPS a été vérifiée depuis Windows avec l'autorité de test, mais pas depuis un téléphone. Si l'accès depuis le Wi-Fi échoue, contrôler isolation des clients et pare-feu Windows ; ne pas élargir l'accès Internet.

## Sauvegarde de test et limites

La sauvegarde initiale du pilote se trouve dans `~/.local/share/tsenako-pilot-20261122/pilot-initial.dump`. Elle a été restaurée sur la base distincte `tsenako_pilot_restore_20261122` et vérifiée : un magasin, deux produits et deux mouvements. Ce n'est pas une sauvegarde de la base existante ni une sauvegarde automatique des essais ultérieurs.

Le pilote utilise `tsenako_pilot_ops_20261122` sur le conteneur PostgreSQL de test `tsenako-phone-scan-test`, et non la base locale existante. Le PC et le téléphone n'ont pas encore été qualifiés avec la caméra physique. La synchronisation métier historique, la validation d'inventaire et l'export de sauvegarde de l'application restent désactivés. Les tests de l'ensemble de l'application et l'utilisation de données réelles ne sont pas autorisés par cet essai.
