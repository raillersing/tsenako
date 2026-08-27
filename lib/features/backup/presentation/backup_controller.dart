import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

export '../data/backup_repository.dart';
import '../data/backup_repository.dart';

/// État de l'écran de sauvegarde/export.
class BackupState {
  BackupState({
    this.isBackingUp = false,
    this.isExporting = false,
    this.isRestoring = false,
    this.lastBackupPath,
    this.lastExportPath,
    this.lastRestorePath,
    this.previewManifest,
    this.error,
  });

  final bool isBackingUp;
  final bool isExporting;
  final bool isRestoring;
  final String? lastBackupPath;
  final String? lastExportPath;
  final String? lastRestorePath;
  final Map<String, dynamic>? previewManifest;
  final String? error;

  BackupState copyWith({
    bool? isBackingUp,
    bool? isExporting,
    bool? isRestoring,
    String? lastBackupPath,
    String? lastExportPath,
    String? lastRestorePath,
    Map<String, dynamic>? previewManifest,
    String? error,
  }) {
    return BackupState(
      isBackingUp: isBackingUp ?? this.isBackingUp,
      isExporting: isExporting ?? this.isExporting,
      isRestoring: isRestoring ?? this.isRestoring,
      lastBackupPath: lastBackupPath ?? this.lastBackupPath,
      lastExportPath: lastExportPath ?? this.lastExportPath,
      lastRestorePath: lastRestorePath ?? this.lastRestorePath,
      previewManifest: previewManifest ?? this.previewManifest,
      error: error ?? this.error,
    );
  }
}

/// Controller de l'écran de sauvegarde/export local.
class BackupController extends StateNotifier<BackupState> {
  BackupController(this._repository, this._storeId) : super(BackupState());

  final BackupRepository _repository;
  final String _storeId;

  /// Sauvegarde la base de données dans le répertoire donné.
  Future<void> backupDatabase(Directory destination) async {
    state = state.copyWith(
      isBackingUp: true,
      error: null,
      lastBackupPath: null,
    );
    final result = await _repository.backupDatabaseTo(destination);
    result.when(
      success: (file) {
        state = state.copyWith(isBackingUp: false, lastBackupPath: file.path);
      },
      failure: (error) {
        state = state.copyWith(isBackingUp: false, error: _errorLabel(error));
      },
    );
  }

  /// Exporte les ventes du mois en cours au format CSV.
  Future<void> exportSalesCsv(Directory destination) async {
    state = state.copyWith(
      isExporting: true,
      error: null,
      lastExportPath: null,
    );
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, 1);
    final end = DateTime(now.year, now.month, now.day);
    final result = await _repository.exportSalesCsv(
      destination: destination,
      storeId: _storeId,
      start: start,
      end: end,
    );
    result.when(
      success: (file) {
        state = state.copyWith(isExporting: false, lastExportPath: file.path);
      },
      failure: (error) {
        state = state.copyWith(isExporting: false, error: _errorLabel(error));
      },
    );
  }

  /// Prévisualise un backup pour affichage avant restauration.
  Future<void> previewBackup(File backupFile) async {
    state = state.copyWith(error: null, previewManifest: null);
    final result = await _repository.previewBackup(backupFile);
    result.when(
      success: (manifest) {
        state = state.copyWith(previewManifest: manifest);
      },
      failure: (error) {
        state = state.copyWith(error: _errorLabel(error));
      },
    );
  }

  /// Restaure un backup validé (nécessite ré-auth propriétaire côté UI).
  Future<void> restoreBackup(File backupFile) async {
    state = state.copyWith(
      isRestoring: true,
      error: null,
      lastRestorePath: null,
    );
    final result = await _repository.restoreDatabaseFrom(backupFile);
    result.when(
      success: (file) {
        state = state.copyWith(isRestoring: false, lastRestorePath: file.path);
      },
      failure: (error) {
        state = state.copyWith(isRestoring: false, error: _errorLabel(error));
      },
    );
  }

  String _errorLabel(BackupError error) => switch (error) {
    BackupError.databaseNotFound => 'Base de données introuvable.',
    BackupError.exportDirectoryNotWritable =>
      'Répertoire non accessible en écriture.',
    BackupError.databaseError => 'Erreur lors de l\'opération.',
    BackupError.checksumMismatch => 'Checksum invalide — fichier corrompu.',
    BackupError.invalidManifest => 'Manifeste invalide ou schéma incompatible.',
    BackupError.restoreFailed =>
      'Échec de la restauration — rollback effectué.',
  };
}
