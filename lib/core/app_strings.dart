// Strings centralisées pour l'UI de Tsenako.
// Le MVP fournit le français ; les clés sont préparées pour malgache et anglais.

abstract class AppStrings {
  // Onboarding
  static const String appName = 'Tsenako';
  static const String welcomeTitle = 'Bienvenue dans Tsenako';
  static const String welcomeSubtitle = 'Configurons votre commerce';
  static const String welcomePrivacy =
      'Ces informations restent sur ce téléphone.';
  static const String storeNameLabel = 'Nom du magasin';
  static const String storeNameRequired = 'Indiquez le nom du magasin.';
  static const String currencyTitle = 'Devise';
  static const String currencyMGA = 'Ariary malgache (MGA)';
  static const String languageTitle = 'Langue';
  static const String languageFrench = 'Français';
  static const String timezoneTitle = 'Fuseau horaire';
  static const String timezoneSystem = 'Fuseau du téléphone';
  static const String expiryThresholdsTitle = 'Seuils de péremption';
  static const String firstDayOfWeekTitle = 'Premier jour de la semaine';
  static const String fiscalYearStartTitle = 'Début de l\'exercice';
  static const String cashAccountsTitle = 'Comptes de trésorerie';
  static const String pinTitle = 'PIN propriétaire (optionnel)';
  static const String pinHint = '4 chiffres minimum si vous le définissez';
  static const String pinTooShort = 'Le PIN doit contenir au moins 4 chiffres.';
  static const String pinLoginTitle = 'Entrez votre PIN';
  static const String pinIncorrect = 'PIN incorrect.';
  static const String pinValidate = 'Valider';
  static const String pinDelete = 'Effacer';
  static const String pinReset = 'Oublier le PIN ?';
  static const String startButton = 'Commencer';
  static const String nextButton = 'Continuer';
  static const String backButton = 'Retour';
  static const String cancelButton = 'Annuler';
  static const String demoButton = 'Charger un jeu de démonstration';
  static const String demoConfirmation =
      'Le jeu de démonstration ajoutera des produits, lots et mouvements fictifs.';

  // Navigation
  static const String homeLabel = 'Accueil';
  static const String sellLabel = 'Vendre';
  static const String stockLabel = 'Stock';
  static const String alertsLabel = 'Alertes';
  static const String moreLabel = 'Plus';
  static const String homePlaceholder = 'Votre activité apparaîtra ici.';
  static const String homeNetSales = 'Ventes nettes';
  static const String homeGrossProfit = 'Marge brute';
  static const String homeActiveAlerts = 'Alertes actives';
  static const String homeStockValue = 'Valeur du stock';
  static const String homeTopProducts = 'Top produits aujourd\'hui';
  static const String homeShortcuts = 'Raccourcis';
  static const String homeNewSale = 'Nouvelle vente';
  static const String homeReceiving = 'Réception';
  static const String homeProducts = 'Produits';
  static const String sellPlaceholder =
      'Le parcours de vente sera ajouté en Phase 4.';
  static const String stockPlaceholder = 'Le catalogue sera ajouté en Phase 2.';
  static const String alertsPlaceholder =
      'Les alertes seront ajoutées en Phase 3.';
  static const String alertsTitle = 'Alertes';
  static const String alertsEmptyTitle = 'Aucune alerte';
  static const String alertsEmptySubtitle =
      'Votre stock et vos péremptions sont à jour.';
  static const String alertsAcknowledge = 'Acquitter';
  static const String retryButton = 'Réessayer';

  // Rapport de marge
  static const String profitReportTitle = 'Marge brute';
  static const String profitReportRevenue = 'Chiffre d\'affaires';
  static const String profitReportCogs = 'Coût des ventes';
  static const String profitReportGrossProfit = 'Marge brute';
  static const String profitReportMargin = 'Marge %';
  static const String profitReportEmpty = 'Aucune vente sur cette période.';
  static const String profitReportEstimate =
      'Certains coûts manquent : le résultat est une estimation.';
  static const String profitReportNotComparable = 'Non comparable';
  static const String profitReportExportPdf = 'Exporter PDF';
  static const String profitReportExportPdfSuccess = 'PDF enregistré :';
  static const String profitReportExportPdfError = 'Échec de l\'export PDF.';
  static const String profitReportExportPdfNoData = 'Aucune donnée à exporter.';

