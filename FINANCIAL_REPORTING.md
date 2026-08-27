# Reporting financier interne

Tsenako est un outil de pilotage interne non certifie fiscalement ou comptablement. Les sources sont les transactions et ecritures; les instantanes servent a cloturer et auditer.

Les periodes sont aujourd'hui, hier, semaine/mois/annee en cours et precedents, et personnalisee, toutes dans le fuseau magasin. Une periode incomplete se compare a la meme portion de la periode precedente. En cas de base zero: `Non comparable`, jamais un pourcentage artificiel.

Les quatre dimensions sont Ventes, Rentabilite estimee, Tresorerie et Stock. Les formules suivent strictement `BUSINESS_RULES.md` et le cahier des charges: marge seulement si CA net positif, rotation seulement si stock moyen positif, et stock a risque seulement si valeur stock positive. Les unites incompatibles ne sont jamais additionnees.

La qualite des donnees affiche couverture des couts, depenses categorisees, dernier inventaire, nombre de stocks negatifs, corrections et rapprochement caisse. Cout absent ou depenses absentes rend toute marge/resultat concerne incomplet et explicitement estime. Les exports CSV detaille et PDF synthetique doivent produire exactement les memes totaux que l'ecran et rappeler le perimetre non certifie.

