# Tsenako sur iPhone

## État de cette livraison

Le projet iOS a été ajouté depuis le modèle du SDK Flutter local : application **Tsenako**, identifiant `com.tsenako.tsenako`, cible minimale **iOS 15.0**, version issue de `pubspec.yaml` (2.9.1+8 à la préparation).

Sont configurés : caméra pour scanner/photographier, accès à la photothèque pour les produits, ouverture des documents sur place, Keychain pour le stockage sécurisé, notifications iOS et leur délégation native. Les dépendances avec intégrations natives ont été inspectées ; le Podfile permet l’intégration CocoaPods des plugins qui la nécessitent.

**Aucun `.ipa` compilé ou signé n’est fourni à ce stade.** L’environnement actuel est Linux/Windows, sans Xcode. La compilation native, la résolution des dépendances Apple et les parcours sur iPhone restent à vérifier sur Mac. Le test de notifications simule le canal natif ; il ne prouve pas la réception sur iPhone. Les icônes générées par Flutter restent provisoires.

Vérifications effectuées : analyse Flutter sans problème, test du canal de notifications iOS réussi, six tests des alertes réussis, syntaxe des plist/entitlements/ressources XML valide, script Bash et `git diff --check` valides. Le script refuse explicitement de compiler sous Linux.

## Préparer le Mac

1. Installer Xcode, ses outils en ligne de commande et le simulateur iOS. Accepter sa licence et terminer sa première configuration.
2. Installer le SDK Flutter compatible avec Dart **3.13.1 ou supérieur** dans la série Dart 3. Utiliser de préférence la même version Flutter que le projet (3.47.1 lors de cette préparation).
3. Installer CocoaPods pour les plugins qui en ont besoin. Vérifier `flutter doctor -v`.
4. Copier les sources sur le Mac, ou décompresser le paquet de transfert, puis ouvrir un terminal à la racine.

```bash
flutter pub get
bash scripts/build_ios.sh simulator
open ios/Runner.xcworkspace
```

Le mode `device` compile pour appareil **sans signature** : son résultat n’est pas directement installable.

## Installer sur votre iPhone

1. Brancher l’iPhone au Mac, accepter la relation de confiance et activer le mode développeur si demandé.
2. Ouvrir `ios/Runner.xcworkspace` dans Xcode. Sélectionner la cible **Runner**, puis **Signing & Capabilities**.
3. Activer **Automatically manage signing** et sélectionner votre **Team** Apple. Adapter le Bundle Identifier si Apple indique qu’il n’est pas disponible ; conserver le même identifiant pour les mises à jour ultérieures.
4. Sélectionner l’iPhone et lancer **Run** dans Xcode, ou :

```bash
flutter devices
flutter run -d IDENTIFIANT_IPHONE
```

Ne pas transmettre les certificats, mots de passe ou clés Apple dans le chat. Configurer la signature dans Xcode sur le Mac.

## Générer un IPA / distribuer via TestFlight

Après configuration de la signature et de l’application dans votre compte Apple :

```bash
bash scripts/build_ios.sh ipa
```

L’archive est produite sous `build/ios/archive/` et, si l’export signé réussit, l’IPA sous `build/ios/ipa/`. La distribution App Store/TestFlight nécessite l’adhésion au programme Apple Developer et la configuration App Store Connect. Aucun téléversement ni publication n’est effectué par le script.

## Validation nécessaire sur iPhone

- Première utilisation, création et modification du produit, photo caméra/photothèque.
- Lecture d’un code-barres physique, refus puis réactivation de la permission caméra.
- Réception, vente et paiement ; contrôle du stock et de la caisse après relancement et hors connexion.
- Import Excel depuis Fichiers, exports PDF/CSV, sauvegarde chiffrée et restauration depuis Fichiers/iCloud.
- PIN et persistance des secrets Keychain après relancement/mise à jour.
- Notifications avec permission accordée/refusée et réception en arrière-plan.
- Clavier, zones sûres, texte agrandi et navigation sur les tailles d’iPhone ciblées.

## Références

- [Compilation et distribution iOS — Flutter](https://docs.flutter.dev/deployment/ios)
- [Configuration iOS — Flutter](https://docs.flutter.dev/platform-integration/ios/setup)
- [Scanner et permission caméra](https://pub.dev/packages/mobile_scanner)
- [Stockage sécurisé et Keychain](https://pub.dev/packages/flutter_secure_storage)
