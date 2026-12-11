import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/playback/category_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

MediaItem item(EntityId id) => MediaItem(
  id: EntityId(id),
  title: id,
  url: WebUrl('/$id'),
  type: ProviderType.anime,
  sourceId: SourceId('src'),
);

void main() {
  late Directory dir;
  late CategoryStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('cat_store');
    Hive.init(dir.path);
    await Hive.openBox(CategoryStore.boxName);
    store = CategoryStore();
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  group('creating', () {
    test('creates in order and rejects blanks', () async {
      expect(await store.create('Persona'), isNotNull);
      expect(await store.create('Gym'), isNotNull);
      expect(store.all().map((c) => c.name), ['Persona', 'Gym']);
      expect(await store.create('   '), isNull);
      expect(await store.create(''), isNull);
    });

    test('refuses a duplicate name regardless of case', () async {
      // "gym" and "Gym" would be indistinguishable as two tabs.
      await store.create('Gym');
      expect(await store.create('gym'), isNull);
      expect(await store.create('  GYM  '), isNull);
      expect(store.all().length, 1);
    });

    test('trims the name', () async {
      final c = await store.create('  Persona  ');
      expect(c!.name, 'Persona');
    });

    test('syncs to the profile that started the async create', () async {
      var profileId = 'first';
      final remote = _RecordingCategoryRemote();
      final scoped = CategoryStore(
        remote: remote,
        currentUserId: () => 'user',
        currentProfileId: () => profileId,
      );

      final creating = scoped.create('Gym');
      profileId = 'second';
      await creating;

      expect(remote.upsertedCategories.single['profile_id'], 'first');
    });
  });

  group('renaming', () {
    test('assignments survive a rename', () async {
      // Assignments are keyed by id, not name — this is why.
      final c = (await store.create('Persoan'))!;
      await store.setMembership(item(EntityId('a')), CategoryId(c.id), true);
      expect(await store.rename(c.id, 'Persona'), isTrue);
      expect(store.all().single.name, 'Persona');
      expect(store.isIn(item(EntityId('a')), CategoryId(c.id)), isTrue);
    });

    test('refuses a name another category already has', () async {
      final a = (await store.create('Gym'))!;
      await store.create('Persona');
      expect(await store.rename(a.id, 'persona'), isFalse);
      expect(store.all().map((c) => c.name), containsAll(['Gym', 'Persona']));
    });
  });

  group('membership', () {
    test('a title can be in several categories at once', () async {
      final a = (await store.create('Persona'))!;
      final b = (await store.create('Gym'))!;
      await store.setMembership(item(EntityId('x')), CategoryId(a.id), true);
      await store.setMembership(item(EntityId('x')), CategoryId(b.id), true);
      expect(store.categoriesOf(item(EntityId('x'))), {a.id, b.id});
    });

    test('removing from one leaves the other', () async {
      final a = (await store.create('Persona'))!;
      final b = (await store.create('Gym'))!;
      await store.setMembership(item(EntityId('x')), CategoryId(a.id), true);
      await store.setMembership(item(EntityId('x')), CategoryId(b.id), true);
      await store.setMembership(item(EntityId('x')), CategoryId(a.id), false);
      expect(store.categoriesOf(item(EntityId('x'))), {b.id});
    });

    test('counts only what is actually in the category', () async {
      final a = (await store.create('Persona'))!;
      expect(store.countIn(CategoryId(a.id)), 0); // an empty category honestly reads 0
      await store.setMembership(item(EntityId('x')), CategoryId(a.id), true);
      await store.setMembership(item(EntityId('y')), CategoryId(a.id), true);
      expect(store.countIn(CategoryId(a.id)), 2);
    });
  });

  group('deleting', () {
    test('drops the category and its assignments, nothing else', () async {
      final a = (await store.create('Persona'))!;
      final b = (await store.create('Gym'))!;
      await store.setMembership(item(EntityId('x')), CategoryId(a.id), true);
      await store.setMembership(item(EntityId('x')), CategoryId(b.id), true);

      await store.delete(a.id);

      expect(store.all().map((c) => c.id), [b.id]);
      // The title keeps its other category — deleting a category must never
      // take a title out of the list or out of anything else.
      expect(store.categoriesOf(item(EntityId('x'))), {b.id});
    });
  });

  group('reordering', () {
    test('applies the given order', () async {
      final a = (await store.create('A'))!;
      final b = (await store.create('B'))!;
      final c = (await store.create('C'))!;
      await store.reorder([c.id, a.id, b.id]);
      expect(store.all().map((x) => x.name), ['C', 'A', 'B']);
    });

    test('a category missing from the order is kept, not dropped', () async {
      await store.create('A');
      final b = (await store.create('B'))!;
      await store.reorder([b.id]); // stale list, missing A
      expect(store.all().map((x) => x.name), ['B', 'A']);
      expect(store.all().length, 2);
    });
  });

  test('cloud refresh preserves the locally assigned category mode', () async {
    final remote = _RecordingCategoryRemote();
    final scoped = CategoryStore(remote: remote, currentUserId: () => 'user');
    await scoped.create('Manga list', kind: 'manga');
    remote.upsertedCategories.single['name'] = 'Renamed remotely';

    await scoped.pullFromCloud();

    expect(scoped.all().single.name, 'Renamed remotely');
    expect(scoped.all().single.kind, 'manga');
  });

  test('clearLocal drops categories, assignments and pull markers (ronde 15)',
      () async {
    // Logout wipe: the previous account's categories must not survive, and
    // a stale last-pull marker must not make the next login skip its pull.
    // The marker is profile-scoped, so the namespaced variant goes too,
    // while an unrelated store's marker is left alone.
    await Hive.openBox(CategoryStore.syncMetaBox);
    final c = (await store.create('Gym'))!;
    await store.setMembership(item(EntityId('a')), CategoryId(c.id), true);
    final before = store.revision.value;
    final meta = Hive.box(CategoryStore.syncMetaBox);
    await meta.put('categories_lastPullMs', 123);
    await meta.put('categories_lastPullMs_vps', 456);
    await meta.put('my_list_last_pull', 789);
    await store.clearLocal();
    expect(store.all(), isEmpty);
    expect(store.isIn(item(EntityId('a')), CategoryId(c.id)), isFalse);
    expect(store.revision.value, before + 1);
    expect(meta.get('categories_lastPullMs'), isNull);
    expect(meta.get('categories_lastPullMs_vps'), isNull);
    expect(meta.get('my_list_last_pull'), 789);
  });
}

class _RecordingCategoryRemote implements CategoryRemote {
  final upsertedCategories = <Map<String, dynamic>>[];

  @override
  Future<void> upsertCategory(Map<String, dynamic> row) async {
    upsertedCategories.add(row);
  }

  @override
  Future<List<Map<String, dynamic>>> categoriesFor(
    String uid, {
    ProfileId? profileId,
  }) async => upsertedCategories;

  @override
  Future<List<Map<String, dynamic>>> assignmentsFor(
    String uid, {
    ProfileId? profileId,
  }) async => [];

  @override
  Future<void> deleteCategory(
    String uid,
    EntityId id, {
    ProfileId? profileId,
  }) async {}

  @override
  Future<void> addAssignment(Map<String, dynamic> row) async {}

  @override
  Future<void> removeAssignment(
    String uid,
    SourceId sourceId,
    ItemId itemId,
    CategoryId categoryId, {
    ProfileId? profileId,
  }) async {}
}
