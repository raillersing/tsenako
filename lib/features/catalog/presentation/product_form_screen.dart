import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/app_strings.dart';
import '../../../database/app_database.dart';
import 'product_form_controller.dart';

class ProductFormScreen extends ConsumerStatefulWidget {
  const ProductFormScreen({super.key, this.product});

  final Product? product;

  @override
  ConsumerState<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends ConsumerState<ProductFormScreen> {
  final _nameController = TextEditingController();
  final _codeController = TextEditingController();
  final _unitController = TextEditingController();
  final _priceController = TextEditingController();
  final _costController = TextEditingController();
  final _imageController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _nameController.addListener(_onNameChanged);
    _codeController.addListener(_onCodeChanged);
    _unitController.addListener(_onUnitChanged);
    _priceController.addListener(_onPriceChanged);
    _costController.addListener(_onCostChanged);
    _imageController.addListener(_onImageChanged);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _codeController.dispose();
    _unitController.dispose();
    _priceController.dispose();
    _costController.dispose();
    _imageController.dispose();
    super.dispose();
  }

  void _onNameChanged() {
    ref
        .read(productFormControllerProvider(widget.product).notifier)
        .setName(_nameController.text);
  }

  void _onCodeChanged() {
    ref
        .read(productFormControllerProvider(widget.product).notifier)
        .setInternalCode(_codeController.text);
  }

  void _onUnitChanged() {
    ref
        .read(productFormControllerProvider(widget.product).notifier)
        .setUnit(_unitController.text);
  }

  void _onPriceChanged() {
    ref
        .read(productFormControllerProvider(widget.product).notifier)
        .setSalePrice(_priceController.text);
  }

  void _onCostChanged() {
    ref.read(productFormControllerProvider(widget.product).notifier).setCostPrice(_costController.text);
  }

  void _onImageChanged() {
    ref.read(productFormControllerProvider(widget.product).notifier).setImageUrl(_imageController.text.isEmpty ? null : _imageController.text);
  }

  Future<void> _save() async {
    await ref
        .read(productFormControllerProvider(widget.product).notifier)
        .save();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(productFormControllerProvider(widget.product));
    final isEditing = widget.product != null;
    final theme = Theme.of(context);

    // Synchronise les controllers au premier chargement ou après initialisation.
    _syncControllers(state);

    ref.listen<ProductFormState>(
      productFormControllerProvider(widget.product),
      (previous, next) {
        if (next.savedProduct != null && context.mounted) {
          Navigator.of(context).pop(true);
        }
      },
    );

    return Scaffold(
      backgroundColor: Theme.of(context).brightness == Brightness.light ? const Color(0xFFFCFCF9) : theme.scaffoldBackgroundColor,
      appBar: AppBar(title: Text(isEditing ? AppStrings.productEditTitle : AppStrings.productNewTitle, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900))),
      body: Stack(children: [
        Positioned.fill(child: CustomPaint(painter: _ProductHashPainter(color: const Color(0xFFEAE8E0).withValues(alpha: 0.35)))),
        SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: MediaQuery.of(context).size.height - kToolbarHeight - 32),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              // Image
              if (state.imageUrl != null && state.imageUrl!.isNotEmpty)
                Container(
                  height: 140,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: theme.dividerColor)),
                  clipBehavior: Clip.antiAlias,
                  child: Image.network(state.imageUrl!, fit: BoxFit.cover, errorBuilder: (context, error, stack) => const Icon(Icons.image, size: 40)),
                )
              else
                Container(
                  height: 100,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: theme.dividerColor, style: BorderStyle.solid)),
                  child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.image_outlined, size: 32), SizedBox(height: 4), Text('Aucune image', style: TextStyle(fontSize: 12))]),
                ),
              const SizedBox(height: 8),
              TextField(
                controller: _imageController,
                decoration: const InputDecoration(labelText: 'URL image (optionnel)', border: OutlineInputBorder(), hintText: 'https://...'),
                enabled: !state.saving,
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
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _costController,
                      decoration: const InputDecoration(labelText: 'Prix de revient (Ar)', border: OutlineInputBorder(), hintText: '3000'),
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9., ]'))],
                      enabled: !state.saving,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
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
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _MargeCard(state: state),
              const SizedBox(height: 16),
              _CategoryDropdown(product: widget.product, state: state),
              const SizedBox(height: 16),
              TextField(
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
                  final parsed = int.tryParse(value.replaceAll(' ', ''));
                  if (parsed != null && parsed > 0) {
                    ref
                        .read(
                          productFormControllerProvider(widget.product)
                              .notifier,
                        )
                        .setQuantityScale(parsed);
                  }
                },
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                title: const Text(AppStrings.productTrackExpiryLabel),
                value: state.trackExpiry,
                onChanged: state.saving
                    ? null
                    : (value) => ref
                          .read(
                            productFormControllerProvider(widget.product)
                                .notifier,
                          )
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
            ]),
          ),
        ),
      ]),
    );
  }

  bool _controllersSynced = false;

  void _syncControllers(ProductFormState state) {
    if (_controllersSynced) return;
    if (state.categories.isEmpty && widget.product == null) return;

    _nameController.text = state.name;
    _codeController.text = state.internalCode;
    _unitController.text = state.unit;
    _priceController.text = state.salePrice;
    _costController.text = state.costPrice;
    _imageController.text = state.imageUrl ?? '';
    _controllersSynced = true;
  }
}

class _MargeCard extends StatelessWidget {
  const _MargeCard({required this.state});
  final ProductFormState state;
  @override
  Widget build(BuildContext context) {
    final pct = state.marginPercent;
    final val = state.marginMinor;
    final color = pct == null ? Theme.of(context).colorScheme.onSurfaceVariant : pct < 0 ? Theme.of(context).colorScheme.error : pct < 20 ? const Color(0xFF9A5A0A) : const Color(0xFF0B6B4D);
    final bg = pct == null ? Theme.of(context).colorScheme.surfaceContainerHighest : pct < 0 ? const Color(0xFFFEF2F2) : pct < 20 ? const Color(0xFFFFF7ED) : const Color(0xFFEAF7EF);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: color.withValues(alpha: 0.3))),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Marge', style: TextStyle(fontSize: 11, letterSpacing: 0.08, fontWeight: FontWeight.w700)),
            Text(pct == null ? 'Renseigne coût et vente' : '${pct.toStringAsFixed(1)}% • Ar ${val ?? 0}', style: TextStyle(color: color, fontWeight: FontWeight.w700)),
          ]),
          Icon(Icons.trending_up, color: color),
        ],
      ),
    );
  }
}

class _ProductHashPainter extends CustomPainter {
  _ProductHashPainter({required this.color});
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color..strokeWidth = 1..style = PaintingStyle.stroke;
    const step = 16.0;
    for (double x = -size.height; x < size.width; x += step) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), p);
    }
  }
  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _CategoryDropdown extends ConsumerWidget {
  const _CategoryDropdown({required this.product, required this.state});

  final Product? product;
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
              : (value) => ref
                    .read(productFormControllerProvider(product).notifier)
                    .setCategory(value),
        ),
      ),
    );
  }
}
