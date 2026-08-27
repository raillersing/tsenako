import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/result.dart';
import '../../../database/app_database.dart';
import '../data/category_repository.dart';

class CategoryFormScreen extends ConsumerStatefulWidget {
  const CategoryFormScreen({super.key, this.category});

  final Category? category;

  @override
  ConsumerState<CategoryFormScreen> createState() => _CategoryFormScreenState();
}

class _CategoryFormScreenState extends ConsumerState<CategoryFormScreen> {
  final _nameController = TextEditingController();
  final _colorController = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.category != null) {
      _nameController.text = widget.category!.name;
      _colorController.text = widget.category!.colorHex ?? '';
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _colorController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Le nom est obligatoire.');
      return;
    }

    final storeAsync = ref.read(currentStoreProvider);
    final store = storeAsync.valueOrNull;
    if (store == null) {
      setState(() => _error = 'Aucun magasin configuré.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final repository = ref.read(categoryRepositoryProvider);
    final colorHex = _colorController.text.trim().isEmpty
        ? null
        : _colorController.text.trim();

    final AppResult<Category, CategoryError> result;
    if (widget.category == null) {
      result = await repository.create(
        storeId: store.id,
        name: name,
        colorHex: colorHex,
      );
    } else {
      result = await repository.update(
        id: widget.category!.id,
        storeId: store.id,
        name: name,
        colorHex: colorHex,
      );
    }

    result.when(
      success: (_) {
        if (mounted) {
          Navigator.of(context).pop(true);
        }
      },
      failure: (error) {
        setState(() {
          _saving = false;
          _error = switch (error) {
            CategoryError.duplicateName => 'Une catégorie porte déjà ce nom.',
            CategoryError.nameTooShort => 'Le nom est trop court.',
            CategoryError.nameTooLong => 'Le nom est trop long (max 80).',
            _ => 'Erreur lors de l\'enregistrement.',
          };
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.category != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(isEditing ? 'Modifier la catégorie' : 'Nouvelle catégorie'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Nom de la catégorie',
                border: OutlineInputBorder(),
              ),
              textInputAction: TextInputAction.next,
              enabled: !_saving,
              maxLength: 80,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _colorController,
              decoration: const InputDecoration(
                labelText: 'Couleur (hex, ex: #FF0000)',
                border: OutlineInputBorder(),
                helperText: 'Optionnel',
              ),
              textInputAction: TextInputAction.done,
              enabled: !_saving,
            ),
            if (_error != null) ...[
              const SizedBox(height: 16),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const Spacer(),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(isEditing ? 'Enregistrer' : 'Créer'),
            ),
          ],
        ),
      ),
    );
  }
}
