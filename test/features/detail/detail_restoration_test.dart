import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/sync/detail_handoff.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/detail/detail_restoration.dart';

const _now = 1800000000000;

DetailHandoffGate gate({
  bool identityLoaded = true,
  bool isKids = false,
  bool incognito = false,
  bool isGuest = false,
}) => DetailHandoffGate(
  profileId: null,
  identityLoaded: identityLoaded,
  isKids: isKids,
  incognito: incognito,
  isGuest: isGuest,
);

DetailRestorationSnapshot snapshot({
  int tab = 1,
  int season = 2,
  String category = 'dub',
  String? episodeId = 'ep-7',
  double scrollFraction = 0.42,
  bool isAdult = false,
  int updatedAtMs = _now - 60000,
}) => DetailRestorationSnapshot(
  tab: tab,
  season: season,
  category: category,
  episodeId: episodeId,
  scrollFraction: scrollFraction,
  isAdult: isAdult,
  updatedAtMs: updatedAtMs,
);

DetailInitialPosition resolve({
  int explicitTab = 0,
  int explicitSeason = 1,
  String? explicitCategory,
  String? explicitEpisodeId,
  double explicitScrollFraction = 0,
  DetailRestorationSnapshot? snap,
  DetailHandoffGate? g,
  int nowMs = _now,
}) => resolveDetailInitialPosition(
  explicitTab: explicitTab,
  explicitSeason: explicitSeason,
  explicitCategory: explicitCategory,
  explicitEpisodeId: explicitEpisodeId,
  explicitScrollFraction: explicitScrollFraction,
  snapshot: snap,
  gate: g ?? gate(),
  nowMs: nowMs,
);

