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

  @override
  void initState() {
    super.initState();
    _nameController.addListener(_onNameChanged);
    _codeController.addListener(_onCodeChanged);
    _unitController.addListener(_onUnitChanged);
    _priceController.addListener(_onPriceChanged);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _codeController.dispose();
    _unitController.dispose();
    _priceController.dispose();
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
      appBar: AppBar(
        title: Text(
          isEditing ? AppStrings.productEditTitle : AppStrings.productNewTitle,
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

    _nameController.text = state.name;
    _codeController.text = state.internalCode;
    _unitController.text = state.unit;
    _priceController.text = state.salePrice;
    _controllersSynced = true;
  }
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
