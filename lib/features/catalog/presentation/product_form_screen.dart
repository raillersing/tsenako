import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../../../app/providers.dart';
import '../../../app/theme/tokens.dart';
import '../../../app/widgets/money_text.dart';
import '../../../core/app_strings.dart';
import '../../../core/id_utils.dart';
import '../../../database/app_database.dart';
import 'barcode_scanner_screen.dart';
import 'product_form_controller.dart';

class ProductFormScreen extends ConsumerStatefulWidget {
  const ProductFormScreen({super.key, this.product, this.initialBarcode});

  final Product? product;

  /// Code-barres scanné avant l'ouverture du formulaire (produit inconnu
  /// rencontré au scan en réception) : pré-rattaché à la création.
  final String? initialBarcode;

  @override
  ConsumerState<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends ConsumerState<ProductFormScreen> {
  /// Clé famille : (produit édité, code-barres initial pré-scanné).
  AutoDisposeStateNotifierProvider<ProductFormController, ProductFormState>
  get _formProvider =>
      productFormControllerProvider((widget.product, widget.initialBarcode));

  final _nameController = TextEditingController();
  final _codeController = TextEditingController();
  final _unitController = TextEditingController();
  final _priceController = TextEditingController();
  final _costController = TextEditingController();
  bool _syncingControllers = false;

  @override
  void initState() {
    super.initState();
    _nameController.addListener(_onNameChanged);
    _codeController.addListener(_onCodeChanged);
    _unitController.addListener(_onUnitChanged);
    _priceController.addListener(_onPriceChanged);
    _costController.addListener(_onCostChanged);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _codeController.dispose();
    _unitController.dispose();
    _priceController.dispose();
    _costController.dispose();
    super.dispose();
  }

  void _onNameChanged() {
    if (_syncingControllers) return;
    ref.read(_formProvider.notifier).setName(_nameController.text);
  }

  void _onCodeChanged() {
    if (_syncingControllers) return;
    ref.read(_formProvider.notifier).setInternalCode(_codeController.text);
  }

  void _onUnitChanged() {
    if (_syncingControllers) return;
    ref.read(_formProvider.notifier).setUnit(_unitController.text);
  }

  void _onPriceChanged() {
    if (_syncingControllers) return;
    ref.read(_formProvider.notifier).setSalePrice(_priceController.text);
  }

  void _onCostChanged() {
    if (_syncingControllers) return;
    ref.read(_formProvider.notifier).setCostPrice(_costController.text);
  }

  /// Sélectionne une photo de produit (galerie ou appareil photo), la copie
  /// dans le stockage privé de l'app (aucun réseau — contrainte
  /// ARCHITECTURE.md) et stocke le chemin local.
  Future<void> _pickImage() async {
    if (!mounted) return;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Galerie'),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Appareil photo'),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;

    String? path;
    if (source == ImageSource.camera) {
      final photo = await ImagePicker().pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
      );
      path = photo?.path;
    } else {
      final result = await FilePicker.pickFiles(type: FileType.image);
      if (result.isNotEmpty) path = result.first.path;
    }
    if (path == null) return;

    final dir = await getApplicationDocumentsDirectory();
    final imagesDir = Directory('${dir.path}/product-images');
    await imagesDir.create(recursive: true);
    final extension = path.split('.').last.toLowerCase();
    final target = File('${imagesDir.path}/${IdUtils.newId()}.$extension');
    await File(path).copy(target.path);

