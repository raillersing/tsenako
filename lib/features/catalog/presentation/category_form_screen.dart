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
  String? _colorHex;
  bool _saving = false;
  String? _error;

  /// Palette de couleurs proposée au doigt : 12 teintes franches, bien
  /// distinctes entre elles, lisible en clair comme en sombre.
  static const _palette = <String, Color>{
    '#EF4444': Color(0xFFEF4444),
    '#F97316': Color(0xFFF97316),
    '#EAB308': Color(0xFFEAB308),
    '#84CC16': Color(0xFF84CC16),
    '#16A34A': Color(0xFF16A34A),
    '#14B8A6': Color(0xFF14B8A6),
    '#0EA5E9': Color(0xFF0EA5E9),
    '#3B82F6': Color(0xFF3B82F6),
    '#8B5CF6': Color(0xFF8B5CF6),
    '#EC4899': Color(0xFFEC4899),
    '#8D6E63': Color(0xFF8D6E63),
    '#64748B': Color(0xFF64748B),
  };

  @override
  void initState() {
    super.initState();
    if (widget.category != null) {
      _nameController.text = widget.category!.name;
      _colorHex = widget.category!.colorHex;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Le nom est obligatoire.');
      return;
    }

    // On attend la résolution plutôt que de lire la valeur instantanée :
    // un tap rapide pendant le chargement ne doit pas perdre le magasin.
    final store = await ref.read(currentStoreProvider.future);
    if (store == null) {
      setState(() => _error = 'Aucun magasin configuré.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final repository = ref.read(categoryRepositoryProvider);
    final colorHex = (_colorHex == null || _colorHex!.isEmpty)
        ? null
        : _colorHex;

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
            Text(
              'Couleur (optionnel)',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: _buildSwatches(),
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

  /// Pastilles de la palette + la couleur existante de la catégorie si elle
  /// vient d'une autre palette (elle reste sélectionnable telle quelle).
  List<Widget> _buildSwatches() {
    final colors = _colorHex;
    final extras = <String, Color>{};
    final inPalette = _palette.keys.any((k) => _sameColor(colors, k));
    if (colors != null && colors.isNotEmpty && !inPalette) {
      final parsed = _parseHex(colors);
      if (parsed != null) extras[colors] = parsed;
    }
    final swatches = <Widget>[];
    for (final entry in {..._palette, ...extras}.entries) {
      final hex = entry.key;
      // Compare sans le '#'
      final selected = _sameColor(_colorHex, hex);
      swatches.add(
        Semantics(
          button: true,
          selected: selected,
          label: 'Couleur ${_colorName(hex)}',
          child: GestureDetector(
            onTap: _saving
                ? null
                : () => setState(() {
                  _colorHex = selected ? null : hex;
                }),
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: entry.value,
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected
                      ? Theme.of(context).colorScheme.onSurface
                      : Theme.of(context).colorScheme.outlineVariant,
                  width: selected ? 3 : 1,
                ),
              ),
              child: selected
                  ? Icon(
                      Icons.check,
                      size: 22,
                      color: entry.value.computeLuminance() > 0.5
                          ? Colors.black
                          : Colors.white,
                    )
                  : null,
            ),
          ),
        ),
      );
    }
    return swatches;
  }

  static String _normalizeHex(String hex) => hex.toUpperCase().replaceFirst('#', '');

  static bool _sameColor(String? a, String b) {
    if (a == null || a.isEmpty) return false;
    return _normalizeHex(a) == _normalizeHex(b);
  }

  static Color? _parseHex(String hex) {
    final buffer = StringBuffer('ff');
    final raw = hex.replaceFirst('#', '');
    if (raw.length == 6 || raw.length == 7) buffer.write(raw);
    final value = int.tryParse(buffer.toString(), radix: 16);
    return value == null ? null : Color(value);
  }

  /// Nom accessible des couleurs de la palette (sinon la teinte seule).
  static String _colorName(String hex) {
    const names = {
      '#EF4444': 'rouge',
      '#F97316': 'orange',
      '#EAB308': 'jaune',
      '#84CC16': 'vert pomme',
      '#16A34A': 'vert',
      '#14B8A6': 'turquoise',
      '#0EA5E9': 'bleu ciel',
      '#3B82F6': 'bleu',
      '#8B5CF6': 'violet',
      '#EC4899': 'rose',
      '#8D6E63': 'brun',
      '#64748B': 'gris',
    };
    return names[hex] ?? hex;
  }
}
