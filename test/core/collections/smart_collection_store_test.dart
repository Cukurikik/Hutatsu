import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/backup/library_backup.dart';
import 'package:hutatsu/core/collections/smart_collection.dart';
import 'package:hutatsu/core/collections/smart_collection_store.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

SmartCollection draft(
  String name, {
  String id = '',
  List<SmartRule>? rules,
  SmartOperator op = SmartOperator.all,
}) => SmartCollection(
  id: id,
  name: name,
  position: 0,
  kind: 'anime',
  operator: op,
  rules:
      rules ??
      [SmartRule(kind: SmartRuleKind.genre, values: const ['Action'])],
);

void main() {
  late Directory dir;
  late SmartCollectionStore store;
  var profile = 'default';

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('smart_store');
    Hive.init(dir.path);
    await Hive.openBox(SmartCollectionStore.boxName);
    profile = 'default';
    store = SmartCollectionStore(currentProfileId: () => profile);
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('save + round-trip through the box is identical', () async {
    final saved = await store.save(
      draft('Aksi', op: SmartOperator.any).copyWith(
        memberOrder: ['src::1', 'src::2'],
      ),
    );
    expect(saved, isNotNull);
    expect(saved!.id, isNotEmpty);
    final reread = SmartCollectionStore(
      currentProfileId: () => 'default',
    ).all();
    expect(reread, [saved]);
  });

  test('duplicate name refused case-insensitively; rename keeps id', () async {
    final a = await store.save(draft('Gym'));
    expect(await store.save(draft('gym')), isNull);
    final renamed = await store.save(a!.copyWith(name: 'Renamed'));
    expect(renamed!.id, a.id);
    expect(store.all().single.name, 'Renamed');
  });

  test('empty-rules collection saves and stays empty', () async {
    final saved = await store.save(draft('Kosong', rules: const []));
    expect(saved, isNotNull);
    expect(store.all().single.rules, isEmpty);
  });

  test('profile isolation is in the Hive keys, not just the UI', () async {
    await store.save(draft('Default only'));
    profile = 'kid-1';
    expect(store.all(), isEmpty);
    await store.save(draft('Kid only'));
    expect(store.all().map((c) => c.name), ['Kid only']);
    profile = 'default';
    expect(store.all().map((c) => c.name), ['Default only']);
    final keys = Hive.box(SmartCollectionStore.boxName).keys.toList();
    expect(keys, contains('__smart_collections__'));
    expect(
      keys.where((k) => k.toString().startsWith('p:kid-1::')),
      hasLength(1),
    );
  });

  test('cap: the (cap+1)th collection is refused', () async {
    for (var i = 0; i < SmartCollectionCaps.maxCollectionsPerProfile; i++) {
      expect(await store.save(draft('C$i')), isNotNull, reason: '$i');
    }
    expect(await store.save(draft('One too many')), isNull);
    expect(
      store.all().length,
      SmartCollectionCaps.maxCollectionsPerProfile,
    );
  });

  test('invalid definitions are refused at save', () async {
    expect(
      await store.save(
        draft(
          'Bad range',
          rules: [
            SmartRule(kind: SmartRuleKind.catalogueScore, min: 90, max: 1),
          ],
        ),
      ),
      isNull,
    );
    expect(await store.save(draft('x' * 61)), isNull);
    expect(store.all(), isEmpty);
  });

  test('corrupt neighbour is skipped; good collections survive', () async {
    final good = await store.save(draft('Good'));
    final box = Hive.box(SmartCollectionStore.boxName);
    await box.put('__smart_collections__', {
      'v': 1,
      'collections': [
        good!.toMap(),
        {'id': 'bad', 'name': 'Bad', 'operator': 'xor', 'rules': []},
        'not a map',
        {
          'id': 'bad2',
          'name': 'Bad rules',
          'operator': 'all',
          'rules': [
            {'kind': 'year', 'min': -99999},
          ],
        },
      ],
    });
    expect(store.all().map((c) => c.name), ['Good']);
    expect(store.hasUnreadablePayload, isFalse);
  });

  test('future payload version is unreadable and never overwritten',
      () async {
    final box = Hive.box(SmartCollectionStore.boxName);
    final future = {
      'v': 99,
      'collections': [draft('Future', id: 'f1').toMap()],
    };
    await box.put('__smart_collections__', future);
    expect(store.all(), isEmpty);
    expect(store.hasUnreadablePayload, isTrue);
    expect(await store.save(draft('New')), isNull);
    expect(box.get('__smart_collections__'), future);
  });

  test('delete and reorder keep the rest; revision bumps once each',
      () async {
    final a = await store.save(draft('A'));
    final b = await store.save(draft('B'));
    final c = await store.save(draft('C'));
    final before = store.revision.value;
    await store.reorder([c!.id, a!.id]);
    expect(store.revision.value, before + 1);
    expect(store.all().map((x) => x.name), ['C', 'A', 'B']);
    await store.delete(b!.id);
    expect(store.all().map((x) => x.name), ['C', 'A']);
  });

  group('import', () {
    test('caps, corrupt items and collisions are reported, not silent',
        () async {
      final existing = await store.save(draft('Taken'));
      final report = await store.importInto(kDefaultProfileId, [
        draft('Fresh', id: 'imp-1').toMap(),
        // Same id, different content: re-issued, never overwritten.
        draft('Other', id: existing!.id).toMap(),
        // Name collision: renamed with a suffix.
        draft('taken', id: 'imp-2').toMap(),
        {'id': 'x', 'name': 'Bad', 'operator': 'xor', 'rules': []},
        'garbage',
      ]);
      expect(report.imported, 3);
      expect(report.skippedInvalid, 2);
      expect(report.renamed, 1);
      final names = store.all().map((c) => c.name).toList();
      expect(names, containsAll(['Taken', 'Fresh', 'Other', 'taken (2)']));
      // Original untouched.
      expect(
        store.all().firstWhere((c) => c.id == existing.id).name,
        'Taken',
      );
    });

    test('re-importing the same payload is a counted no-op', () async {
      final payload = [draft('Once', id: 'imp-1').toMap()];
      final first = await store.importInto(kDefaultProfileId, payload);
      final second = await store.importInto(kDefaultProfileId, payload);
      expect(first.imported, 1);
      expect(second.imported, 0);
      expect(second.skippedDuplicate, 1);
      expect(store.all(), hasLength(1));
    });

    test('over-cap import is counted; huge payloads stay bounded', () async {
      final payload = [
        for (var i = 0; i < 200; i++) draft('Bulk $i', id: 'bulk-$i').toMap(),
      ];
      final report = await store.importInto(kDefaultProfileId, payload);
      expect(report.imported, SmartCollectionCaps.maxCollectionsPerProfile);
      expect(
        report.skippedOverCap,
        200 - SmartCollectionCaps.maxCollectionsPerProfile,
      );
    });

    test('import lands only in the named profile bucket', () async {
      await store.importInto(ProfileId('other-1'), [
        draft('Theirs', id: 'imp-9').toMap(),
      ]);
      expect(store.all(), isEmpty);
      profile = 'other-1';
      expect(store.all().map((c) => c.name), ['Theirs']);
    });
  });

  test('forgetProfile purges only that profile', () async {
    await store.save(draft('Default'));
    profile = 'gone-1';
    await store.save(draft('Gone'));
    await store.forgetProfile(ProfileId('gone-1'));
    expect(store.all(), isEmpty);
    profile = 'default';
    expect(store.all().map((c) => c.name), ['Default']);
  });

  group('backup', () {
    test('build + merge restores into the same profiles, validated',
        () async {
      await store.save(draft('Default smart'));
      profile = 'kid-1';
      await store.save(draft('Kid smart'));
      final data = LibraryBackup().build();
      expect(data['smartCollections'], isA<Map>());
      // Wipe and restore.
      await Hive.box(SmartCollectionStore.boxName).clear();
      profile = 'default';
      expect(store.all(), isEmpty);
      await LibraryBackup().merge(data);
      expect(store.all().map((c) => c.name), ['Default smart']);
      profile = 'kid-1';
      expect(store.all().map((c) => c.name), ['Kid smart']);
    });

    test('forged keys and corrupt payloads are refused, old backup ok',
        () async {
      await store.save(draft('Keep me'));
      await LibraryBackup().merge({
        'smartCollections': {
          'p:bad id::__smart_collections__': {
            'v': 1,
            'collections': [draft('Forged', id: 'f').toMap()],
          },
          '__smart_collections__': {
            'v': 99,
            'collections': [draft('Future', id: 'f2').toMap()],
          },
          'random-key': {'v': 1, 'collections': []},
        },
      });
      expect(store.all().map((c) => c.name), ['Keep me']);
      // Old backup without the field: nothing deleted.
      await LibraryBackup().merge({'myList': []});
      expect(store.all().map((c) => c.name), ['Keep me']);
    });
  });
}