    if (mounted) {
      ref.read(_formProvider.notifier).setImageUrl(target.path);
    }
  }

  Future<void> _scanBarcode() async {
    final result = await Navigator.of(context).push<ScanResult>(
      MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
    );
    if (!mounted || result == null) return;
    final controller = ref.read(_formProvider.notifier);
    switch (result) {
      case ScanUnknownBarcode(:final rawValue):
        await controller.addScannedBarcode(rawValue);
      case ScanFoundProduct(:final productId, :final rawValue):
        final same = widget.product != null && productId == widget.product!.id;
        if (same) {
          await controller.addScannedBarcode(rawValue ?? '');
        } else {
          controller.setBarcodeError(
            'Ce code-barres appartient déjà à un autre produit.',
          );
        }
      case ScanInvalidBarcode(:final rawValue):
        controller.setBarcodeError(
          rawValue.isEmpty
              ? 'Code-barre invalide ou non standard.'
              : 'Code-barre invalide : $rawValue',
        );
    }
  }

  Future<void> _save() async {
    await ref.read(_formProvider.notifier).save();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(_formProvider);
    final isEditing = widget.product != null;
    final theme = Theme.of(context);

    // Synchronise les controllers au premier chargement ou après initialisation.
    _syncControllers(state);

    ref.listen<ProductFormState>(_formProvider, (previous, next) {
      if (next.savedProduct != null && context.mounted) {
        Navigator.of(context).pop(true);
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isEditing ? AppStrings.productEditTitle : AppStrings.productNewTitle,
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w900),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: MediaQuery.of(context).size.height - kToolbarHeight - 32,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Photo locale (galerie) — aucun réseau impliqué.
              _ImageTile(
                path: state.imageUrl,
                onPick: state.saving ? null : _pickImage,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: AppStrings.productNameLabel,
                  border: OutlineInputBorder(),
                ),
                textInputAction: TextInputAction.next,
                enabled: !state.saving,
                maxLength: 150,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _codeController,
                decoration: const InputDecoration(
                  labelText: AppStrings.productInternalCodeLabel,
                  border: OutlineInputBorder(),
                ),
                textInputAction: TextInputAction.next,
                enabled: !state.saving,
                maxLength: 40,
              ),
              const SizedBox(height: 8),
              _BarcodeChips(formProvider: _formProvider, onScan: _scanBarcode),
              const SizedBox(height: 16),
              TextField(
                controller: _unitController,
                decoration: const InputDecoration(
                  labelText: AppStrings.productUnitLabel,
                  border: OutlineInputBorder(),
                ),
                textInputAction: TextInputAction.next,
                enabled: !state.saving,
                maxLength: 20,
              ),
              const SizedBox(height: 8),
              _UnitChips(
                formProvider: _formProvider,
                controller: _unitController,
                enabled: !state.saving,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _costController,
                decoration: const InputDecoration(
                  labelText: 'Prix de revient (Ar)',
                  border: OutlineInputBorder(),
                  hintText: '3000',
                ),
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9., ]')),
                ],
                textInputAction: TextInputAction.next,
                enabled: !state.saving,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _priceController,
                decoration: const InputDecoration(
                  labelText: AppStrings.productSalePriceLabel,
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9., ]')),
                ],
                textInputAction: TextInputAction.next,
                enabled: !state.saving,
              ),
              const SizedBox(height: 12),
              Consumer(
                builder: (context, margeRef, _) {
                  final target = ref.watch(marginTargetControllerProvider);
                  return _MargeCard(state: state, targetPercent: target);
                },
              ),
              const SizedBox(height: 16),
              _CategoryDropdown(formProvider: _formProvider, state: state),
              const SizedBox(height: 12),
              // L'échelle est déduite de l'unité : inutile de connaître
              // « 1000 = 1 kg » pour créer un produit correct.
              Row(
                children: [
                  Icon(
                    Icons.straighten,
                    size: 16,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Mesure de vente : ${_measureLabel(state, _unitController.text)}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              Theme(
                data: theme.copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(horizontal: 4),
                  title: const Text('Réglage avancé'),
                  subtitle: const Text(AppStrings.productQuantityScaleLabel),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: TextField(
                        decoration: const InputDecoration(
                          labelText: AppStrings.productQuantityScaleLabel,
                          helperText: AppStrings.productQuantityScaleHint,
                          border: OutlineInputBorder(),
                        ),
                        keyboardType: TextInputType.number,
                        enabled: !state.saving,
                        controller: TextEditingController(
                          text: state.quantityScale.toString(),
                        ),
                        onChanged: (value) {
                          final parsed = int.tryParse(
                            value.replaceAll(' ', ''),
                          );
                          if (parsed != null && parsed > 0) {
                            ref
                                .read(_formProvider.notifier)
                                .setQuantityScale(parsed);
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                title: const Text(AppStrings.productTrackExpiryLabel),
                value: state.trackExpiry,
                onChanged: state.saving
                    ? null
                    : (value) => ref
                          .read(_formProvider.notifier)
                          .setTrackExpiry(value),
              ),
              if (state.error != null) ...[
                const SizedBox(height: 16),
                Text(
                  state.error!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ],
              const SizedBox(height: 24),
              SizedBox(
                height: 56,
                child: FilledButton(
                  onPressed: state.saving || !state.isValid ? null : _save,
                  child: state.saving
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(
                          isEditing
                              ? AppStrings.productSaveButton
                              : AppStrings.productCreateButton,
                        ),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  bool _controllersSynced = false;

  void _syncControllers(ProductFormState state) {
    if (_controllersSynced) return;
    if (state.categories.isEmpty && widget.product == null) return;

    _syncingControllers = true;
    _nameController.text = state.name;
    _codeController.text = state.internalCode;
    _unitController.text = state.unit;
    _priceController.text = state.salePrice;
    _costController.text = state.costPrice;
    _syncingControllers = false;
    _controllersSynced = true;
  }
}

/// Photo du produit : aperçu fichier local + bouton de sélection galerie.
class _ImageTile extends StatelessWidget {
  const _ImageTile({required this.path, required this.onPick});

  final String? path;
  final VoidCallback? onPick;

  @override
  Widget build(BuildContext context) {
    final hasImage = path != null && path!.isNotEmpty;
    return Container(
      height: 140,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (hasImage)
            Image.file(
              File(path!),
              fit: BoxFit.cover,
              errorBuilder: (context, error, stack) =>
                  const Center(child: Icon(Icons.image_outlined, size: 40)),
            )
          else
            const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.image_outlined, size: 32),
                  SizedBox(height: 4),
                  Text('Aucune photo', style: TextStyle(fontSize: 12)),
                ],
              ),
            ),
          Positioned(
            bottom: 8,
            right: 8,
            child: FilledButton.tonalIcon(
              onPressed: onPick,
              icon: const Icon(Icons.photo_library_outlined, size: 18),
              label: Text(hasImage ? 'Changer' : 'Choisir une photo'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Unités suggérées : un tap remplit le champ, un tap sur une chip active
/// la réinitialise à vide.
class _UnitChips extends ConsumerWidget {
  const _UnitChips({
    required this.formProvider,
    required this.controller,
    required this.enabled,
  });

  static const _suggestions = ['pc', 'kg', 'g', 'L', 'bte', 'paquet', 'sachet'];

  final AutoDisposeStateNotifierProvider<
    ProductFormController,
    ProductFormState
  >
  formProvider;
  final TextEditingController controller;
  final bool enabled;

  /// Échelle interne déduite de l'unité : les ventes au kg/L se saisissent
  /// en sous-unités (g/mL), tout le reste se compte entier.
  static int _scaleForUnit(String unit) => switch (unit.trim().toLowerCase()) {
    'kg' || 'l' => 1000,
    _ => 1,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = controller.text.trim().toLowerCase();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final unit in _suggestions)
          ChoiceChip(
            label: Text(unit),
            selected: current == unit,
            onSelected: enabled
                ? (selected) {
                    controller.text = selected ? unit : '';
                    if (selected) {
                      ref
                          .read(formProvider.notifier)
                          .setQuantityScale(_scaleForUnit(unit));
                    }
                  }
                : null,
          ),
      ],
    );
  }
}

/// Chips des codes-barres attachés + bouton scanner.
class _BarcodeChips extends ConsumerWidget {
  const _BarcodeChips({required this.formProvider, required this.onScan});

  final AutoDisposeStateNotifierProvider<
    ProductFormController,
    ProductFormState
  >
  formProvider;
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(formProvider);
    final saved = state.barcodes;
    final pending = state.pendingBarcodes;
    final hasAny = saved.isNotEmpty || pending.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasAny) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final barcode in saved)
                InputChip(
                  avatar: const Icon(Icons.qr_code_2, size: 18),
                  label: Text(barcode.rawCode),
                  onDeleted: () => ref
                      .read(formProvider.notifier)
                      .deactivateBarcode(barcode),
                ),
              for (final code in pending)
                InputChip(
                  avatar: const Icon(Icons.qr_code_2, size: 18),
                  label: Text(code),
                  onDeleted: () => ref
                      .read(formProvider.notifier)
                      .removePendingBarcode(code),
                ),
            ],
          ),
          const SizedBox(height: 4),
        ],
        ActionChip(
          avatar: const Icon(Icons.qr_code_scanner, size: 18),
          label: const Text('Scanner un code-barres'),
          onPressed: onScan,
        ),
        if (state.barcodeError != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              state.barcodeError!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    );
  }
}

class _MargeCard extends StatelessWidget {
  const _MargeCard({required this.state, required this.targetPercent});

  final ProductFormState state;

  /// Cible de marge du magasin (réglage) : au-dessus, la marge est vertueuse ;
  /// en dessous, ambre ; négative, rouge.
  final int targetPercent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final pct = state.marginPercent;
    final val = state.marginMinor;
    final color = pct == null
        ? scheme.onSurfaceVariant
        : pct < 0
        ? scheme.error
        : pct < targetPercent
        ? (isLight ? TColors.mangoDark : scheme.secondary)
        : (isLight ? TColors.green700 : scheme.primary);
    final bg = pct == null
        ? scheme.surfaceContainerHighest
        : pct < 0
        ? scheme.errorContainer
        : pct < targetPercent
        ? scheme.secondaryContainer
        : scheme.primaryContainer;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          Text(
            'Marge • cible $targetPercent%',
            style: const TextStyle(
              fontSize: 11,
              letterSpacing: 0.08,
              fontWeight: FontWeight.w700,
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (pct == null)
                Text(
                  'Renseigne coût et vente',
                  style: TextStyle(color: color, fontWeight: FontWeight.w700),
                )
              else ...[
                Text(
                  '${pct.toStringAsFixed(1)}%',
                  style: TextStyle(
                    fontFamily: TFonts.display,
                    fontWeight: FontWeight.w800,
                    fontSize: 22,
                    color: color,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  formatMoneyAr(val ?? 0),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: color,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Libellé lisible de la mesure de vente, déduite de l'échelle interne
/// (choisie automatiquement à partir de l'unité).
String _measureLabel(ProductFormState state, String unit) {
  final scale = state.quantityScale;
  final u = unit.trim().isEmpty ? '' : ' $unit';
  if (scale >= 1000) {
    return 'au poids / volume : 1$u = $scale unités internes';
  }
  return 'à la pièce : 1$u = 1 unité interne';
}

class _CategoryDropdown extends ConsumerWidget {
  const _CategoryDropdown({required this.formProvider, required this.state});

  final AutoDisposeStateNotifierProvider<
    ProductFormController,
    ProductFormState
  >
  formProvider;
  final ProductFormState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = [
      const DropdownMenuItem<String?>(
        value: null,
        child: Text(AppStrings.productNoCategory),
      ),
      ...state.categories.map(
        (c) => DropdownMenuItem<String?>(value: c.id, child: Text(c.name)),
      ),
    ];

    return InputDecorator(
      decoration: const InputDecoration(
        labelText: AppStrings.productCategoryLabel,
        border: OutlineInputBorder(),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          isExpanded: true,
          value: state.categoryId,
          items: items,
          onChanged: state.saving
              ? null
              : (value) => ref.read(formProvider.notifier).setCategory(value),
        ),
      ),
    );
  }
}
