import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/catalog/data/category_repository.dart';
import 'package:tsenako/features/catalog/data/product_repository.dart';
import 'package:tsenako/features/catalog/presentation/product_form_controller.dart';

void main() {
  group('ProductFormController', () {
    late AppDatabase db;
    late ProductRepository repository;
    late String storeId;
    late String categoryId;

    setUp(() async {
      db = AppDatabase.inMemory();
      repository = ProductRepository(db);
      storeId = 'store-form';
      final now = TimeUtils.nowUtc();
      await db
          .into(db.stores)
          .insert(
            StoresCompanion.insert(
              id: storeId,
              name: 'Magasin Formulaire',
              createdAtUtc: now,
              updatedAtUtc: now,
            ),
          );
      final categoryResult = await CategoryRepository(db)
          .create(storeId: storeId, name: 'Boissons');
      categoryId = categoryResult.value!.id;
    });

    tearDown(() async {
      await db.close();
    });

    test('initialise avec les catégories actives', () async {
      final controller = ProductFormController(repository, storeId);
      await Future.delayed(Duration.zero);

      expect(controller.state.categories.length, 1);
      expect(controller.state.categories.first.id, categoryId);
    });

    test('crée un produit valide', () async {
      final controller = ProductFormController(repository, storeId);
      await Future.delayed(Duration.zero);

      controller
        ..setName('Eau 1L')
        ..setInternalCode('EAU-001')
        ..setUnit('L')
        ..setSalePrice('2500')
        ..setCategory(categoryId);

      await controller.save();

      expect(controller.state.savedProduct, isNotNull);
      expect(controller.state.savedProduct!.name, 'Eau 1L');
      expect(controller.state.error, isNull);
    });

    test('est invalide tant que les champs obligatoires sont vides', () async {
      final controller = ProductFormController(repository, storeId);
      await Future.delayed(Duration.zero);

      expect(controller.state.isValid, isFalse);

      controller
        ..setInternalCode('CODE')
        ..setUnit('pc')
        ..setSalePrice('100');

      expect(controller.state.isValid, isFalse);
      expect(controller.state.savedProduct, isNull);
    });

    test('détecte un code interne dupliqué', () async {
      final controller1 = ProductFormController(repository, storeId);
      await Future.delayed(Duration.zero);
      controller1
        ..setName('Produit A')
        ..setInternalCode('DUP')
        ..setUnit('pc')
        ..setSalePrice('100')
        ..setCategory(categoryId);
      await controller1.save();

      final controller2 = ProductFormController(repository, storeId);
      await Future.delayed(Duration.zero);
      controller2
        ..setName('Produit B')
        ..setInternalCode('DUP')
        ..setUnit('pc')
        ..setSalePrice('200')
        ..setCategory(categoryId);
      await controller2.save();

      expect(controller2.state.savedProduct, isNull);
      expect(controller2.state.error, 'Ce code interne est déjà utilisé.');
    });

    test('met à jour un produit existant', () async {
      final createController = ProductFormController(repository, storeId);
      await Future.delayed(Duration.zero);
      createController
        ..setName('Ancien')
        ..setInternalCode('UPD')
        ..setUnit('pc')
        ..setSalePrice('100')
        ..setCategory(categoryId);
      await createController.save();
      final product = createController.state.savedProduct!;

      final editController = ProductFormController(
        repository,
        storeId,
        product: product,
      );
      await Future.delayed(Duration.zero);
      editController.setName('Nouveau');
      await editController.save();

      expect(editController.state.savedProduct!.name, 'Nouveau');
      expect(editController.state.error, isNull);
    });

    test(
      'met un code-barres scanné en attente sur un produit nouveau '
      'et le rattache à l\'enregistrement',
      () async {
      final controller = ProductFormController(repository, storeId);
      await Future.delayed(Duration.zero);

      controller
        ..setName('Huile 1L')
        ..setInternalCode('HUILE-001')
        ..setUnit('bte')
        ..setSalePrice('9000');

      await controller.addScannedBarcode('1234567890123');
      await controller.addScannedBarcode('2345678901234');

      expect(controller.state.pendingBarcodes, [
        '1234567890123',
        '2345678901234',
      ]);

      // Double scan : rejeté localement avec un message clair.
      await controller.addScannedBarcode('1234567890123');
      expect(controller.state.pendingBarcodes.length, 2);
      expect(controller.state.barcodeError, isNotNull);

      await controller.save();

      expect(controller.state.savedProduct, isNotNull);
      final barcodes = await repository.getBarcodes(
        controller.state.savedProduct!.id,
      );
      expect(
        barcodes.map((b) => b.rawCode).toSet(),
        {'1234567890123', '2345678901234'},
      );
      });
  });
}
