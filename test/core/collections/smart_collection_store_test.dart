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
    test('build + merge restores the ACTIVE profile only, validated',
        () async {
      await store.save(draft('Default smart'));
      profile = 'kid-1';
      await store.save(draft('Kid smart'));
      // Backup taken while kid-1 is active carries only kid-1.
      final kidData = LibraryBackup(currentProfileId: () => profile).build();
      final kidSmart = kidData['smartCollections'] as Map;
      expect(kidSmart.keys, ['p:kid-1::__smart_collections__']);
      await Hive.box(SmartCollectionStore.boxName).clear();
      // Restoring it while default is active refuses the foreign
      // bucket, counted in the returned report — never written.
      profile = 'default';
      final refused = await LibraryBackup(
        currentProfileId: () => profile,
      ).merge(kidData);
      expect(refused.imported, 0);
      expect(refused.skippedInvalid, 1);
      expect(store.all(), isEmpty);
      profile = 'kid-1';
      expect(store.all(), isEmpty);
      final landed = await LibraryBackup(
        currentProfileId: () => profile,
      ).merge(kidData);
      expect(landed.imported, 1);
      expect(store.all().map((c) => c.name), ['Kid smart']);
    });

    test('forged keys and corrupt payloads are refused, old backup ok',
        () async {
      await store.save(draft('Keep me'));
      final report = await LibraryBackup().merge({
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
      expect(report.imported, 0);
      expect(report.skippedInvalid, 3);
      expect(store.all().map((c) => c.name), ['Keep me']);
      // Old backup without the field: nothing deleted, empty report.
      final old = await LibraryBackup().merge({'myList': []});
      expect(old.imported, 0);
      expect(old.refused, 0);
      expect(store.all().map((c) => c.name), ['Keep me']);
    });

    test('M7 long profile id round-trips through its hashed key', () async {
      profile = 'a' * 100;
      await store.save(draft('Long id smart'));
      final backup = LibraryBackup(currentProfileId: () => profile);
      final data = backup.build();
      final smart = data['smartCollections'] as Map;
      expect(smart.keys.single, startsWith('p:h:'));
      await Hive.box(SmartCollectionStore.boxName).clear();
      expect(store.all(), isEmpty);
      final report = await backup.merge(data);
      expect(report.imported, 1);
      expect(store.all().map((c) => c.name), ['Long id smart']);
    });
  });

  group('review R70 fix regressions', () {
    test('H3 partially corrupt rules refuse the whole collection', () async {
      final report = await store.importInto(kDefaultProfileId, [
        {
          'id': 'partial-1',
          'name': 'Partial',
          'position': 0,
          'kind': 'anime',
          'operator': 'all',
          'rules': [
            {'kind': 'genre', 'values': ['Action']},
            {'kind': 'bogus'},
          ],
        },
      ]);
      expect(report.imported, 0);
      expect(report.skippedInvalid, 1);
      expect(store.all(), isEmpty);
      // Same gate on the stored-payload read path.
      expect(
        SmartCollection.fromMap({
          'id': 'partial-2',
          'name': 'Partial 2',
          'operator': 'any',
          'rules': [
            {'kind': 'genre', 'values': ['Action']},
            {'kind': 'year', 'min': 'soon'},
          ],
        }),
        isNull,
      );
    });

    test('H2 backup merge writes only the active profile bucket', () async {
      Map<String, dynamic> payload(String name, String id) => {
        'v': 1,
        'collections': [draft(name, id: id).toMap()],
      };
      await LibraryBackup().merge({
        'smartCollections': {
          '__smart_collections__': payload('Mine', 'mine-1'),
          'p:victim-1::__smart_collections__': payload('Victim', 'v-1'),
          'p:__device_guest__::__smart_collections__': payload('Guest', 'g-1'),
          'p:ghost-1::__smart_collections__': payload('Ghost', 'gh-1'),
        },
      });
      expect(store.all().map((c) => c.name), ['Mine']);
      for (final other in ['victim-1', '__device_guest__', 'ghost-1']) {
        profile = other;
        expect(store.all(), isEmpty, reason: other);
      }
    });

    test('M1 NaN/Infinity/fractional payload version is unreadable',
        () async {
      final box = Hive.box(SmartCollectionStore.boxName);
      for (final v in [double.nan, double.infinity, 1.9, '1']) {
        await box.put('__smart_collections__', {
          'v': v,
          'collections': [draft('Nope', id: 'n1').toMap()],
        });
        expect(store.all(), isEmpty, reason: '$v');
        expect(store.hasUnreadablePayload, isTrue, reason: '$v');
        expect(await store.save(draft('New')), isNull, reason: '$v');
      }
    });

    test('M2 orphan kind refused; manual category id re-issued', () async {
      final badKind = await store.importInto(kDefaultProfileId, [
        {...draft('Orphan', id: 'o1').toMap(), 'kind': 'manga '},
        {...draft('Evil', id: 'o2').toMap(), 'kind': 'anime\u202Eevil'},
      ]);
      expect(badKind.imported, 0);
      expect(badKind.skippedInvalid, 2);
      final cats = await Hive.openBox('list_categories');
      await cats.put('__categories__', [
        {'id': 'cat-1', 'name': 'Manual', 'position': 0},
      ]);
      final report = await store.importInto(kDefaultProfileId, [
        draft('Clash', id: 'cat-1').toMap(),
      ]);
      expect(report.imported, 1);
      expect(store.all().single.id, isNot('cat-1'));
    });

    test('M6 corrupt and over-cap neighbours survive the next write',
        () async {
      final box = Hive.box(SmartCollectionStore.boxName);
      final good = draft('Good', id: 'good-1').toMap();
      await box.put('__smart_collections__', {
        'v': 1,
        'collections': [
          good,
          {'id': 'bad', 'name': 'Bad', 'operator': 'xor', 'rules': []},
        ],
      });
      await store.save(draft('New one'));
      var raw = (box.get('__smart_collections__') as Map)['collections']
          as List;
      expect(raw, hasLength(3));
      expect(
        raw.any((e) => e is Map && e['id'] == 'bad'),
        isTrue,
        reason: 'corrupt neighbour preserved verbatim',
      );
      // 60 stored: read caps at 50, one delete must not erase 11.
      await box.put('__smart_collections__', {
        'v': 1,
        'collections': [
          for (var i = 0; i < 60; i++) draft('Bulk $i', id: 'b-$i').toMap(),
        ],
      });
      expect(store.all(), hasLength(50));
      await store.delete('b-0');
      raw = (box.get('__smart_collections__') as Map)['collections'] as List;
      expect(raw, hasLength(59));
    });

    test('M8 save with a closed box refuses instead of throwing', () async {
      await Hive.box(SmartCollectionStore.boxName).close();
      expect(await store.save(draft('Closed')), isNull);
      final report = await store.importInto(kDefaultProfileId, [
        draft('Closed import', id: 'ci-1').toMap(),
      ]);
      expect(report.imported, 0);
      expect(report.skippedInvalid, 1);
    });

    test('M10 rememberMemberOrder merges instead of replacing', () async {
      final saved = await store.save(
        draft('Ordered').copyWith(memberOrder: ['src::a', 'src::b']),
      );
      await store.rememberMemberOrder(saved!.id, ['src::c', 'src::a']);
      expect(store.all().single.memberOrder, ['src::c', 'src::a', 'src::b']);
    });

    test('L5 zero-width twin name is a duplicate', () async {
      await store.save(draft('Visual'));
      expect(await store.save(draft('Visual\u200B')), isNull);
      expect(store.all(), hasLength(1));
    });

    test('L6 save gate rejects bidi id, junk kind, huge member key',
        () async {
      expect(await store.save(draft('Bidi', id: 'x\u202Ey')), isNull);
      expect(
        await store.save(
          SmartCollection(
            id: '',
            name: 'Junk kind',
            position: 0,
            kind: 'bogus',
            rules: const [],
          ),
        ),
        isNull,
      );
      expect(
        await store.save(
          draft('Huge key').copyWith(memberOrder: ['k' * 100000]),
        ),
        isNull,
      );
      expect(store.all(), isEmpty);
    });

    test('L8 forgetProfile refuses default and no-ops unknown', () async {
      await store.save(draft('Keep default'));
      final before = store.revision.value;
      await store.forgetProfile(kDefaultProfileId);
      await store.forgetProfile(ProfileId('never-existed'));
      expect(store.all().map((c) => c.name), ['Keep default']);
      expect(store.revision.value, before);
    });

    test('L9 re-import with new memberOrder updates the order', () async {
      final first = draft('Once', id: 'imp-ord').copyWith(
        memberOrder: ['src::1'],
      );
      await store.importInto(kDefaultProfileId, [first.toMap()]);
      final second = await store.importInto(kDefaultProfileId, [
        first.copyWith(memberOrder: ['src::2', 'src::1']).toMap(),
      ]);
      expect(second.skippedDuplicate, 0);
      expect(store.all().single.memberOrder, ['src::2', 'src::1']);
    });
  });

  group('review R70 fix 2 regressions', () {
    test('N1 rememberMemberOrder drops invalid keys, collection survives',
        () async {
      final saved = await store.save(draft('Survivor'));
      final dropped = await store.rememberMemberOrder(saved!.id, [
        'src::ok',
        'src::${'x' * 600}',
        'src::bad\u202Ekey',
        'src::bad\u0001key',
        '',
      ]);
      expect(dropped, 4);
      expect(store.all().single.name, 'Survivor');
      expect(store.all().single.memberOrder, ['src::ok']);
      expect(store.snapshot().corrupt, isFalse);
      // Only-invalid keys: counted, nothing written, still there.
      final dropped2 = await store.rememberMemberOrder(saved.id, [
        'y' * 600,
      ]);
      expect(dropped2, 1);
      expect(store.all().single.memberOrder, ['src::ok']);
    });

    test('N1 cap truncation in rememberMemberOrder is counted', () async {
      final saved = await store.save(draft('Huge'));
      final keys = [
        for (var i = 0; i < SmartCollectionCaps.maxMemberOrderKeys + 5; i++)
          'src::$i',
      ];
      expect(await store.rememberMemberOrder(saved!.id, keys), 5);
      expect(
        store.all().single.memberOrder,
        hasLength(SmartCollectionCaps.maxMemberOrderKeys),
      );
    });

    test('N2 delete removes preserved duplicate twin with the same id',
        () async {
      final box = Hive.box(SmartCollectionStore.boxName);
      await box.put('__smart_collections__', {
        'v': 1,
        'collections': [
          draft('First', id: 'dup').toMap(),
          draft('SecondTwin', id: 'dup').toMap(),
          draft('Other', id: 'other').toMap(),
        ],
      });
      expect(store.all().map((c) => c.name), ['First', 'Other']);
      expect(await store.delete('dup'), isTrue);
      expect(store.all().map((c) => c.name), ['Other']);
      final raw = (box.get('__smart_collections__') as Map)['collections']
          as List;
      expect(raw.any((e) => e is Map && e['id'] == 'dup'), isFalse);
    });

    test('LOW zero-width-only name is refused everywhere', () async {
      expect(await store.save(draft('\u200B\u200D')), isNull);
      expect(
        SmartCollection.fromMap(draft('\u200B\u200D', id: 'zw').toMap()),
        isNull,
      );
      expect(store.all(), isEmpty);
    });

    test('LOW position is capped and saturates instead of wrapping',
        () async {
      expect(
        SmartCollection.fromMap({
          ...draft('Huge pos', id: 'hp').toMap(),
          'position': 1e30,
        }),
        isNull,
      );
      expect(
        SmartCollection.fromMap({
          ...draft('Neg pos', id: 'np').toMap(),
          'position': -5,
        }),
        isNull,
      );
      final box = Hive.box(SmartCollectionStore.boxName);
      await box.put('__smart_collections__', {
        'v': 1,
        'collections': [
          {...draft('At cap', id: 'cap').toMap(), 'position': SmartCollectionCaps.maxPosition},
        ],
      });
      final saved = await store.save(draft('Next'));
      expect(saved, isNotNull);
      expect(
        saved!.position,
        lessThanOrEqualTo(SmartCollectionCaps.maxPosition),
      );
      expect(saved.position, greaterThanOrEqualTo(0));
    });

    test('N3 delete reports false when nothing was deleted', () async {
      final saved = await store.save(draft('Real'));
      expect(await store.delete('no-such-id'), isFalse);
      expect(store.all(), hasLength(1));
      final box = Hive.box(SmartCollectionStore.boxName);
      await box.put('__smart_collections__', {
        'v': 99,
        'collections': [draft('Future', id: 'f1').toMap()],
      });
      expect(await store.delete(saved!.id), isFalse);
      await box.close();
      expect(await store.delete(saved.id), isFalse);
    });
  });
}