  // Sauvegarde / export
  static const String backupTitle = 'Sauvegarde';
  static const String backupDatabaseButton = 'Sauvegarder la base';
  static const String backupDatabaseSubtitle =
      'Copie la base de données dans un répertoire de votre choix.';
  static const String backupExportCsvButton = 'Exporter les ventes (CSV)';
  static const String backupExportCsvSubtitle =
      'Exporte les ventes du mois en cours au format CSV.';
  static const String backupSuccess = 'Sauvegarde enregistrée :';
  static const String backupExportSuccess = 'Export CSV enregistré :';
  static const String backupRestoreButton = 'Restaurer une sauvegarde';
  static const String backupRestoreSubtitle =
      'Sélectionne un fichier .db avec son manifeste .manifest.json';
  static const String backupRestoreSuccess = 'Restauration réussie :';
  static const String backupPreviewTitle = 'Aperçu du backup';
  static const String backupChecksumMismatch = 'Checksum invalide';
  static const String backupInvalidManifest = 'Manifeste invalide';

  static const String morePlaceholder =
      'Finances et sauvegarde seront ajoutées par phases.';

  // Produit
  static const String productNewTitle = 'Nouveau produit';
  static const String productEditTitle = 'Modifier le produit';
  static const String productNameLabel = 'Nom du produit';
  static const String productInternalCodeLabel = 'Code interne';
  static const String productUnitLabel = 'Unité (ex: kg, pc, L)';
  static const String productSalePriceLabel = 'Prix de vente (Ar)';
  static const String productCategoryLabel = 'Catégorie';
  static const String productNoCategory = 'Aucune catégorie';
  static const String productQuantityScaleLabel = 'Quantité de référence';
  static const String productQuantityScaleHint = '1000 = 1 kg, 1 = 1 pièce';
  static const String productTrackExpiryLabel = 'Gérer les dates de péremption';
  static const String productArchiveLabel = 'Archiver le produit';
  static const String productUnarchiveLabel = 'Désarchiver le produit';
  static const String productSaveButton = 'Enregistrer';
  static const String productCreateButton = 'Créer';
  static const String productNameRequired = 'Indiquez le nom du produit.';
  static const String productInternalCodeRequired = 'Indiquez un code interne.';
  static const String productInternalCodeDuplicate =
      'Ce code interne est déjà utilisé.';
  static const String productUnitRequired = 'Indiquez l\'unité.';
  static const String productPriceInvalid =
      'Le prix doit être un nombre positif.';
  static const String productQuantityScaleInvalid =
      'La quantité de référence doit être supérieure à 0.';
  static const String productCategoryNotFound =
      'La catégorie sélectionnée est invalide.';
  static const String productSaveError =
      'Erreur lors de l\'enregistrement du produit.';

  // Vente / Caisse
  static const String sellScreenTitle = 'Nouvelle vente';
  static const String cartEmptyTitle = 'Panier vide';
  static const String cartEmptySubtitle =
      'Scannez ou sélectionnez un produit pour commencer.';
  static const String cartAddProduct = 'Ajouter un produit';
  static const String cartScanProduct = 'Scanner un produit';
  static const String cartTotalLabel = 'Total';
  static const String cartPayButton = 'Payer';
  static const String cartQuantityLabel = 'Qté';
  static const String cartRemoveLine = 'Retirer';
  static const String cartProductNotFound = 'Produit introuvable.';
  static const String cartUnknownBarcode =
      'Aucun produit ne correspond à ce code-barre.';
  static const String cartOutOfStock = 'Stock insuffisant pour ce produit.';
  static const String cartOfflineQuotaExhausted =
      'Quota hors ligne épuisé pour ce produit.';
  static const String cartOfflineNotAuthorized =
      'Vente hors ligne non autorisée sur cette caisse.';
  static const String cartOfflineAuthExpired =
      'Autorisation hors ligne expirée : reconnectez la caisse.';
  static const String paymentSuccessLocalPending =
      'Vente enregistrée localement — en attente d\'envoi.';

  // Paiement
  static const String paymentTitle = 'Paiement';
  static const String paymentTotalLabel = 'Total à payer';
  static const String paymentCashAccountLabel = 'Compte de caisse';
  static const String paymentAmountTenderedLabel = 'Montant reçu (Ar)';
  static const String paymentChangeLabel = 'Monnaie à rendre';
  static const String paymentConfirmButton = 'Valider le paiement';
  static const String paymentInsufficientAmount =
      'Le montant reçu doit couvrir le total.';
  static const String paymentSuccess = 'Vente enregistrée.';

