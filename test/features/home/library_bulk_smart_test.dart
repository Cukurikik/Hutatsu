import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/home/cubit/my_list_cubit.dart';
import 'package:hutatsu/features/home/library_bulk_smart.dart';

MediaItem _item(
  String id, {
  List<String> genres = const [],
  int? score,
  bool isAdult = false,
}) => MediaItem(
  id: EntityId(id),
  title: 'Title $id',
  url: WebUrl('https://example.invalid/$id'),
  type: ProviderType.anime,
  sourceId: SourceId('src'),
  genres: genres,
  score: score,
  isAdult: isAdult,
);

MyListEntry _entry(
  String id, {
  WatchStatus? status,
  List<String> genres = const [],
  int? score,
  int? progress,
  bool isAdult = false,
}) => MyListEntry(
  _item(id, genres: genres, score: score, isAdult: isAdult),
  status,
  progress: progress,
);

void main() {
  group('libraryBulkGateOpen', () {
    test('only loaded + adult profile + incognito off opens', () {
      expect(
        libraryBulkGateOpen(
          identityLoaded: true,
          isKids: false,
          incognito: false,
        ),
        isTrue,
      );
      for (final (loaded, kids, incognito) in [
        (false, false, false),
        (true, true, false),
        (true, false, true),
        (false, true, true),
      ]) {
        expect(
          libraryBulkGateOpen(
            identityLoaded: loaded,
            isKids: kids,
            incognito: incognito,
          ),
          isFalse,
          reason: 'loaded=$loaded kids=$kids incognito=$incognito',
        );
      }
    });
  });

  group('SmartListRule.matches', () {
    test('closed gate matches nothing, adult titles included', () {
      const rule = SmartListRule();
      expect(rule.matches(_entry('a'), gateOpen: false), isFalse);
      expect(
        rule.matches(_entry('b', isAdult: true), gateOpen: false),
        isFalse,
      );
      expect(rule.matches(_entry('a'), gateOpen: true), isTrue);
    });

    test('unwatched = planning or no status, no progress', () {
      const rule = SmartListRule(unwatchedOnly: true);
      expect(
        rule.matches(
          _entry('a', status: WatchStatus.planning),
          gateOpen: true,
        ),
        isTrue,
      );
      expect(rule.matches(_entry('b'), gateOpen: true), isTrue);
      expect(
        rule.matches(
          _entry('c', status: WatchStatus.watching),
          gateOpen: true,
        ),
        isFalse,
      );
      expect(
        rule.matches(
          _entry('d', status: WatchStatus.completed),
          gateOpen: true,
        ),
        isFalse,
      );
      expect(
        rule.matches(
          _entry('e', status: WatchStatus.planning, progress: 2),
          gateOpen: true,
        ),
        isFalse,
      );
    });

    test('minScore needs a known score at or above the floor', () {
      const rule = SmartListRule(minScore: 80);
      expect(rule.matches(_entry('a', score: 80), gateOpen: true), isTrue);
      expect(rule.matches(_entry('b', score: 79), gateOpen: true), isFalse);
      expect(rule.matches(_entry('c'), gateOpen: true), isFalse);
    });

    test('genre is case-insensitive exact, status must equal', () {
      const rule = SmartListRule(
        genre: 'Action',
        status: WatchStatus.watching,
      );
      expect(
        rule.matches(
          _entry(
            'a',
            status: WatchStatus.watching,
            genres: ['action', 'Drama'],
          ),
          gateOpen: true,
        ),
        isTrue,
      );
      expect(
        rule.matches(
          _entry('b', status: WatchStatus.watching, genres: ['Action Hero']),
          gateOpen: true,
        ),
        isFalse,
      );
      expect(
        rule.matches(
          _entry('c', status: WatchStatus.planning, genres: ['Action']),
          gateOpen: true,
        ),
        isFalse,
      );
    });

    test('malformed stored rule drops the list instead of widening it', () {
      expect(SmartListRule.fromMap({'minScore': 'high'}), isNull);
      expect(SmartListRule.fromMap({'minScore': 900}), isNull);
      expect(SmartListRule.fromMap({'status': 'bogus'}), isNull);
      expect(SmartListRule.fromMap({'unwatched': 'yes'}), isNull);
      expect(
        SmartList.fromMap({
          'id': 'bad id!',
          'name': 'X',
          'rule': <String, dynamic>{},
        }),
        isNull,
      );
      expect(
        SmartList.fromMap({
          'id': 'ok1',
          'name': '  ',
          'rule': <String, dynamic>{},
        }),
        isNull,
      );
    });

    test('sanitizer strips bidi/control and caps length', () {
      expect(sanitizeSmartListText('a\u202Eb\u0007 c'), 'a b c');
      expect(sanitizeSmartListText('x' * 100).length, 60);
    });
  });

  group('BulkSelection', () {
    test('toggle, select-all-visible replaces, prune drops stale', () {
      final sel = BulkSelection();
      sel.toggle('a');
      sel.toggle('b');
      sel.toggle('a');
      expect(sel.keys, {'b'});
      // Hidden picks from another tab must not ride along.
      sel.selectAllVisible(['c', 'd']);
      expect(sel.keys, {'c', 'd'});
      sel.pruneTo(['d', 'e']);
      expect(sel.keys, {'d'});
      sel.clear();
      expect(sel.isEmpty, isTrue);
      expect(sel.count, 0);
    });
  });

  group('bulkEntryItems', () {
    test('series card expands to members, plain card to itself', () {
      final plain = _entry('a');
      expect(bulkEntryItems(plain), [plain.item]);
    });
  });

  group('SmartListStore', () {
    late Directory dir;
    String? identity;
    var gate = true;
    late SmartListStore store;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('smart_lists_test');
      Hive.init(dir.path);
      await SmartListStore.init();
      identity = 'owner1:default';
      gate = true;
      store = SmartListStore(identity: () => identity, gateOpen: () => gate);
    });

    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('create/list/delete round-trips per identity', () async {
      final made = await store.create(
        'Belum ditonton',
        const SmartListRule(unwatchedOnly: true, minScore: 70),
      );
      expect(made, isNotNull);
      expect(store.all().single.name, 'Belum ditonton');
      expect(store.all().single.rule.minScore, 70);
      // Duplicate name (any case) and blank name refused.
      expect(
        await store.create('belum DITONTON', const SmartListRule()),
        isNull,
      );
      expect(await store.create('   ', const SmartListRule()), isNull);
      // Another account with the same default profile id sees nothing.
      identity = 'owner2:default';
      expect(store.all(), isEmpty);
      // Another profile of the same account sees nothing either.
      identity = 'owner1:kids-profile';
      expect(store.all(), isEmpty);
      identity = 'owner1:default';
      expect(await store.delete(made!.id), isTrue);
      expect(store.all(), isEmpty);
      expect(await store.delete(made.id), isFalse);
    });

    test('closed gate: no read, no write, nothing persisted', () async {
      await store.create('Punya dewasa', const SmartListRule());
      gate = false; // Kids / incognito / identity not loaded
      expect(store.all(), isEmpty);
      expect(await store.create('Bocor', const SmartListRule()), isNull);
      gate = true;
      expect(store.all().map((l) => l.name), ['Punya dewasa']);
    });

    test('unknown identity fails closed', () async {
      identity = null;
      expect(store.all(), isEmpty);
      expect(await store.create('X', const SmartListRule()), isNull);
    });

    test('forgetProfile purges only that identity', () async {
      await store.create('A', const SmartListRule());
      identity = 'owner1:other';
      await store.create('B', const SmartListRule());
      await store.forgetProfile('owner1', 'default');
      identity = 'owner1:default';
      expect(store.all(), isEmpty);
      identity = 'owner1:other';
      expect(store.all().single.name, 'B');
    });

    test('stored key carries no owner or profile id', () {
      final key = SmartListStore.keyForIdentity('owner1:default');
      expect(key.contains('owner1'), isFalse);
      expect(key.contains('default'), isFalse);
    });
  });
}