void main() {
  group('resolveDetailInitialPosition', () {
    test('plain reopen restores tab/season/category/episode/scroll', () {
      final p = resolve(snap: snapshot());
      expect(p.restored, isTrue);
      expect(p.tab, 1);
      expect(p.season, 2);
      expect(p.category, 'dub');
      expect(p.episodeId, 'ep-7');
      expect(p.scrollFraction, 0.42);
    });

    test('no snapshot is a fresh open', () {
      final p = resolve();
      expect(p.restored, isFalse);
      expect(p.tab, 0);
      expect(p.season, 1);
      expect(p.category, isNull);
      expect(p.episodeId, isNull);
      expect(p.scrollFraction, 0);
    });

    test('any explicit intent wins wholesale over the snapshot', () {
      for (final p in [
        resolve(snap: snapshot(), explicitTab: 2),
        resolve(snap: snapshot(), explicitSeason: 3),
        resolve(snap: snapshot(), explicitCategory: 'sub'),
        resolve(snap: snapshot(), explicitEpisodeId: 'ep-1'),
        resolve(snap: snapshot(), explicitScrollFraction: 0.1),
      ]) {
        expect(p.restored, isFalse);
      }
      final tab = resolve(snap: snapshot(), explicitTab: 2);
      expect(tab.tab, 2);
      expect(tab.season, 1, reason: 'no field-by-field merge');
      expect(tab.episodeId, isNull);
    });

    test('Kids/incognito/guest/unloaded identity restore nothing', () {
      for (final g in [
        gate(isKids: true),
        gate(incognito: true),
        gate(isGuest: true),
        gate(identityLoaded: false),
      ]) {
        final p = resolve(snap: snapshot(), g: g);
        expect(p.restored, isFalse);
        expect(p.tab, 0);
        expect(p.episodeId, isNull);
      }
    });

    test('adult snapshot needs non-Kids loaded identity', () {
      expect(resolve(snap: snapshot(isAdult: true)).restored, isTrue);
      expect(
        resolve(snap: snapshot(isAdult: true), g: gate(isKids: true))
            .restored,
        isFalse,
      );
      expect(
        resolve(
          snap: snapshot(isAdult: true),
          g: gate(identityLoaded: false),
        ).restored,
        isFalse,
      );
    });

    test('stale and far-future snapshots are not restored', () {
      final stale = snapshot(
        updatedAtMs: _now - kDetailRestorationMaxAge.inMilliseconds - 1,
      );
      expect(resolve(snap: stale).restored, isFalse);
      final future = snapshot(
        updatedAtMs: _now + kDetailRestorationClockSkew.inMilliseconds + 1,
      );
      expect(resolve(snap: future).restored, isFalse);
      final slightFuture = snapshot(updatedAtMs: _now + 60000);
      expect(resolve(snap: slightFuture).restored, isTrue);
    });

    test('explicit values clamp into range', () {
      final p = resolve(explicitTab: 9, explicitSeason: 0);
      expect(p.tab, 2);
      expect(p.season, 1);
    });
  });

  group('DetailRestorationSnapshot.fromMap', () {
    test('round-trips through toMap with whitelist keys only', () {
      final map = snapshot().toMap();
      expect(
        map.keys.toSet(),
        {
          'v',
          'tab',
          'season',
          'category',
          'episode_id',
          'scroll_fraction',
          'is_adult',
          'updated_at_ms',
        },
        reason: 'no stream URL, token or play intent rides along',
      );
      final back = DetailRestorationSnapshot.fromMap(map)!;
      expect(back.tab, 1);
      expect(back.season, 2);
      expect(back.category, 'dub');
      expect(back.episodeId, 'ep-7');
      expect(back.scrollFraction, 0.42);
      expect(back.isAdult, isFalse);
    });

    test('malformed payloads are not snapshots', () {
      expect(DetailRestorationSnapshot.fromMap(null), isNull);
      expect(DetailRestorationSnapshot.fromMap('x'), isNull);
      expect(DetailRestorationSnapshot.fromMap({'v': 2}), isNull);
      expect(
        DetailRestorationSnapshot.fromMap({'v': 1, 'updated_at_ms': 0}),
        isNull,
      );
      expect(
        DetailRestorationSnapshot.fromMap({
          'v': 1,
          'updated_at_ms': _now,
          'episode_id': '',
        }),
        isNull,
      );
      expect(
        DetailRestorationSnapshot.fromMap({
          'v': 1,
          'updated_at_ms': _now,
          'episode_id': 'x' * 513,
        }),
        isNull,
      );
    });

    test('garbled fields clamp; missing adult flag reads as adult', () {
      final s = DetailRestorationSnapshot.fromMap({
        'v': 1,
        'updated_at_ms': _now,
        'tab': 99,
        'season': -4,
        'category': 'raw',
        'scroll_fraction': double.nan,
      })!;
      expect(s.tab, 2);
      expect(s.season, 1);
      expect(s.category, 'sub');
      expect(s.scrollFraction, 0);
      expect(s.isAdult, isTrue, reason: 'fail-closed');
    });
  });

  group('DetailRestorationStore', () {
    late Directory dir;
    late DetailRestorationStore store;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('detail_restoration_');
      Hive.init(dir.path);
      await DetailRestorationStore.init();
      store = DetailRestorationStore();
    });

    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('write/read/clear round-trip per profile + title', () async {
      final url = WebUrl('https://example.com/title/1');
      await store.write(null, SourceId('src'), url, snapshot());
      expect(store.read(null, SourceId('src'), url)?.episodeId, 'ep-7');
      // Another profile and another title see nothing.
      expect(store.read('kid', SourceId('src'), url), isNull);
      expect(
        store.read(null, SourceId('src'), WebUrl('https://example.com/2')),
        isNull,
      );
      await store.clear(null, SourceId('src'), url);
      expect(store.read(null, SourceId('src'), url), isNull);
    });

    test('overwrite keeps the latest position', () async {
      final url = WebUrl('https://example.com/title/1');
      await store.write(null, SourceId('src'), url, snapshot(tab: 1));
      await store.write(
        null,
        SourceId('src'),
        url,
        snapshot(tab: 2, episodeId: 'ep-9', updatedAtMs: _now),
      );
      final read = store.read(null, SourceId('src'), url)!;
      expect(read.tab, 2);
      expect(read.episodeId, 'ep-9');
    });

    test('prune caps the box, dropping oldest first', () async {
      for (var i = 0; i < kDetailRestorationMaxEntries + 5; i++) {
        await store.write(
          null,
          SourceId('src'),
          WebUrl('https://example.com/title/$i'),
          snapshot(updatedAtMs: _now + i),
        );
      }
      final box = Hive.box<Map>(DetailRestorationStore.boxName);
      expect(box.length, kDetailRestorationMaxEntries);
      expect(
        store.read(null, SourceId('src'), WebUrl('https://example.com/title/0')),
        isNull,
        reason: 'oldest pruned',
      );
      expect(
        store.read(
          null,
          SourceId('src'),
          WebUrl(
            'https://example.com/title/${kDetailRestorationMaxEntries + 4}',
          ),
        ),
        isNotNull,
        reason: 'newest kept',
      );
    });
  });

  test('unopened box reads as no snapshot, writes as no-op', () async {
    await Hive.close();
    final store = DetailRestorationStore();
    expect(
      store.read(null, SourceId('src'), WebUrl('https://example.com/1')),
      isNull,
    );
    await store.write(
      null,
      SourceId('src'),
      WebUrl('https://example.com/1'),
      snapshot(),
    );
    await store.clear(null, SourceId('src'), WebUrl('https://example.com/1'));
  });
}
