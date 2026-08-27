import 'package:flutter_test/flutter_test.dart';
import 'package:tsenako/core/time_utils.dart';
import 'package:tsenako/database/app_database.dart';
import 'package:tsenako/features/catalog/data/category_repository.dart';

Future<String> _createStore(AppDatabase db) async {
  final id = 'store-test-1';
  final now = TimeUtils.nowUtc();
  await db
      .into(db.stores)
      .insert(
        StoresCompanion.insert(
          id: id,
          name: 'Magasin Test',
          createdAtUtc: now,
          updatedAtUtc: now,
        ),
      );
  return id;
}

void main() {
  group('CategoryRepository', () {
    late AppDatabase db;
    late CategoryRepository repository;

    setUp(() {
      db = AppDatabase.inMemory();
      repository = CategoryRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('create crée une catégorie avec les bonnes valeurs', () async {
      final storeId = await _createStore(db);
      final result = await repository.create(
        storeId: storeId,
        name: '  Boissons  ',
        colorHex: '#FF0000',
      );

      expect(result.isSuccess, isTrue);
      final category = result.value!;
      expect(category.name, 'Boissons');
      expect(category.colorHex, '#FF0000');
      expect(category.active, isTrue);
      expect(category.storeId, storeId);
    });

    test('create refuse un nom vide', () async {
      final storeId = await _createStore(db);
      final result = await repository.create(storeId: storeId, name: '   ');

      expect(result.isFailure, isTrue);
      expect(result.error, CategoryError.nameTooShort);
    });

    test('create refuse un nom trop long', () async {
      final storeId = await _createStore(db);
      final result = await repository.create(storeId: storeId, name: 'A' * 81);

      expect(result.isFailure, isTrue);
      expect(result.error, CategoryError.nameTooLong);
    });

    test('create refuse un nom dupliqué insensible à la casse', () async {
      final storeId = await _createStore(db);
      await repository.create(storeId: storeId, name: 'Boissons');

      final result = await repository.create(
        storeId: storeId,
        name: 'boissons',
      );
      expect(result.isFailure, isTrue);
      expect(result.error, CategoryError.duplicateName);
    });

    test('update modifie une catégorie existante', () async {
      final storeId = await _createStore(db);
      final created = (await repository.create(
        storeId: storeId,
        name: 'Ancien',
      )).value!;

      final result = await repository.update(
        id: created.id,
        storeId: storeId,
        name: 'Nouveau',
      );

      expect(result.isSuccess, isTrue);
      expect(result.value!.name, 'Nouveau');
    });

    test('update refuse de dupliquer une autre catégorie', () async {
      final storeId = await _createStore(db);
      await repository.create(storeId: storeId, name: 'Fruits');
      final legumes = (await repository.create(
        storeId: storeId,
        name: 'Légumes',
      )).value!;

      final result = await repository.update(
        id: legumes.id,
        storeId: storeId,
        name: 'fruits',
      );

      expect(result.isFailure, isTrue);
      expect(result.error, CategoryError.duplicateName);
    });

    test('update retourne notFound pour un id inexistant', () async {
      final storeId = await _createStore(db);
      final result = await repository.update(
        id: 'inexistant',
        storeId: storeId,
        name: 'Test',
      );

      expect(result.isFailure, isTrue);
      expect(result.error, CategoryError.notFound);
    });

    test('deactivate désactive une catégorie', () async {
      final storeId = await _createStore(db);
      final category = (await repository.create(
        storeId: storeId,
        name: 'Viennoiseries',
      )).value!;

      final result = await repository.deactivate(category.id);
      expect(result.isSuccess, isTrue);

      final activeList = await repository.listActive(storeId);
      expect(activeList, isEmpty);

      final all = await repository.listAll(storeId);
      expect(all.length, 1);
      expect(all.first.active, isFalse);
    });

    test('reactivate réactive une catégorie', () async {
      final storeId = await _createStore(db);
      final category = (await repository.create(
        storeId: storeId,
        name: 'Boulangerie',
      )).value!;
      await repository.deactivate(category.id);

      final result = await repository.reactivate(category.id);
      expect(result.isSuccess, isTrue);

      final activeList = await repository.listActive(storeId);
      expect(activeList.length, 1);
      expect(activeList.first.active, isTrue);
    });

    test(
      'listActive retourne uniquement les catégories actives triées',
      () async {
        final storeId = await _createStore(db);
        await repository.create(storeId: storeId, name: 'Fruits');
        await repository.create(storeId: storeId, name: 'Légumes');
        final aSupprimer = (await repository.create(
          storeId: storeId,
          name: 'Viandes',
        )).value!;
        await repository.deactivate(aSupprimer.id);

        final active = await repository.listActive(storeId);
        expect(active.length, 2);
        expect(active.map((c) => c.name), ['Fruits', 'Légumes']);
      },
    );

    test('listAll sépare actifs et inactifs', () async {
      final storeId = await _createStore(db);
      final a = (await repository.create(storeId: storeId, name: 'Zoo')).value!;
      await repository.create(storeId: storeId, name: 'Abc');
      await repository.deactivate(a.id);

      final all = await repository.listAll(storeId);
      expect(all.length, 2);
      expect(all.first.active, isTrue);
      expect(all.first.name, 'Abc');
      expect(all.last.active, isFalse);
      expect(all.last.name, 'Zoo');
    });
  });
}