  // Journal de caisse
  static const String cashJournalTitle = 'Journal de caisse';
  static const String cashJournalEmpty = 'Aucune écriture de caisse.';
  static const String cashJournalEntrySale = 'Vente';
  static const String cashJournalEntryTransferIn = 'Transfert entrant';
  static const String cashJournalEntryTransferOut = 'Transfert sortant';
  static const String cashJournalEntryOwnerContribution = 'Apport propriétaire';
  static const String cashJournalEntryOwnerWithdrawal = 'Retrait propriétaire';
  static const String cashJournalEntryExpense = 'Dépense';
  static const String cashJournalEntrySupplierPayment = 'Paiement fournisseur';
  static const String cashJournalEntryUnknown = 'Écriture';

  // Sessions de caisse
  static const String cashSessionTitle = 'Sessions de caisse';
  static const String cashSessionNoAccount =
      'Aucun compte de caisse configuré.';
  static const String cashSessionOpen = 'Ouvrir la session';
  static const String cashSessionOpened = 'Session ouverte';
  static const String cashSessionOpenedAt = 'Ouverte le';
  static const String cashSessionAlreadyOpen =
      'Une session est déjà ouverte sur ce compte.';
  static const String cashSessionOpenSuccess = 'Session ouverte.';
  static const String cashSessionClose = 'Fermer la session';
  static const String cashSessionCloseTitle = 'Clôturer la session';
  static const String cashSessionCountedAmountLabel = 'Solde compté (Ar)';
  static const String cashSessionExpectedAmountLabel = 'Solde attendu :';
  static const String cashSessionDifferenceLabel = 'Écart :';
  static const String cashSessionClosureNoteLabel =
      'Note de clôture (optionnel)';
  static const String cashSessionCloseSuccess = 'Session clôturée.';
  static const String cashSessionAlreadyClosed =
      'Cette session est déjà clôturée.';
  static const String cashSessionNotFound = 'Session introuvable.';
  static const String cashSessionNoOpenSession = 'Aucune session ouverte.';

  // Inventaire
  static const String inventoryTitle = 'Inventaire';
  static const String inventoryCountTitle = 'Comptage';
  static const String inventoryEmpty = 'Aucun comptage';
  static const String inventoryEmptySubtitle =
      'Créez un comptage pour enregistrer un inventaire physique.';
  static const String inventoryNewCount = 'Nouveau comptage';
  static const String inventorySelectProduct = 'Sélectionner un produit';
  static const String inventoryQuantityHint = 'Ex : 1.5';
  static const String inventoryReasonTitle = 'Motif de l\'écart négatif';
  static const String inventoryReasonHint = 'Ex : casse, vol, péremption';
  static const String inventoryFinalize = 'Finaliser le comptage';
  static const String inventoryFinalizeConfirm =
      'Les écarts seront enregistrés comme mouvements de stock et l\'opération sera auditée.';
  static const String inventorySuccess =
      'Comptage finalisé et ajustements enregistrés.';
  static const String inventoryNegativeReasonRequired =
      'Un écart négatif nécessite un motif.';

  // Réception de stock
  static const String receivingTitle = 'Réception de stock';
  static const String receivingSupplierLabel = 'Fournisseur (optionnel)';
  static const String receivingDocumentNumberLabel = 'Numéro de document';
  static const String receivingDateLabel = 'Date de réception';
  static const String receivingAddProduct = 'Ajouter un produit';
  static const String receivingQuantityLabel = 'Quantité';
  static const String receivingUnitCostLabel = 'Coût unitaire (Ar)';
  static const String receivingLotLabel = 'N° de lot (optionnel)';
  static const String receivingExpiryLabel = 'Date de péremption';
  static const String receivingExpiryRequired =
      'La date de péremption est obligatoire pour ce produit.';
  static const String receivingExpiryInvalid =
      'La date de péremption ne peut pas être dans le passé.';
  static const String receivingValidateButton = 'Valider la réception';
  static const String receivingEmpty = 'Aucune ligne. Ajoutez un produit.';
  static const String receivingSuccess = 'Réception enregistrée.';
  static const String receivingDocumentRequired =
      'Indiquez un numéro de document.';
  static const String receivingDateRequired = 'Indiquez une date de réception.';
  static const String receivingNoProductSelected =
      'Sélectionnez au moins un produit.';
}
