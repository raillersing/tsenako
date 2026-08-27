# Securite et sauvegarde

La base et les photos sont dans le stockage prive. Aucun PIN, secret, contenu de sauvegarde ou donnees personnelles completes ne va dans les logs. Le PIN est hache avec sel unique par une bibliotheque maintenue; les cles de chiffrement sont stockees via le Keystore. Camera et notifications sont demandees juste avant usage et le refus ne bloque pas la saisie manuelle.

Une reauthentification proprietaire est requise pour restauration, annulation, stock negatif, vente expiree forcee, ajustement sensible, correction de tresorerie, operation sur jour cloture et regeneration de cloture.

La sauvegarde complete est une archive chiffree exportee via le selecteur systeme. Son manifeste contient schema, application, date UTC, magasin, compteurs et checksum. La restauration analyse et previsualise, valide checksum/schema/contraintes, cree une sauvegarde de securite, remplace atomiquement puis rollback sur echec. CSV est un export lisible, jamais une sauvegarde. Les regles Android Auto Backup seront explicites et testees.

