import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../app/providers.dart';
import '../data/barcode_utils.dart';

/// Résultat d'un scan.
sealed class ScanResult {
  const ScanResult();
}

class ScanFoundProduct extends ScanResult {
  const ScanFoundProduct(this.productId, {this.rawValue});
  final String productId;

  /// Valeur brute scannée, utile pour rattacher le code à un produit
  /// depuis la fiche produit (null si résolu par code interne).
  final String? rawValue;
}

class ScanUnknownBarcode extends ScanResult {
  const ScanUnknownBarcode(this.rawValue);
  final String rawValue;
}

class ScanInvalidBarcode extends ScanResult {
  const ScanInvalidBarcode(this.rawValue);
  final String rawValue;
}

/// Écran de scan de code-barre.
class BarcodeScannerScreen extends ConsumerStatefulWidget {
  const BarcodeScannerScreen({super.key});

  @override
  ConsumerState<BarcodeScannerScreen> createState() =>
      _BarcodeScannerScreenState();
}

class _BarcodeScannerScreenState extends ConsumerState<BarcodeScannerScreen> {
  final MobileScannerController _controller = MobileScannerController();
  bool _handled = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _handleBarcode(String rawValue) async {
    if (_handled) return;
    _handled = true;
    _controller.stop();

    final cleaned = _clean(rawValue);
    if (cleaned.isEmpty) {
      _popResult(const ScanInvalidBarcode(''));
      return;
    }

    final gs1Gtin = BarcodeUtils.extractGs1Gtin(cleaned);
    final codeToSearch = gs1Gtin ?? cleaned;

    if (!BarcodeUtils.isValidStandardBarcode(codeToSearch)) {
      _popResult(ScanInvalidBarcode(codeToSearch));
      return;
    }

    final storeAsync = ref.read(currentStoreProvider);
    final store = storeAsync.valueOrNull;
    if (store == null) {
      _popResult(const ScanInvalidBarcode(''));
      return;
    }

    final productRepository = ref.read(productRepositoryProvider);
    final product = await productRepository.findByBarcode(
      store.id,
      codeToSearch,
    );
    if (product != null) {
      if (mounted) {
        _popResult(ScanFoundProduct(product.id, rawValue: codeToSearch));
      }
      return;
    }

    // Recherche par code interne en fallback.
    final byInternalCode = await productRepository.findByInternalCode(
      store.id,
      codeToSearch,
    );
    if (byInternalCode != null) {
      if (mounted) {
        _popResult(ScanFoundProduct(byInternalCode.id));
      }
      return;
    }

    if (mounted) {
      _popResult(ScanUnknownBarcode(codeToSearch));
    }
  }

  void _popResult(ScanResult result) {
    Navigator.of(context).pop(result);
  }

  String _clean(String? value) {
    if (value == null) return '';
    return BarcodeUtils.normalize(value);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scanner un produit'),
        actions: [
          IconButton(
            icon: const Icon(Icons.flash_off),
            onPressed: () => _controller.toggleTorch(),
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: (capture) {
              final barcodes = capture.barcodes;
              for (final barcode in barcodes) {
                final value = barcode.rawValue;
                if (value != null && value.isNotEmpty) {
                  unawaited(_handleBarcode(value));
                  break;
                }
              }
            },
          ),
          _buildOverlay(),
        ],
      ),
    );
  }

  Widget _buildOverlay() {
    return Column(
      children: [
        Expanded(child: Container(color: Colors.black54)),
        Container(
          width: 260,
          height: 200,
          decoration: BoxDecoration(
            border: Border.all(
              color: Theme.of(context).colorScheme.primary,
              width: 2,
            ),
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        Expanded(
          child: Container(
            color: Colors.black54,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Placez le code-barre dans le cadre',
                  style: Theme.of(context).textTheme.bodyLarge
                      ?.copyWith(color: Colors.white),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
