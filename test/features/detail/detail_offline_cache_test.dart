import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/media_detail.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/metadata/title_badges.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/playback/title_prefs.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/features/detail/cubit/detail_cubit.dart';
import 'package:hutatsu/features/detail/detail_offline_banner.dart';
import 'package:hutatsu/features/detail/detail_offline_cache.dart';
import 'package:hutatsu/l10n/app_localizations.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _MemoryStore implements DetailOfflineStore {
  final Map<String, String> map = {};
  @override
  Future<String?> read(String key) async => map[key];
  @override
  Future<void> write(String key, String value) async => map[key] = value;
  @override
  Future<void> delete(String key) async => map.remove(key);
  @override
  Future<Map<String, String>> readAll() async => Map.of(map);
  @override
  Future<List<String>> keys() async => map.keys.toList();
}

/// Store whose write hook can flip the gate mid-write.
class _HookStore extends _MemoryStore {
  void Function()? onWrite;
  @override
  Future<void> write(String key, String value) async {
    onWrite?.call();
    await super.write(key, value);
  }
}

/// Store that can hold one write open, to queue persists behind it.
class _BlockingStore extends _MemoryStore {
  String? blockSubstring;
  Completer<void>? block;
  final Completer<void> started = Completer<void>();
  @override
  Future<void> write(String key, String value) async {
    final b = block;
    if (b != null &&
        blockSubstring != null &&
        value.contains(blockSubstring!)) {
      if (!started.isCompleted) started.complete();
      await b.future;
    }
    await super.write(key, value);
  }
}

/// Repo that paints a partial, then fails.
class _PartialThenFailRepo extends _Repo {
  _PartialThenFailRepo() : super((_) async => throw Exception('unused'));
  @override
  Future<MediaDetail> detail(
    WebUrl url, {
    String category = 'sub',
    SourceId? sourceId,
    void Function(MediaDetail partial)? onPartial,
    bool Function()? abandoned,
  }) async {
    onPartial?.call(_detail(title: 'Partial'));
    throw Exception('network died mid-fetch');
  }
}

/// Repo that paints a partial, waits, then lands the full detail.
class _PartialThenFullRepo extends _Repo {
  _PartialThenFullRepo(this.release) : super((_) async => throw Exception('unused'));
  final Completer<MediaDetail> release;
  @override
  Future<MediaDetail> detail(
    WebUrl url, {
    String category = 'sub',
    SourceId? sourceId,
    void Function(MediaDetail partial)? onPartial,
    bool Function()? abandoned,
  }) async {
    onPartial?.call(_detail(title: 'Partial'));
    return release.future;
  }
}

/// Repo that paints a partial, runs [onFlip], then fails.
class _PartialFlipFailRepo extends _Repo {
  _PartialFlipFailRepo(this.onFlip) : super((_) async => throw Exception('unused'));
  final void Function() onFlip;
  @override
  Future<MediaDetail> detail(
    WebUrl url, {
    String category = 'sub',
    SourceId? sourceId,
    void Function(MediaDetail partial)? onPartial,
    bool Function()? abandoned,
  }) async {
    onPartial?.call(_detail(title: 'Partial'));
    onFlip();
    throw Exception('network died mid-fetch');
  }
}

/// Repo that paints a partial, waits for release, then lands full.
class _PartialWaitRepo extends _Repo {
  _PartialWaitRepo(this.partial, this.release)
      : super((_) async => throw Exception('unused'));
  final MediaDetail partial;
  final Completer<MediaDetail> release;
  @override
  Future<MediaDetail> detail(
    WebUrl url, {
    String category = 'sub',
    SourceId? sourceId,
    void Function(MediaDetail partial)? onPartial,
    bool Function()? abandoned,
  }) async {
    onPartial?.call(partial);
    return release.future;
  }
}

// No age/Kids leg (age gate deleted by owner order): the closed
// adult leg in these tests is the viewer's own adult-metadata
// toggle (adultMeta: false), plus incognito/identity/NSFW legs.
DetailOfflineGate _gate({
  String identity = 'owner:adult',
  bool loaded = true,
  bool incognito = false,
  bool adultMeta = true,
  bool nsfw = true,
}) => DetailOfflineGate(
  identity: identity,
  profileLoaded: loaded,
  incognito: incognito,
  adultMetadataAllowed: adultMeta,
  nsfwAllowed: nsfw,
);

MediaDetail _detail({
  String title = 'Some Title',
  bool adult = false,
  List<String> genres = const ['Action'],
  String url = 'https://src.example/show/1',
  String sourceId = 'src',
}) => MediaDetail(
  id: const EntityId('t1'),
  title: title,
  url: WebUrl(url),
  type: ProviderType.anime,
  sourceId: SourceId(sourceId),
  genres: genres,
  isAdult: adult,
  cover: const ImageUrl('https://img.example/c.jpg?token=sekret&w=400'),
  coverHeaders: const {'Authorization': 'Bearer sekret', 'Referer': 'x'},
  description: 'Synopsis',
  episodes: [
    Episode(
      id: const EntityId('e1'),
      title: 'Episode 1',
      number: 1,
      url: const WebUrl('https://src.example/watch/1?sig=abc&page=2'),
      season: 2,
      description: 'First',
      metaTitle: 'Start',
      scanlator: 'Group',
      rating: 8.5,
      runtimeMinutes: 24,
    ),
  ],
);

class _Repo implements SourceRepository {
  _Repo(this.handler);
  final Future<MediaDetail> Function(String category) handler;
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  @override
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;
  @override
  List<({EntityId id, String name})> get pickableSources => loadedSources;
  @override
  Future<void> clearHttpCache() async {}
  @override
  Future<MediaDetail> detail(
    WebUrl url, {
    String category = 'sub',
    SourceId? sourceId,
    void Function(MediaDetail partial)? onPartial,
    bool Function()? abandoned,
  }) => handler(category);
}

class _Prefs extends TitlePrefsStore {
  @override
  String? category(String s, String u) => null;
  @override
  Future<void> setCategory(String s, String u, String c) async {}
}

/// Prefs whose category write can flip the gate mid-await.
class _FlipPrefs extends _Prefs {
  void Function()? onSet;
  @override
  Future<void> setCategory(String s, String u, String c) async {
    onSet?.call();
  }
}

void main() {
  late _MemoryStore store;
  late DetailOfflineGate gate;
  late DateTime now;
  late DetailOfflineCache cache;

  setUp(() async {
    await sl.reset();
    store = _MemoryStore();
    gate = _gate();
    now = DateTime(2026, 12, 18, 12);
    cache = DetailOfflineCache(
      store: store,
      gate: () => gate,
      now: () => now,
      // Models a registered registry where 'src' is clean; the
      // unregistered-registry fail-closed case is tested directly
      // against currentDetailOfflineSourceIsAdult below.
      sourceIsAdult: (_) => false,
    );
  });
  tearDown(() async {
    IncognitoMode.notifier.value = false;
    await sl.reset();
  });

  Future<DetailOfflineSnapshot?> read({String category = 'sub'}) =>
      cache.read(sourceId: 'src', url: 'https://src.example/show/1', category: category);

  test('round-trip keeps metadata, episodes and progress', () async {
    expect(
      await cache.write(
        detail: _detail(),
        category: 'sub',
        selectedSeason: 2,
        progress: 7,
      ),
      isTrue,
    );
    final snap = await read();
    expect(snap, isNotNull);
    expect(snap!.detail.title, 'Some Title');
    expect(snap.detail.episodes.single.metaTitle, 'Start');
    expect(snap.detail.episodes.single.season, 2);
    expect(snap.detail.episodes.single.scanlator, 'Group');
    expect(snap.selectedSeason, 2);
    expect(snap.progress, 7);
    expect(snap.savedAt, now);
    expect(snap.adult, isFalse);
  });

  test('no credentials, headers or signed params are persisted', () async {
    await cache.write(
      detail: _detail().copyWith(
        description: 'watch https://cdn.example/live.m3u8?token=sekret',
      ),
      category: 'sub',
      selectedSeason: 1,
    );
    final raw = store.map.values.single;
    expect(raw.contains('.m3u8'), isFalse);
    expect(raw.contains('sekret'), isFalse);
    expect(raw.contains('Authorization'), isFalse);
    expect(raw.contains('coverHeaders'), isFalse);
    expect(raw.contains('sig='), isFalse);
    expect(raw.contains('page=2'), isTrue);
    final snap = await read();
    expect(snap!.detail.coverHeaders, isNull);
    expect(snap.detail.cover, contains('w=400'));
  });

  test('adult title needs the whole adult gate, both directions', () async {
    // Write blocked while any leg is closed.
    for (final closed in [
      _gate(adultMeta: false),
      _gate(incognito: true),
      _gate(adultMeta: false),
      _gate(nsfw: false),
      _gate(loaded: false),
    ]) {
      gate = closed;
      expect(
        await cache.write(
          detail: _detail(adult: true),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
      );
    }
    expect(store.map, isEmpty);
    // Written with gate open, unreadable once it closes
    // (adult toggle/incognito).
    gate = _gate();
    expect(
      await cache.write(
        detail: _detail(adult: true),
        category: 'sub',
        selectedSeason: 1,
      ),
      isTrue,
    );
    gate = _gate(adultMeta: false);
    expect(await read(), isNull);
    gate = _gate(incognito: true);
    expect(await read(), isNull);
    gate = _gate(nsfw: false);
    expect(await read(), isNull);
    gate = _gate();
    expect(await read(), isNotNull);
  });

  test('seed-adult and adult genre classify as adult', () async {
    gate = _gate(adultMeta: false);
    expect(
      await cache.write(
        detail: _detail(),
        category: 'sub',
        selectedSeason: 1,
        seedAdult: true,
      ),
      isFalse,
    );
    expect(
      await cache.write(
        detail: _detail(genres: const ['Hentai']),
        category: 'sub',
        selectedSeason: 1,
      ),
      isFalse,
    );
  });

  test('identity switch cannot read another profile entry', () async {
    await cache.write(detail: _detail(), category: 'sub', selectedSeason: 1);
    gate = _gate(identity: 'owner:other');
    expect(await read(), isNull);
    gate = _gate(identity: 'other:adult');
    expect(await read(), isNull);
    gate = _gate();
    expect(await read(), isNotNull);
  });

  test('incognito neither reads nor writes even non-adult', () async {
    await cache.write(detail: _detail(), category: 'sub', selectedSeason: 1);
    gate = _gate(incognito: true);
    expect(await read(), isNull);
    expect(
      await cache.write(
        detail: _detail(title: 'Other', url: 'https://src.example/show/2'),
        category: 'sub',
        selectedSeason: 1,
      ),
      isFalse,
    );
    expect(store.map.length, 1);
  });

  test('corrupt entries are deleted and read as absent', () async {
    await cache.write(detail: _detail(), category: 'sub', selectedSeason: 1);
    final key = store.map.keys.single;
    for (final bad in [
      'not json',
      '{"v":2}',
      jsonEncode({'v': 1, 'savedAtMs': 'x'}),
      // Future stamp.
      () {
        final m = jsonDecode(store.map[key]!) as Map<String, dynamic>;
        m['savedAtMs'] = now.add(const Duration(days: 1)).millisecondsSinceEpoch;
        return jsonEncode(m);
      }(),
    ]) {
      store.map[key] = bad;
      expect(await read(), isNull, reason: bad);
      expect(store.map.containsKey(key), isFalse, reason: bad);
      await cache.write(detail: _detail(), category: 'sub', selectedSeason: 1);
    }
  });

  test('expired entries are absent; age is honest', () async {
    await cache.write(detail: _detail(), category: 'sub', selectedSeason: 1);
    now = now.add(const Duration(days: 91));
    expect(await read(), isNull);
  });

  test('caps evict oldest; oversize entry is not kept', () async {
    final small = DetailOfflineCache(
      store: store,
      gate: () => gate,
      now: () => now,
      maxEntries: 2,
      maxEntryBytes: 100000,
    );
    for (var i = 1; i <= 3; i++) {
      now = now.add(const Duration(minutes: 1));
      await small.write(
        detail: _detail(title: 'T$i', url: 'https://src.example/show/$i'),
        category: 'sub',
        selectedSeason: 1,
      );
    }
    expect(store.map.length, 2);
    expect(
      await small.read(
        sourceId: 'src',
        url: 'https://src.example/show/1',
        category: 'sub',
      ),
      isNull,
    );
    final tiny = DetailOfflineCache(
      store: store,
      gate: () => gate,
      now: () => now,
      maxEntryBytes: 10,
    );
    expect(
      await tiny.write(detail: _detail(), category: 'sub', selectedSeason: 1),
      isFalse,
    );
  });

  test('updateProgress keeps the original save stamp', () async {
    await cache.write(detail: _detail(), category: 'sub', selectedSeason: 1);
    now = now.add(const Duration(hours: 5));
    await cache.updateProgress(
      sourceId: 'src',
      url: 'https://src.example/show/1',
      category: 'sub',
      selectedSeason: 2,
      progress: 3,
    );
    final snap = await read();
    expect(snap!.savedAt, DateTime(2026, 12, 18, 12));
    expect(snap.selectedSeason, 2);
    expect(snap.progress, 3);
  });

  group('cubit', () {
    DetailCubit cubit(Future<MediaDetail> Function(String) handler) =>
        DetailCubit(
          repo: _Repo(handler),
          url: const WebUrl('https://src.example/show/1'),
          sourceId: const SourceId('src'),
          prefs: _Prefs(),
          offlineCache: cache,
        );

    test('online load persists; offline load serves snapshot', () async {
      final online = cubit((_) async => _detail());
      await online.load();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(online.state.showingOfflineCache, isFalse);
      online.noteProgress(4);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      await online.close();

      now = now.add(const Duration(hours: 2));
      final offline = cubit((_) async => throw Exception('no network'));
      await offline.load();
      expect(offline.state.status, DetailStatus.success);
      expect(offline.state.showingOfflineCache, isTrue);
      expect(offline.state.offlineSavedAt, DateTime(2026, 12, 18, 12));
      expect(offline.state.detail!.episodes, hasLength(1));
      expect(offline.state.cachedProgress, 4);
      expect(offline.state.error, isNotNull);
      await offline.close();
    });

    test('no snapshot + failure keeps the old error state', () async {
      final c = cubit((_) async => throw Exception('boom'));
      await c.load();
      expect(c.state.status, DetailStatus.error);
      expect(c.state.detail, isNull);
      await c.close();
    });

    test('incognito flip hides a cached page live', () async {
      await cache.write(detail: _detail(), category: 'sub', selectedSeason: 1);
      final c = cubit((_) async => throw Exception('no network'));
      await c.load();
      expect(c.state.showingOfflineCache, isTrue);
      gate = _gate(incognito: true);
      IncognitoMode.notifier.value = true;
      expect(c.state.detail, isNull);
      expect(c.state.showingOfflineCache, isFalse);
      await c.close();
    });

    test('category switch falls back to that category snapshot', () async {
      await cache.write(detail: _detail(title: 'Dubbed'), category: 'dub', selectedSeason: 1);
      final c = cubit((cat) async {
        if (cat == 'dub') throw Exception('no network');
        return _detail();
      });
      await c.load();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(await c.setCategory('dub'), isTrue);
      expect(c.state.category, 'dub');
      expect(c.state.detail!.title, 'Dubbed');
      expect(c.state.showingOfflineCache, isTrue);
      await c.close();
    });

    test('NSFW flip hides an adult cached page live + clears progress',
        () async {
      await cache.write(
        detail: _detail(adult: true),
        category: 'sub',
        selectedSeason: 1,
        progress: 5,
      );
      final c = cubit((_) async => throw Exception('no network'));
      await c.load();
      expect(c.state.showingOfflineCache, isTrue);
      expect(c.state.cachedProgress, 5);
      gate = _gate(nsfw: false);
      PlaybackPrefs.nsfwSourcesChanges.value++;
      expect(c.state.detail, isNull);
      expect(c.state.showingOfflineCache, isFalse);
      expect(c.state.cachedProgress, isNull);
      expect(c.state.badges, isNull);
      await c.close();
    });

    test('re-gate copyWith clears badges and progress', () {
      final state = DetailContentState(
        data: DetailContentData(
          detail: _detail(),
          badges: const TitleBadges(ageRating: '18'),
          cachedProgress: 9,
        ),
      );
      final cleared = state.withSnapshot(
        state.data.copyWith(clearBadges: true, clearCachedProgress: true),
      );
      expect(cleared.badges, isNull);
      expect(cleared.cachedProgress, isNull);
    });

    test('partial paint then failure falls back to the snapshot', () async {
      await cache.write(
        detail: _detail(title: 'Cached'),
        category: 'sub',
        selectedSeason: 1,
      );
      final c = DetailCubit(
        repo: _PartialThenFailRepo(),
        url: const WebUrl('https://src.example/show/1'),
        sourceId: const SourceId('src'),
        prefs: _Prefs(),
        offlineCache: cache,
      );
      await c.load();
      expect(c.state.status, DetailStatus.success);
      expect(c.state.detail!.title, 'Cached');
      expect(c.state.showingOfflineCache, isTrue);
      expect(c.state.error, isNotNull);
      await c.close();
    });

    test('season/progress persists keep the fetch stamp', () async {
      final c = cubit((_) async => _detail());
      await c.load();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      now = now.add(const Duration(hours: 5));
      c.selectSeason(2);
      c.noteProgress(9);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      final snap = await read();
      expect(snap!.savedAt, DateTime(2026, 12, 18, 12));
      expect(snap.selectedSeason, 2);
      expect(snap.progress, 9);
      await c.close();
    });

    test('tracker progress can decrease and reset', () async {
      final c = cubit((_) async => _detail());
      await c.load();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      c.noteProgress(7);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      c.noteProgress(3);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(c.state.cachedProgress, 3);
      expect((await read())!.progress, 3);
      c.noteProgress(0);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(c.state.cachedProgress, 0);
      expect((await read())!.progress, 0);
      await c.close();
    });

    test('null sourceId writes and reads under the same key', () async {
      DetailCubit noSource(Future<MediaDetail> Function(String) handler) =>
          DetailCubit(
            repo: _Repo(handler),
            url: const WebUrl('https://src.example/show/1'),
            prefs: _Prefs(),
            offlineCache: cache,
          );
      final online = noSource((_) async => _detail());
      await online.load();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      await online.close();
      final offline = noSource((_) async => throw Exception('no network'));
      await offline.load();
      expect(offline.state.showingOfflineCache, isTrue);
      expect(offline.state.detail!.title, 'Some Title');
      await offline.close();
    });

    test('HIGH-C: flip during fetch, snapshot not restored under new gate',
        () async {
      await cache.write(
        detail: _detail(title: 'Cached'),
        category: 'sub',
        selectedSeason: 1,
      );
      final c = DetailCubit(
        repo: _PartialFlipFailRepo(
          () => gate = _gate(identity: 'other:adult'),
        ),
        url: const WebUrl('https://src.example/show/1'),
        sourceId: const SourceId('src'),
        prefs: _Prefs(),
        offlineCache: cache,
      );
      await c.load();
      expect(c.state.showingOfflineCache, isFalse);
      expect(c.state.offlineSavedAt, isNull);
      expect(c.state.status, DetailStatus.error);
      await c.close();

      // Adult snapshot + NSFW flip during the fetch: same refusal.
      gate = _gate();
      store.map.clear();
      await cache.write(
        detail: _detail(title: 'CachedAdult', adult: true),
        category: 'sub',
        selectedSeason: 1,
      );
      final c2 = DetailCubit(
        repo: _PartialFlipFailRepo(() => gate = _gate(nsfw: false)),
        url: const WebUrl('https://src.example/show/1'),
        sourceId: const SourceId('src'),
        prefs: _Prefs(),
        offlineCache: cache,
      );
      await c2.load();
      expect(c2.state.showingOfflineCache, isFalse);
      expect(c2.state.detail?.title, isNot('CachedAdult'));
      await c2.close();
    });

    test('MEDIUM1: identity flip mid-fetch writes no other bucket',
        () async {
      final c = cubit((_) async {
        gate = _gate(identity: 'other:adult');
        return _detail();
      });
      await c.load();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(store.map, isEmpty);
      await c.close();
    });

    test('MEDIUM5: partial paint never overwrites the disk snapshot',
        () async {
      await cache.write(
        detail: _detail(title: 'Cached'),
        category: 'sub',
        selectedSeason: 1,
        progress: 1,
      );
      final release = Completer<MediaDetail>();
      final c = DetailCubit(
        repo: _PartialThenFullRepo(release),
        url: const WebUrl('https://src.example/show/1'),
        sourceId: const SourceId('src'),
        prefs: _Prefs(),
        offlineCache: cache,
      );
      final loading = c.load();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(c.state.detail!.title, 'Partial');
      // Season + tracker progress landing during the partial paint must
      // not persist the partial over the complete snapshot.
      c.selectSeason(2);
      c.noteProgress(5);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      var snap = await read();
      expect(snap!.detail.title, 'Cached');
      expect(snap.selectedSeason, 1);
      expect(snap.progress, 1);
      release.complete(_detail(title: 'Full'));
      await loading;
      await Future<void>.delayed(const Duration(milliseconds: 30));
      snap = await read();
      expect(snap!.detail.title, 'Full');
      expect(snap.selectedSeason, 2);
      expect(snap.progress, 5);
      await c.close();
    });

    test('MEDIUM6: noteProgress(null) clears state and disk', () async {
      final c = cubit((_) async => _detail());
      await c.load();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      c.noteProgress(7);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect((await read())!.progress, 7);
      c.noteProgress(null);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(c.state.cachedProgress, isNull);
      expect((await read())!.progress, isNull);
      await c.close();
    });
  });


  test('HIGH-A: detail.sourceId NSFW counts even when keySourceId is empty',
      () async {
    final nsfwCache = DetailOfflineCache(
      store: store,
      gate: () => gate,
      now: () => now,
      sourceIsAdult: (id) => id == 'nsfw-src',
    );
    final detail = _detail(sourceId: 'nsfw-src');
    gate = _gate(adultMeta: false);
    expect(
      await nsfwCache.write(
        detail: detail,
        category: 'sub',
        selectedSeason: 1,
        keySourceId: '',
      ),
      isFalse,
    );
    expect(store.map, isEmpty);
    gate = _gate();
    expect(
      await nsfwCache.write(
        detail: detail,
        category: 'sub',
        selectedSeason: 1,
        keySourceId: '',
      ),
      isTrue,
    );
    final snap = await nsfwCache.read(
      sourceId: '',
      url: 'https://src.example/show/1',
      category: 'sub',
    );
    expect(snap!.adult, isTrue);
    // Decode side: written clean, source flagged afterwards, keyed ''.
    store.map.clear();
    await cache.write(
      detail: detail,
      category: 'sub',
      selectedSeason: 1,
      keySourceId: '',
    );
    gate = _gate(adultMeta: false);
    expect(
      await nsfwCache.read(
        sourceId: '',
        url: 'https://src.example/show/1',
        category: 'sub',
      ),
      isNull,
    );
  });

  test('HIGH-B: updateProgress flip while queued cancels and deletes',
      () async {
    final blocking = _BlockingStore();
    final c = DetailOfflineCache(
      store: blocking,
      gate: () => gate,
      now: () => now,
    );
    await c.write(
      detail: _detail(),
      category: 'sub',
      selectedSeason: 1,
      progress: 1,
    );
    expect(blocking.map.length, 1);
    blocking.blockSubstring = 'Blocker';
    blocking.block = Completer<void>();
    final blocker = c.write(
      detail: _detail(title: 'Blocker', url: 'https://src.example/show/2'),
      category: 'sub',
      selectedSeason: 1,
    );
    await blocking.started.future;
    final update = c.updateProgress(
      sourceId: 'src',
      url: 'https://src.example/show/1',
      category: 'sub',
      progress: 9,
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    gate = _gate(identity: 'other:adult');
    blocking.block!.complete();
    await blocker;
    await update;
    // Nothing filed under the new identity, origin entry deleted.
    expect(blocking.map, isEmpty);
  });

  test('HIGH-D: sanitizer relative/protocol-relative/magnet/camelCase/file=',
      () async {
    final detail = _detail(title: 'Re:Zero', genres: const ['Sci-Fi'])
        .copyWith(
      cover: const ImageUrl('//img.example/c.jpg?accessToken=sekret&w=400'),
      description: 'see MAGNET:?xt=urn:sekret and '
          '//cdn.example/live.m3u8?token=sekret and '
          '/rel/v.mp4?token=sekret and '
          '/watch/9?accessToken=sekret&page=9 and '
          'watch/10?AWSAccessKeyId=sekret&page=10 end',
      episodes: [
        const Episode(
          id: EntityId('e1'),
          title: 'Episode 1',
          number: 1,
          url: WebUrl('//cdn.example/live.m3u8/?token=sekret'),
        ),
        const Episode(
          id: EntityId('e2'),
          title: 'Episode 2',
          number: 2,
          url: WebUrl(
            '/watch/1?accessToken=sekret&authToken=sekret'
            '&Key-Pair-Id=sekret&hdntl=sekret&sessionToken=sekret'
            '&clientSecret=sekret&x-oss-signature=sekret&page=2',
          ),
        ),
        const Episode(
          id: EntityId('e3'),
          title: 'Episode 3',
          number: 3,
          url: WebUrl('watch/2?file=video.mp4&page=3'),
        ),
        const Episode(
          id: EntityId('e4'),
          title: 'Episode 4',
          number: 4,
          url: WebUrl('../live.m3u8/'),
        ),
        const Episode(
          id: EntityId('e5'),
          title: 'Episode 5',
          number: 5,
          url: WebUrl(
            'https://src.example/watch/3'
            '?file=https%3A%2F%2Fcdn.example%2Fv.mp4%3Ftoken%3Dsekret&page=4',
          ),
        ),
        const Episode(
          id: EntityId('e6'),
          title: 'Episode 6',
          number: 6,
          url: WebUrl('rtsp://cdn.example/live?token=sekret'),
        ),
      ],
    );
    await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
    final raw = store.map.values.single;
    for (final bad in [
      'sekret',
      'accessToken',
      'authToken',
      'Key-Pair-Id',
      'hdntl',
      'sessionToken',
      'clientSecret',
      '.m3u8',
      '.mp4',
      'MAGNET',
      'magnet:',
      'rtsp',
    ]) {
      expect(raw.contains(bad), isFalse, reason: bad);
    }
    final snap = await read();
    expect(snap!.detail.title, 'Re:Zero');
    expect(snap.detail.genres, ['Sci-Fi']);
    expect(snap.detail.cover, '//img.example/c.jpg?w=400');
    expect(snap.detail.episodes[0].url, isEmpty);
    expect(snap.detail.episodes[1].url, '/watch/1?page=2');
    expect(snap.detail.episodes[2].url, 'watch/2?page=3');
    expect(snap.detail.episodes[3].url, isEmpty);
    expect(snap.detail.episodes[4].url, contains('page=4'));
    expect(snap.detail.episodes[5].url, isEmpty);
    expect(snap.detail.description, contains('/watch/9?page=9'));
    expect(snap.detail.description, contains('watch/10?page=10'));
  });

  test('MEDIUM2: eviction never sacrifices newer for oldest keepKey',
      () async {
    final capped = DetailOfflineCache(
      store: store,
      gate: () => gate,
      now: () => now,
      maxEntries: 2,
    );
    now = now.add(const Duration(minutes: 2));
    await capped.write(
      detail: _detail(title: 'NewerA', url: 'https://src.example/show/2'),
      category: 'sub',
      selectedSeason: 1,
    );
    now = now.add(const Duration(minutes: 1));
    await capped.write(
      detail: _detail(title: 'NewerB', url: 'https://src.example/show/3'),
      category: 'sub',
      selectedSeason: 1,
    );
    // Just-written entry carries the oldest fetch stamp: it is the
    // eviction candidate, not the newer entries.
    final kept = await capped.write(
      detail: _detail(title: 'Oldest', url: 'https://src.example/show/1'),
      category: 'sub',
      selectedSeason: 1,
      savedAt: DateTime(2026, 12, 18, 11),
    );
    expect(kept, isFalse);
    expect(store.map.length, 2);
    for (final i in [2, 3]) {
      final snap = await capped.read(
        sourceId: 'src',
        url: 'https://src.example/show/$i',
        category: 'sub',
      );
      expect(snap, isNotNull, reason: 'show/$i');
    }
    expect(await read(), isNull);
  });

  test('MEDIUM3: cross-instance race, older payload cannot overwrite newer',
      () async {
    final blocking = _BlockingStore();
    final a = DetailOfflineCache(
      store: blocking,
      gate: () => gate,
      now: () => now,
    );
    final b = DetailOfflineCache(
      store: blocking,
      gate: () => gate,
      now: () => now,
    );
    blocking.blockSubstring = 'OldPayload';
    blocking.block = Completer<void>();
    final oldWrite = a.write(
      detail: _detail(title: 'OldPayload'),
      category: 'sub',
      selectedSeason: 1,
      savedAt: now.subtract(const Duration(hours: 1)),
    );
    await blocking.started.future;
    final newWrite = b.write(
      detail: _detail(title: 'NewPayload'),
      category: 'sub',
      selectedSeason: 1,
      savedAt: now,
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    blocking.block!.complete();
    await oldWrite;
    await newWrite;
    final snap = await b.read(
      sourceId: 'src',
      url: 'https://src.example/show/1',
      category: 'sub',
    );
    expect(snap!.detail.title, 'NewPayload');
  });

  test('MEDIUM6/7: clearProgress and adult genre variants', () async {
    await cache.write(
      detail: _detail(),
      category: 'sub',
      selectedSeason: 1,
      progress: 7,
    );
    await cache.updateProgress(
      sourceId: 'src',
      url: 'https://src.example/show/1',
      category: 'sub',
      clearProgress: true,
    );
    final snap = await read();
    expect(snap!.progress, isNull);
    expect(snap.savedAt, now);

    gate = _gate(adultMeta: false);
    for (final genre in [
      'Pornography',
      'R18',
      'R-18',
      'R18+',
      'Mature',
      'XXX',
      'X-Rated',
      'Adults Only',
      'Mature Content',
    ]) {
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
  });

  test('MEDIUM1: write bound to expectedIdentity', () async {
    expect(
      await cache.write(
        detail: _detail(),
        category: 'sub',
        selectedSeason: 1,
        expectedIdentity: 'someone:else',
      ),
      isFalse,
    );
    expect(store.map, isEmpty);
    expect(
      await cache.write(
        detail: _detail(),
        category: 'sub',
        selectedSeason: 1,
        expectedIdentity: 'owner:adult',
      ),
      isTrue,
    );
  });

  test('age label buckets', () {
    String label(Duration age) => detailOfflineAgeLabel(
      now.subtract(age),
      now,
      justNow: 'now',
      minutesAgo: (m) => '${m}m',
      hoursAgo: (h) => '${h}h',
      daysAgo: (d) => '${d}d',
    );
    expect(label(const Duration(seconds: 30)), 'now');
    expect(label(const Duration(minutes: 5)), '5m');
    expect(label(const Duration(hours: 3)), '3h');
    expect(label(const Duration(days: 2)), '2d');
  });

  testWidgets('banner states offline + save stamp (phone and TV)', (
    tester,
  ) async {
    for (final tv in [false, true]) {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: DetailOfflineBanner(
              savedAt: DateTime(2026, 12, 18, 9, 30),
              now: DateTime(2026, 12, 18, 12),
              tv: tv,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.textContaining('Offline'), findsOneWidget);
      expect(find.textContaining('2026-12-18 09:30'), findsOneWidget);
      expect(find.textContaining('2 h ago'), findsOneWidget);
    }
  });

  test('lookup URL is hashed: no raw URL or token in key or envelope',
      () async {
    const signed = 'https://cdn.example/live.m3u8?token=sekret';
    expect(
      await cache.write(
        detail: _detail(),
        category: 'sub',
        selectedSeason: 1,
        keyUrl: signed,
      ),
      isTrue,
    );
    final key = store.map.keys.single;
    final raw = store.map.values.single;
    expect(key.startsWith('v2|'), isTrue);
    expect(key.contains('sekret'), isFalse);
    expect(key.contains('m3u8'), isFalse);
    expect(key.contains('cdn.example'), isFalse);
    expect(raw.contains('sekret'), isFalse);
    expect(raw.contains('keyUrl"'), isFalse);
    final snap =
        await cache.read(sourceId: 'src', url: signed, category: 'sub');
    expect(snap, isNotNull);
  });

  test('legacy v1 entries are purged on contact', () async {
    store.map['v1|owner%3Aadult|src|sub|https%3A%2F%2Fx%3Ftoken%3Dsekret'] =
        '{}';
    await cache.write(detail: _detail(), category: 'sub', selectedSeason: 1);
    expect(store.map.keys.any((k) => k.startsWith('v1|')), isFalse);
    store.map['v1|a|b|sub|u'] = '{}';
    await read();
    expect(store.map.keys.any((k) => k.startsWith('v1|')), isFalse);
  });

  test('sanitizer strips fragment, matrix and signed-param variants',
      () async {
    final detail = _detail().copyWith(
      cover: const ImageUrl(
        'https://img.example/c.jpg?auth_token=sekret&w=400#token=sekret',
      ),
      description: 'see https://cdn.example/a.ts?token=sekret and '
          'https://cdn.example/b.webm and '
          'https://src.example/page?jwt=sekret&x=1',
      episodes: [
        const Episode(
          id: EntityId('e1'),
          title: 'Episode 1',
          number: 1,
          url: WebUrl(
            'https://src.example/watch;token=sekret/1'
            '?a=1;token=sekret&auth_token=sekret&jwt=sekret&sign=sekret'
            '&exp=9&token[]=sekret&page=2#token=sekret',
          ),
        ),
        const Episode(
          id: EntityId('e2'),
          title: 'Episode 2',
          number: 2,
          url: WebUrl('https://cdn.example/v.webm?token=sekret'),
        ),
      ],
    );
    await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
    final raw = store.map.values.single;
    for (final bad in [
      'sekret',
      '.ts',
      '.webm',
      'auth_token',
      'jwt=',
      'sign=',
      'exp=',
      'token[]',
      ';token',
      '#token',
    ]) {
      expect(raw.contains(bad), isFalse, reason: bad);
    }
    final snap = await read();
    expect(snap!.detail.cover, contains('w=400'));
    expect(snap.detail.cover, isNot(contains('#')));
    expect(snap.detail.episodes[0].url, contains('page=2'));
    expect(snap.detail.episodes[0].url, contains('/watch/1'));
    expect(snap.detail.episodes[1].url, isEmpty);
    expect(snap.detail.description, contains('x=1'));
  });

  test('adult genres and NSFW source classify adult, fail-closed',
      () async {
    gate = _gate(adultMeta: false);
    for (final genre in ['Adult', 'NSFW', '18+', 'Erotica', ' 18 + ']) {
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    final nsfwSource = DetailOfflineCache(
      store: store,
      gate: () => gate,
      now: () => now,
      sourceIsAdult: (id) => id == 'src',
    );
    expect(
      await nsfwSource.write(
        detail: _detail(),
        category: 'sub',
        selectedSeason: 1,
      ),
      isFalse,
    );
    expect(store.map, isEmpty);
    // Written clean, then the source gets flagged: decode reclassifies.
    gate = _gate();
    await cache.write(detail: _detail(), category: 'sub', selectedSeason: 1);
    gate = _gate(adultMeta: false);
    expect(
      await nsfwSource.read(
        sourceId: 'src',
        url: 'https://src.example/show/1',
        category: 'sub',
      ),
      isNull,
    );
    gate = _gate();
    final snap = await nsfwSource.read(
      sourceId: 'src',
      url: 'https://src.example/show/1',
      category: 'sub',
    );
    expect(snap!.adult, isTrue);
  });

  test('gate flip mid-write deletes the entry', () async {
    final hook = _HookStore();
    final c = DetailOfflineCache(
      store: hook,
      gate: () => gate,
      now: () => now,
    );
    hook.onWrite = () => gate = _gate(nsfw: false);
    expect(
      await c.write(
        detail: _detail(adult: true),
        category: 'sub',
        selectedSeason: 1,
      ),
      isFalse,
    );
    expect(hook.map, isEmpty);
  });

  test('gate flip mid-updateProgress deletes the entry', () async {
    final hook = _HookStore();
    final c = DetailOfflineCache(
      store: hook,
      gate: () => gate,
      now: () => now,
    );
    await c.write(detail: _detail(), category: 'sub', selectedSeason: 1);
    expect(hook.map.length, 1);
    hook.onWrite = () => gate = _gate(incognito: true);
    await c.updateProgress(
      sourceId: 'src',
      url: 'https://src.example/show/1',
      category: 'sub',
      progress: 3,
    );
    expect(hook.map, isEmpty);
  });

  test('decode re-sanitizes and cannot downgrade seed-adult', () async {
    await cache.write(
      detail: _detail(),
      category: 'sub',
      selectedSeason: 1,
      seedAdult: true,
    );
    final key = store.map.keys.single;
    final m = jsonDecode(store.map[key]!) as Map<String, dynamic>;
    m['adult'] = false; // tampered downgrade; seedAdult stays true
    final d = m['detail'] as Map<String, dynamic>;
    d['description'] = 'watch https://cdn.example/live.m3u8?token=sekret';
    d['coverHeaders'] = {'Authorization': 'Bearer sekret'};
    (d['episodes'] as List).first['url'] =
        'https://cdn.example/v.mp4?token=sekret';
    store.map[key] = jsonEncode(m);
    gate = _gate(adultMeta: false);
    expect(await read(), isNull);
    gate = _gate();
    final snap = await read();
    expect(snap, isNotNull);
    expect(snap!.adult, isTrue);
    expect(snap.detail.description, isNot(contains('sekret')));
    expect(snap.detail.description, isNot(contains('.m3u8')));
    expect(snap.detail.coverHeaders, isNull);
    expect(snap.detail.episodes.single.url, isEmpty);
  });

  test('eviction deletes future stamps, counts keys, stays per-identity',
      () async {
    // Future-stamped entry is deleted on the next write, caps or not.
    await cache.write(detail: _detail(), category: 'sub', selectedSeason: 1);
    final key = store.map.keys.single;
    final m = jsonDecode(store.map[key]!) as Map<String, dynamic>;
    m['savedAtMs'] = now.add(const Duration(days: 1)).millisecondsSinceEpoch;
    store.map[key] = jsonEncode(m);
    await cache.write(
      detail: _detail(title: 'T2', url: 'https://src.example/show/2'),
      category: 'sub',
      selectedSeason: 1,
    );
    expect(store.map.containsKey(key), isFalse);

    // Per-identity: B's entry survives A's eviction pressure.
    store.map.clear();
    final one = DetailOfflineCache(
      store: store,
      gate: () => gate,
      now: () => now,
      maxEntries: 1,
    );
    gate = _gate(identity: 'owner:a');
    await one.write(detail: _detail(title: 'A1'), category: 'sub', selectedSeason: 1);
    gate = _gate(identity: 'owner:b');
    await one.write(detail: _detail(title: 'B1'), category: 'sub', selectedSeason: 1);
    gate = _gate(identity: 'owner:a');
    now = now.add(const Duration(minutes: 1));
    await one.write(
      detail: _detail(title: 'A2', url: 'https://src.example/show/2'),
      category: 'sub',
      selectedSeason: 1,
    );
    gate = _gate(identity: 'owner:b');
    final bSnap = await one.read(
      sourceId: 'src',
      url: 'https://src.example/show/1',
      category: 'sub',
    );
    expect(bSnap!.detail.title, 'B1');
    expect(store.map.length, 2);

    // Key bytes count toward the total cap.
    store.map.clear();
    gate = _gate();
    await cache.write(detail: _detail(), category: 'sub', selectedSeason: 1);
    final k = store.map.keys.single;
    final valueBytes = utf8.encode(store.map[k]!).length;
    final keyBytes = utf8.encode(k).length;
    final capped = DetailOfflineCache(
      store: store,
      gate: () => gate,
      now: () => now,
      // Two values + one key fit; two values + two keys do not.
      maxTotalBytes: valueBytes * 2 + keyBytes,
    );
    now = now.add(const Duration(minutes: 1));
    await capped.write(
      detail: _detail(title: 'T2', url: 'https://src.example/show/2'),
      category: 'sub',
      selectedSeason: 1,
    );
    expect(store.map.length, 1);
  });

  test('older persist never overwrites a newer snapshot', () async {
    expect(
      await cache.write(
        detail: _detail(title: 'New'),
        category: 'sub',
        selectedSeason: 1,
        savedAt: now,
      ),
      isTrue,
    );
    expect(
      await cache.write(
        detail: _detail(title: 'Old'),
        category: 'sub',
        selectedSeason: 1,
        savedAt: now.subtract(const Duration(hours: 2)),
      ),
      isFalse,
    );
    expect((await read())!.detail.title, 'New');
  });

  test('android backup rules exclude the hive file', () {
    final backup = File(
      'android/app/src/main/res/xml/companion_backup_rules.xml',
    ).readAsStringSync();
    final extraction = File(
      'android/app/src/main/res/xml/companion_extraction_rules.xml',
    ).readAsStringSync();
    for (final xml in [backup, extraction]) {
      expect(xml, contains('app_flutter/detail_offline_cache.hive'));
      // The quarantined corrupt box carries the same snapshots.
      expect(
        xml,
        contains('app_flutter/detail_offline_cache.hive.corrupt'),
      );
    }
    // Both extraction sections (cloud + device transfer) exclude it.
    expect(
      'detail_offline_cache.hive.corrupt'.allMatches(extraction).length,
      2,
    );
    expect(extraction, contains('<device-transfer>'));
    expect(extraction, contains('<cloud-backup>'));
  });


  test('HIGH-D2: credential params without underscore are stripped',
      () async {
    const names = [
      'authorization',
      'pwd',
      'authkey',
      'accesskey',
      'privatekey',
      'sessionkey',
      'secretkey',
      'signkey',
      'GoogleAccessId',
      'accesstoken',
      'authtoken',
      'refreshtoken',
      'idtoken',
      'sessiontoken',
      'clientsecret',
      'apisecret',
      'userpassword',
      'accessid',
      'googleaccessid',
      'pass',
      'pin',
      'token2',
      'data[token]',
    ];
    final query = names.map((n) => '$n=sekret').join('&');
    final detail = _detail().copyWith(
      cover: ImageUrl('https://img.example/c.jpg?$query&w=400'),
      episodes: [
        Episode(
          id: const EntityId('e1'),
          title: 'Episode 1',
          number: 1,
          url: WebUrl('https://src.example/watch/1?$query&page=2'),
        ),
      ],
    );
    await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
    final raw = store.map.values.single;
    expect(raw.contains('sekret'), isFalse);
    for (final n in names) {
      expect(raw.contains(n), isFalse, reason: n);
    }
    final snap = await read();
    expect(snap!.detail.cover, 'https://img.example/c.jpg?w=400');
    expect(snap.detail.episodes.single.url,
        'https://src.example/watch/1?page=2');
  });

  test('MEDIUM2: prose fragment/matrix/encoded/data-video dropped',
      () async {
    final detail = _detail().copyWith(
      description: 'a #access_token=sekret b watch;token=sekret/1 c '
          'watch%3Ftoken%3Dsekret d live.M3U8%3Ftoken%3Dsekret e '
          'data:video/mp4;base64,AAAA f ;token=sekret g '
          'watch%253Ftoken%253Dsekret h #chapter=2 i page=2 j '
          'hello%20world k token=sekret l',
      episodes: const [
        Episode(
          id: EntityId('e1'),
          title: 'Episode 1',
          number: 1,
          url: WebUrl('data:video/mp4;base64,AAAA'),
        ),
        Episode(
          id: EntityId('e2'),
          title: 'Episode 2',
          number: 2,
          url: WebUrl('live.M3U8%3Ftoken%3Dsekret'),
        ),
        Episode(
          id: EntityId('e3'),
          title: 'Episode 3',
          number: 3,
          url: WebUrl('watch%3Ftoken%3Dsekret&page=3'),
        ),
      ],
    );
    await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
    final raw = store.map.values.single;
    for (final bad in [
      'sekret',
      'access_token',
      'M3U8',
      'm3u8',
      'data:video',
      ';token',
      '#access',
    ]) {
      expect(raw.contains(bad), isFalse, reason: bad);
    }
    final snap = await read();
    expect(snap!.detail.description, contains('watch/1'));
    expect(snap.detail.description, contains('#chapter=2'));
    expect(snap.detail.description, contains('page=2'));
    expect(snap.detail.description, contains('hello%20world'));
    expect(snap.detail.episodes[0].url, isEmpty);
    expect(snap.detail.episodes[1].url, isEmpty);
    expect(snap.detail.episodes[2].url, 'watch?page=3');
  });

  test('MEDIUM3: adult genre punctuation/emoji/fullwidth variants',
      () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      'R.18',
      'Adult (18+)',
      '🔞',
      'Hentai!',
      '18＋',
      '18+ Only',
      'NSFW! adult',
      'ＮＳＦＷ',
      '１８＋',
      '18+only',
    ]) {
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    expect(
      await cache.write(
        detail: _detail().copyWith(
          tags: const [MediaTag(name: '🔞')],
        ),
        category: 'sub',
        selectedSeason: 1,
      ),
      isFalse,
    );
    expect(store.map, isEmpty);
    // Innocent genres still write with the adult toggle off.
    expect(
      await cache.write(
        detail: _detail(genres: const ['Action', 'Romance']),
        category: 'sub',
        selectedSeason: 1,
      ),
      isTrue,
    );
  });

  test('MEDIUM4: equal stamp cross-instance, last initiated wins',
      () async {
    final blocking = _BlockingStore();
    final a = DetailOfflineCache(
      store: blocking,
      gate: () => gate,
      now: () => now,
    );
    final b = DetailOfflineCache(
      store: blocking,
      gate: () => gate,
      now: () => now,
    );
    blocking.blockSubstring = 'FirstInitiated';
    blocking.block = Completer<void>();
    // Same fetch stamp both sides; A initiates first and lands last.
    final first = a.write(
      detail: _detail(title: 'FirstInitiated'),
      category: 'sub',
      selectedSeason: 1,
      savedAt: now,
    );
    await blocking.started.future;
    final second = b.write(
      detail: _detail(title: 'SecondInitiated'),
      category: 'sub',
      selectedSeason: 1,
      savedAt: now,
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    blocking.block!.complete();
    await first;
    await second;
    final snap = await b.read(
      sourceId: 'src',
      url: 'https://src.example/show/1',
      category: 'sub',
    );
    expect(snap!.detail.title, 'SecondInitiated');
  });

  test('MEDIUM1: adult partial hidden on gate flip, landing stays hidden',
      () async {
    final flips = <String, DetailOfflineGate Function()>{
      'adultToggles': () => _gate(adultMeta: false, nsfw: false),
      'incognito': () => _gate(incognito: true),
      'identity': () => _gate(identity: 'other:adult'),
      'nsfw': () => _gate(nsfw: false),
      'adultMeta': () => _gate(adultMeta: false),
    };
    for (final entry in flips.entries) {
      gate = _gate();
      store.map.clear();
      final release = Completer<MediaDetail>();
      final c = DetailCubit(
        repo: _PartialWaitRepo(
          _detail(title: 'PartialAdult', adult: true),
          release,
        ),
        url: const WebUrl('https://src.example/show/1'),
        sourceId: const SourceId('src'),
        prefs: _Prefs(),
        offlineCache: cache,
      );
      final loading = c.load();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(c.state.detail!.title, 'PartialAdult', reason: entry.key);
      gate = entry.value();
      // Any live-gate notifier re-runs the re-gate against the flip.
      PlaybackPrefs.nsfwSourcesChanges.value++;
      expect(c.state.detail, isNull, reason: entry.key);
      expect(c.state.showingOfflineCache, isFalse, reason: entry.key);
      // The fetch landing must not repaint what the flip hid.
      release.complete(_detail(title: 'FullAdult', adult: true));
      await loading;
      expect(c.state.detail, isNull, reason: entry.key);
      expect(c.state.status, DetailStatus.error, reason: entry.key);
      await c.close();
    }
    // Flip between fetch start and the partial paint: the partial
    // must not paint at all under the new identity.
    gate = _gate();
    final release = Completer<MediaDetail>();
    final c = DetailCubit(
      repo: _PartialWaitRepo(
        _detail(title: 'PartialAdult', adult: true),
        release,
      ),
      url: const WebUrl('https://src.example/show/1'),
      sourceId: const SourceId('src'),
      prefs: _Prefs(),
      offlineCache: cache,
    );
    final loading = c.load();
    gate = _gate(identity: 'other:adult');
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(c.state.detail, isNull);
    release.complete(_detail(title: 'FullAdult', adult: true));
    await loading;
    expect(c.state.detail, isNull);
    await c.close();
    gate = _gate();
  });

  test('LOW: sourceId case/whitespace normalized in lookup and NSFW check',
      () async {
    await cache.write(
      detail: _detail(),
      category: 'sub',
      selectedSeason: 1,
      keySourceId: ' Src ',
    );
    final snap = await cache.read(
      sourceId: 'SRC',
      url: 'https://src.example/show/1',
      category: 'sub',
    );
    expect(snap, isNotNull);
    final nsfwCache = DetailOfflineCache(
      store: store,
      gate: () => gate,
      now: () => now,
      sourceIsAdult: (id) => id == 'nsfw-src',
    );
    gate = _gate(adultMeta: false);
    expect(
      await nsfwCache.write(
        detail: _detail(sourceId: ' NSFW-SRC '),
        category: 'sub',
        selectedSeason: 1,
        keySourceId: '',
      ),
      isFalse,
    );
    gate = _gate();
  });

  test('LOW: double-encoded and tab-bearing params stripped', () async {
    final detail = _detail().copyWith(
      description: 'see tok\ten=sekret and page=2 end',
      episodes: const [
        Episode(
          id: EntityId('e1'),
          title: 'Episode 1',
          number: 1,
          url: WebUrl(
            'https://src.example/watch/1?%2574oken=sekret'
            '&access%255Ftoken=sekret&%09auth_token=sekret&page=2',
          ),
        ),
      ],
    );
    await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
    final raw = store.map.values.single;
    expect(raw.contains('sekret'), isFalse);
    final snap = await read();
    expect(snap!.detail.episodes.single.url,
        'https://src.example/watch/1?page=2');
    expect(snap.detail.description, contains('page=2'));
  });

  test('LOW: selectedSeason/progress clamp on write, update and tamper',
      () async {
    await cache.write(
      detail: _detail(),
      category: 'sub',
      selectedSeason: 99999,
      progress: 999999999,
    );
    var snap = await read();
    expect(snap!.selectedSeason, detailOfflineMaxSeason);
    expect(snap.progress, detailOfflineMaxProgress);
    await cache.updateProgress(
      sourceId: 'src',
      url: 'https://src.example/show/1',
      category: 'sub',
      selectedSeason: 0,
      progress: -5,
    );
    snap = await read();
    expect(snap!.selectedSeason, 1);
    expect(snap.progress, 0);
    // Tampered envelope values clamp on decode, not served verbatim.
    final key = store.map.keys.single;
    final m = jsonDecode(store.map[key]!) as Map<String, dynamic>;
    m['selectedSeason'] = 424242;
    m['progress'] = -99;
    store.map[key] = jsonEncode(m);
    snap = await read();
    expect(snap!.selectedSeason, detailOfflineMaxSeason);
    expect(snap.progress, 0);
  });

  test('H1: adult landing without partial re-gated (load/refresh/category)',
      () async {
    DetailCubit makeCubit(Future<MediaDetail> Function(String) handler) =>
        DetailCubit(
          repo: _Repo(handler),
          url: const WebUrl('https://src.example/show/1'),
          sourceId: const SourceId('src'),
          prefs: _Prefs(),
          offlineCache: cache,
        );
    // Load, no snapshot, no partial: identity flip or adult gate
    // open->closed mid-fetch blocks the landing.
    final flips = <String, DetailOfflineGate Function()>{
      'adultToggles': () => _gate(adultMeta: false, nsfw: false),
      'incognito': () => _gate(incognito: true),
      'identity': () => _gate(identity: 'other:adult'),
      'nsfw': () => _gate(nsfw: false),
      'adultMeta': () => _gate(adultMeta: false),
    };
    for (final entry in flips.entries) {
      gate = _gate();
      store.map.clear();
      final release = Completer<MediaDetail>();
      final c = makeCubit((_) => release.future);
      final loading = c.load();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(c.state.detail, isNull, reason: entry.key);
      gate = entry.value();
      PlaybackPrefs.nsfwSourcesChanges.value++;
      release.complete(_detail(title: 'FullAdult', adult: true));
      await loading;
      expect(c.state.detail, isNull, reason: entry.key);
      expect(c.state.status, DetailStatus.error, reason: entry.key);
      await c.close();
    }
    // No age/Kids prohibition: fetch+land under a gate closed by
    // incognito privacy or the viewer's own adult toggles stands;
    // only open->closed flips (above) and identity flips block.
    final cases = <(DetailOfflineGate, DetailOfflineGate, bool)>[
      (_gate(incognito: true), _gate(incognito: true), true),
      (_gate(incognito: true), _gate(incognito: true, adultMeta: false), true),
      (_gate(incognito: true), _gate(adultMeta: false), true),
      (_gate(adultMeta: false), _gate(adultMeta: false), true),
      (_gate(), _gate(), true),
      // Profile resolving mid-fetch (unknown -> known identity) is
      // not an identity flip.
      (
        _gate(
          identity: '',
          loaded: false,
          incognito: true,
          adultMeta: false,
          nsfw: false,
        ),
        _gate(),
        true,
      ),
      (
        _gate(
          identity: '',
          loaded: false,
          incognito: true,
          adultMeta: false,
          nsfw: false,
        ),
        _gate(adultMeta: false),
        true,
      ),
    ];
    for (final (start, land, allowed) in cases) {
      gate = start;
      store.map.clear();
      final release = Completer<MediaDetail>();
      final c = makeCubit((_) => release.future);
      final loading = c.load();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      gate = land;
      release.complete(_detail(title: 'FullAdult', adult: true));
      await loading;
      expect(c.state.detail?.title, allowed ? 'FullAdult' : null,
          reason: 'adultMeta=${land.adultMetadataAllowed} '
              'incognito=${land.incognito}');
      await c.close();
    }
    // Refresh without partial: same landing wall.
    gate = _gate();
    store.map.clear();
    var refreshRelease = Completer<MediaDetail>();
    var first = true;
    final rc = makeCubit((_) {
      if (first) {
        first = false;
        return Future.value(_detail(title: 'Before'));
      }
      return refreshRelease.future;
    });
    await rc.load();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(rc.state.detail!.title, 'Before');
    final refreshing = rc.refresh();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    gate = _gate(adultMeta: false);
    PlaybackPrefs.nsfwSourcesChanges.value++;
    refreshRelease.complete(_detail(title: 'FullAdult', adult: true));
    await refreshing;
    expect(rc.state.detail, isNull);
    expect(rc.state.status, DetailStatus.error);
    await rc.close();
    // setCategory without partial: same landing wall.
    gate = _gate();
    store.map.clear();
    final catRelease = Completer<MediaDetail>();
    var catFirst = true;
    final cc = makeCubit((_) {
      if (catFirst) {
        catFirst = false;
        return Future.value(_detail(title: 'Before'));
      }
      return catRelease.future;
    });
    await cc.load();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(cc.state.detail!.title, 'Before');
    final switching = cc.setCategory('dub');
    await Future<void>.delayed(const Duration(milliseconds: 30));
    gate = _gate(identity: 'other:adult');
    catRelease.complete(_detail(title: 'FullAdult', adult: true));
    expect(await switching, isTrue);
    expect(cc.state.detail, isNull);
    expect(cc.state.status, DetailStatus.error);
    await cc.close();
    // Partial painted in incognito stands when the viewer's adult
    // toggle flips off too (no age/Kids prohibition); staying in
    // incognito keeps it as well.
    for (final flipAdultToggle in [true, false]) {
      gate = _gate(incognito: true);
      store.map.clear();
      final release = Completer<MediaDetail>();
      final c = DetailCubit(
        repo: _PartialWaitRepo(
          _detail(title: 'PartialAdult', adult: true),
          release,
        ),
        url: const WebUrl('https://src.example/show/1'),
        sourceId: const SourceId('src'),
        prefs: _Prefs(),
        offlineCache: cache,
      );
      final loading = c.load();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(c.state.detail!.title, 'PartialAdult');
      if (flipAdultToggle) {
        gate = _gate(incognito: true, adultMeta: false);
        PlaybackPrefs.nsfwSourcesChanges.value++;
        expect(c.state.detail!.title, 'PartialAdult');
      }
      release.complete(_detail(title: 'FullAdult', adult: true));
      await loading;
      expect(c.state.detail?.title, 'FullAdult');
      await c.close();
    }
    gate = _gate();
  });

  test('M1: credential param spellings + encoded-equals stripped', () async {
    const names = [
      'authorisation',
      'credentialId',
      'tokenValue',
      'secretValue',
      'pwdHash',
      'passwordHash',
      'otpCode',
      'pinCode',
      'authCode',
      'accessCode',
      'tokens',
      'apiKeys',
      'private',
    ];
    for (final name in names) {
      store.map.clear();
      final detail = _detail().copyWith(
        description: 'see $name=sekret and page=2 end',
        episodes: [
          Episode(
            id: const EntityId('e1'),
            title: 'Episode 1',
            number: 1,
            url: WebUrl('https://src.example/watch/1?$name=sekret&page=2'),
          ),
        ],
      );
      await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
      expect(store.map.values.single.contains('sekret'), isFalse,
          reason: name);
      final snap = await read();
      expect(snap!.detail.episodes.single.url,
          'https://src.example/watch/1?page=2',
          reason: name);
      expect(snap.detail.description, contains('page=2'), reason: name);
    }
    // Encoded equals: query, fragment, matrix, path segment, prose.
    store.map.clear();
    final detail = _detail().copyWith(
      description: 'see token%3Dsekret and page=2 end',
      episodes: const [
        Episode(
          id: EntityId('e1'),
          title: 'Episode 1',
          number: 1,
          url: WebUrl(
            'https://src.example/watch/1?token%3Dsekret&page=2'
            '#token%3Dsekret',
          ),
        ),
        Episode(
          id: EntityId('e2'),
          title: 'Episode 2',
          number: 2,
          url: WebUrl('https://src.example/watch;token%3Dsekret/2'),
        ),
        Episode(
          id: EntityId('e3'),
          title: 'Episode 3',
          number: 3,
          url: WebUrl('https://src.example/watch/token%3Dsekret/3'),
        ),
      ],
    );
    await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
    expect(store.map.values.single.contains('sekret'), isFalse);
    final snap = await read();
    expect(snap!.detail.episodes[0].url, 'https://src.example/watch/1?page=2');
    expect(snap.detail.description, contains('page=2'));
  });

  test('M2: prose colon/JSON credentials stripped, innocent colon stands',
      () async {
    const prose = [
      'Authorization: Bearer sekret',
      'Authorisation: Bearer sekret',
      'Authorization Bearer sekret',
      'password: sekret',
      'token: sekret',
      'api_key: sekret',
      '"password": "sekret"',
      '"api_key":"sekret"',
      '"token" = "sekret"',
      'accessToken: sekret',
      'credentialId: sekret',
    ];
    for (final line in prose) {
      store.map.clear();
      final detail = _detail().copyWith(
        description: 'Episode: 1 Title: Foo $line tail',
      );
      await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
      expect(store.map.values.single.contains('sekret'), isFalse,
          reason: line);
      final snap = await read();
      expect(snap!.detail.description, contains('Episode: 1'), reason: line);
      expect(snap.detail.description, contains('Title: Foo'), reason: line);
      expect(snap.detail.description, contains('tail'), reason: line);
    }
  });

  test('M3+LOW: adult genre spellings classify, innocent genres write',
      () async {
    const adultGenres = [
      '+18',
      '18plus',
      '18 Plus',
      '21+',
      'R21',
      'R-21',
      'NC-17',
      'NC17',
      'TV-MA',
      'MA18+',
      'R18G',
      '18禁',
      '１８禁',
      'アダルト',
      '成人向け',
      'Dewasa',
      'Khusus Dewasa',
      '18 Tahun ke Atas',
      'Ecchi',
      'Smut',
      'Lewd',
      'Mesum',
      'Ｅｃｃｈｉ',
      'Ec\u200Bchi',
      'Ec\u0000chi',
    ];
    gate = _gate(adultMeta: false);
    for (final genre in adultGenres) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in ['Action', 'Romance', 'Remaja', 'Semua Umur', 'TV-PG']) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });

  test('M4: stream/dangerous-scheme URLs blank, http/https pages stand',
      () async {
    const blankUrls = [
      'https://cdn.example/live.hls',
      'https://cdn.example/subs.srt',
      'https://cdn.example/list.m3u',
      'https://cdn.example/list.pls',
      'file:///etc/passwd',
      'javascript:alert(1)',
      'intent://scan/#Intent;scheme=zxing;end',
      'content://media/external/video/1',
    ];
    for (final url in blankUrls) {
      store.map.clear();
      final detail = _detail().copyWith(
        description: 'see $url end',
        episodes: [
          Episode(
            id: const EntityId('e1'),
            title: 'Episode 1',
            number: 1,
            url: WebUrl(url),
          ),
        ],
      );
      await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
      final snap = await read();
      expect(snap!.detail.episodes.single.url, '', reason: url);
      expect(snap.detail.description, isNot(contains(url)), reason: url);
      expect(snap.detail.description, contains('end'), reason: url);
    }
    // A stream/dangerous value in a parameter strips the parameter;
    // the safe page itself stands.
    for (final url in [
      'https://src.example/watch/1?file=live.m3u&page=2',
      'https://src.example/watch/1?file=live.hls&page=2',
      'https://src.example/watch/1?next=file:///etc/passwd&page=2',
    ]) {
      store.map.clear();
      final detail = _detail().copyWith(
        episodes: [
          Episode(
            id: const EntityId('e1'),
            title: 'Episode 1',
            number: 1,
            url: WebUrl(url),
          ),
        ],
      );
      await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
      final snap = await read();
      expect(snap!.detail.episodes.single.url,
          'https://src.example/watch/1?page=2',
          reason: url);
    }
    // Safe pages stand, relative ones too.
    store.map.clear();
    final detail = _detail().copyWith(
      description: 'see https://src.example/watch/1?page=2 end',
      episodes: const [
        Episode(
          id: EntityId('e1'),
          title: 'Episode 1',
          number: 1,
          url: WebUrl('https://src.example/watch/1?page=2'),
        ),
        Episode(
          id: EntityId('e2'),
          title: 'Episode 2',
          number: 2,
          url: WebUrl('/watch/2?page=2'),
        ),
      ],
    );
    await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
    final snap = await read();
    expect(snap!.detail.episodes[0].url, 'https://src.example/watch/1?page=2');
    expect(snap.detail.episodes[1].url, '/watch/2?page=2');
    expect(
      snap.detail.description,
      contains('https://src.example/watch/1?page=2'),
    );
  });

  test('LOW: ZWSP/fullwidth/null params and sourceId fold', () async {
    const names = [
      'tok\u200Ben',
      'tok\u0000en',
      'ｔｏｋｅｎ',
      'ｐａｓｓｗｏｒｄ',
    ];
    for (final name in names) {
      store.map.clear();
      final detail = _detail().copyWith(
        description: 'see $name=sekret and page=2 end',
        episodes: [
          Episode(
            id: const EntityId('e1'),
            title: 'Episode 1',
            number: 1,
            url: WebUrl('https://src.example/watch/1?$name=sekret&page=2'),
          ),
        ],
      );
      await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
      expect(store.map.values.single.contains('sekret'), isFalse,
          reason: name);
      final snap = await read();
      expect(snap!.detail.episodes.single.url,
          'https://src.example/watch/1?page=2',
          reason: name);
    }
    // Source id folds for the NSFW lookup and for the cache key.
    final nsfwCache = DetailOfflineCache(
      store: store,
      gate: () => gate,
      now: () => now,
      sourceIsAdult: (id) => id == 'nsfw-src',
    );
    gate = _gate(adultMeta: false);
    for (final variant in ['ｎｓｆｗ－ｓｒｃ', 'nsfw\u200B-src', 'nsfw\u0000-src']) {
      store.map.clear();
      expect(
        await nsfwCache.write(
          detail: _detail(sourceId: variant),
          category: 'sub',
          selectedSeason: 1,
          keySourceId: '',
        ),
        isFalse,
        reason: variant,
      );
    }
    gate = _gate();
    store.map.clear();
    await cache.write(
      detail: _detail(),
      category: 'sub',
      selectedSeason: 1,
      keySourceId: 'ｓｒｃ',
    );
    expect(await read(), isNotNull);
  });


  test('HIGH: setCategory re-gates after the prefs await, before emit',
      () async {
    for (final flip in <DetailOfflineGate Function()>[
      () => _gate(adultMeta: false),
      () => _gate(identity: 'other:adult'),
      () => _gate(nsfw: false),
      () => _gate(incognito: true),
    ]) {
      gate = _gate();
      store.map.clear();
      final prefs = _FlipPrefs();
      final c = DetailCubit(
        repo: _Repo(
          (cat) async => cat == 'dub'
              ? _detail(title: 'FullAdult', adult: true)
              : _detail(title: 'Before'),
        ),
        url: const WebUrl('https://src.example/show/1'),
        sourceId: const SourceId('src'),
        prefs: prefs,
        offlineCache: cache,
      );
      await c.load();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(c.state.detail!.title, 'Before');
      // The fetch lands clean; the gate flips only inside the prefs
      // write that follows it. The emit must still be blocked.
      prefs.onSet = () => gate = flip();
      expect(await c.setCategory('dub'), isTrue);
      expect(c.state.detail, isNull);
      expect(c.state.status, DetailStatus.error);
      expect(store.map.values.join().contains('FullAdult'), isFalse);
      await c.close();
    }
    // Control: no flip during prefs, the switch paints and persists.
    gate = _gate();
    store.map.clear();
    final prefs = _FlipPrefs();
    final c = DetailCubit(
      repo: _Repo(
        (cat) async => cat == 'dub'
            ? _detail(title: 'FullAdult', adult: true)
            : _detail(title: 'Before'),
      ),
      url: const WebUrl('https://src.example/show/1'),
      sourceId: const SourceId('src'),
      prefs: prefs,
      offlineCache: cache,
    );
    await c.load();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(await c.setCategory('dub'), isTrue);
    expect(c.state.detail!.title, 'FullAdult');
    expect(c.state.category, 'dub');
    await c.close();
    gate = _gate();
  });

  test('M1: code/sign params, token[0] prose, word-joiner fold', () async {
    const names = [
      'confirmationCode',
      'emailCode',
      'smsCode',
      'mfaCode',
      'totpCode',
      'twoFactorCode',
      'recoveryCode',
      'backupCode',
      'authenticatorCode',
      'confirmation_code',
      'two_factor_code',
      'confirmationcode',
      'twofactorcode',
      'signValue',
      'signed',
      'signedValue',
      'signed_value',
      'signvalue',
      'signedvalue',
      'mfa',
      'totp',
    ];
    for (final name in names) {
      store.map.clear();
      final detail = _detail().copyWith(
        description: 'see $name=sekret and page=2 end',
        episodes: [
          Episode(
            id: const EntityId('e1'),
            title: 'Episode 1',
            number: 1,
            url: WebUrl('https://src.example/watch/1?$name=sekret&page=2'),
          ),
        ],
      );
      await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
      expect(store.map.values.single.contains('sekret'), isFalse,
          reason: name);
      final snap = await read();
      expect(snap!.detail.episodes.single.url,
          'https://src.example/watch/1?page=2',
          reason: name);
      expect(snap.detail.description, contains('page=2'), reason: name);
    }
    // Indexed parameter, in the URL and as prose assignments.
    for (final prose in [
      'see token[0]=sekret and page=2 end',
      'see token[0]: sekret tail',
      'see "token[0]": "sekret" tail',
    ]) {
      store.map.clear();
      final detail = _detail().copyWith(
        description: prose,
        episodes: const [
          Episode(
            id: EntityId('e1'),
            title: 'Episode 1',
            number: 1,
            url: WebUrl('https://src.example/watch/1?token[0]=sekret&page=2'),
          ),
        ],
      );
      await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
      expect(store.map.values.single.contains('sekret'), isFalse,
          reason: prose);
      final snap = await read();
      expect(snap!.detail.episodes.single.url,
          'https://src.example/watch/1?page=2',
          reason: prose);
    }
    // Word joiner (U+2060) folds like the other invisibles: parameter
    // names, schemes, genres and source ids.
    for (final name in ['tok\u2060en', 'pass\u2060word']) {
      store.map.clear();
      final detail = _detail().copyWith(
        description: 'see $name=sekret and page=2 end',
        episodes: [
          Episode(
            id: const EntityId('e1'),
            title: 'Episode 1',
            number: 1,
            url: WebUrl('https://src.example/watch/1?$name=sekret&page=2'),
          ),
        ],
      );
      await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
      expect(store.map.values.single.contains('sekret'), isFalse,
          reason: name);
      final snap = await read();
      expect(snap!.detail.episodes.single.url,
          'https://src.example/watch/1?page=2',
          reason: name);
    }
    store.map.clear();
    final schemeDetail = _detail().copyWith(
      description: 'see fi\u2060le:///etc/passwd end',
      episodes: const [
        Episode(
          id: EntityId('e1'),
          title: 'Episode 1',
          number: 1,
          url: WebUrl('fi\u2060le:///etc/passwd'),
        ),
      ],
    );
    await cache.write(detail: schemeDetail, category: 'sub', selectedSeason: 1);
    expect(store.map.values.single.contains('passwd'), isFalse);
    final schemeSnap = await read();
    expect(schemeSnap!.detail.episodes.single.url, '');
    expect(schemeSnap.detail.description, contains('end'));
    gate = _gate(adultMeta: false);
    store.map.clear();
    expect(
      await cache.write(
        detail: _detail(genres: const ['Ec\u2060chi']),
        category: 'sub',
        selectedSeason: 1,
      ),
      isFalse,
    );
    final nsfwCache = DetailOfflineCache(
      store: store,
      gate: () => gate,
      now: () => now,
      sourceIsAdult: (id) => id == 'nsfw-src',
    );
    store.map.clear();
    expect(
      await nsfwCache.write(
        detail: _detail(sourceId: 'nsfw\u2060-src'),
        category: 'sub',
        selectedSeason: 1,
        keySourceId: '',
      ),
      isFalse,
    );
    gate = _gate();
  });

  test('M2: prose credential names, spaced equals/arrow, JSON', () async {
    const prose = [
      'jwt: sekret',
      'hmac: sekret',
      'csrf: sekret',
      'authkey: sekret',
      'sessionkey: sekret',
      'signkey: sekret',
      'tokenId: sekret',
      'sessionId: sekret',
      'authId: sekret',
      'accessId: sekret',
      'keyId: sekret',
      'signedUrl: sekret',
      'masterKey: sekret',
      'encryptionKey: sekret',
      'signingKey: sekret',
      'mfa: sekret',
      'token_id: sekret',
      'signed_url: sekret',
      'master_key: sekret',
      'auth_key: sekret',
      'jwt=sekret',
      'mfa=sekret',
      'password = sekret',
      'password => sekret',
      'password=sekret',
      'token = sekret',
      '"password" => "sekret"',
      '"password" = sekret',
      '{"password" : "sekret"}',
      '{"jwt":"sekret"}',
      '{"signedUrl": "sekret"}',
    ];
    for (final line in prose) {
      store.map.clear();
      final detail = _detail().copyWith(
        description: 'Episode: 1 Title: Foo $line tail',
      );
      await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
      expect(store.map.values.single.contains('sekret'), isFalse,
          reason: line);
      final snap = await read();
      expect(snap!.detail.description, contains('Episode: 1'), reason: line);
      expect(snap.detail.description, contains('Title: Foo'), reason: line);
      expect(snap.detail.description, contains('tail'), reason: line);
    }
  });

  test('M3: rating-board/non-English/explicit genres classify', () async {
    const adultGenres = [
      'FSK18',
      'FSK 18',
      'MA15+',
      'MA 15+',
      '17+',
      'D17',
      'D21',
      'Over18',
      'Over 18',
      '18up',
      '18 Up',
      'RatedX',
      'Rated X',
      'M18',
      '18R',
      'Adulto',
      'Solo Adultos',
      'Adulte',
      'Erwachsene',
      'Volwassenen',
      'Adulti',
      'Yetişkin',
      'Người Lớn',
      'Softcore',
      'Hardcore',
      'Explicit',
      'Explicit Content',
      'Sexual',
      'Sexual Content',
      'Nudity',
      'Eroge',
      'エロ',
      '官能',
      'エロゲ',
      '성인',
    ];
    gate = _gate(adultMeta: false);
    for (final genre in adultGenres) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      'Action',
      'Romance',
      'Remaja',
      'Semua Umur',
      'TV-PG',
      'FSK12',
      'Rated PG',
      'Over 13',
      'Coming of Age',
      'Family',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });

  test('M4: more stream extensions, trailing dot, scheme/data blank',
      () async {
    const blankUrls = [
      'https://cdn.example/live.m4s',
      'https://cdn.example/subs.ass',
      'https://cdn.example/subs.ssa',
      'https://cdn.example/list.xspf',
      'https://cdn.example/list.asx',
      'https://cdn.example/movie.mpg',
      'https://cdn.example/movie.mpeg',
      'https://cdn.example/audio.m4a',
      'https://cdn.example/movie.ogv',
      'https://cdn.example/movie.asf',
      'https://cdn.example/movie.divx',
      'https://cdn.example/movie.mts',
      'https://cdn.example/movie.ism',
      'https://cdn.example/live.m3u8.',
      'live.m3u8.',
      'fi\u2060le:///etc/passwd',
      'java\u2060script:alert(1)',
      'data:text/html;base64,PHNjcmlwdD5zZWtyZXQ8L3NjcmlwdD4=',
      'data:application/octet-stream;base64,c2VrcmV0',
    ];
    for (final url in blankUrls) {
      store.map.clear();
      final detail = _detail().copyWith(
        description: 'see $url end',
        episodes: [
          Episode(
            id: const EntityId('e1'),
            title: 'Episode 1',
            number: 1,
            url: WebUrl(url),
          ),
        ],
      );
      await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
      final snap = await read();
      expect(snap!.detail.episodes.single.url, '', reason: url);
      expect(snap.detail.description, isNot(contains(url)), reason: url);
      expect(snap.detail.description, contains('end'), reason: url);
    }
    // Stream/data values in a parameter strip the parameter only.
    for (final url in [
      'https://src.example/watch/1?file=live.m4s&page=2',
      'https://src.example/watch/1?file=live.m3u8.&page=2',
      'https://src.example/watch/1?file=subs.ass&page=2',
      'https://src.example/watch/1'
          '?next=data%3Atext%2Fhtml%3Bbase64%2Cc2VrcmV0&page=2',
      'https://src.example/watch/1'
          '?next=data%3Aapplication%2Foctet-stream%3Bbase64%2Cc2VrcmV0'
          '&page=2',
    ]) {
      store.map.clear();
      final detail = _detail().copyWith(
        episodes: [
          Episode(
            id: const EntityId('e1'),
            title: 'Episode 1',
            number: 1,
            url: WebUrl(url),
          ),
        ],
      );
      await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
      final snap = await read();
      expect(snap!.detail.episodes.single.url,
          'https://src.example/watch/1?page=2',
          reason: url);
    }
    // Safe pages and image data URIs stand.
    store.map.clear();
    final detail = _detail().copyWith(
      description: 'see https://src.example/page.html and '
          'data:image/png;base64,iVBORw0KGgo= end',
      episodes: const [
        Episode(
          id: EntityId('e1'),
          title: 'Episode 1',
          number: 1,
          url: WebUrl('https://src.example/page.html?page=2'),
        ),
      ],
    );
    await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
    final snap = await read();
    expect(
        snap!.detail.episodes.single.url, 'https://src.example/page.html?page=2');
    expect(snap.detail.description, contains('data:image/png'));
  });

  test('LOW: password is, Authorization Digest response', () async {
    const prose = [
      'password is sekret',
      'Password is: sekret',
      'the password is "sekret"',
      'Authorization: Digest username="u", realm="r", '
          'response="sekret", qop=auth',
      'Authorization Digest response=sekret',
      'Digest response="sekret"',
      'WWW-Authenticate: Digest realm="r", nonce="sekret"',
    ];
    for (final line in prose) {
      store.map.clear();
      final detail = _detail().copyWith(
        description: 'Episode: 1 Title: Foo $line tail',
      );
      await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
      expect(store.map.values.single.contains('sekret'), isFalse,
          reason: line);
      final snap = await read();
      expect(snap!.detail.description, contains('Episode: 1'), reason: line);
      expect(snap.detail.description, contains('tail'), reason: line);
    }
  });


  test('HIGH: setCategory snapshot path re-gates after the prefs await',
      () async {
    for (final flip in <DetailOfflineGate Function()>[
      () => _gate(adultMeta: false),
      () => _gate(identity: 'other:adult'),
      () => _gate(nsfw: false),
      () => _gate(incognito: true),
    ]) {
      gate = _gate();
      store.map.clear();
      // The dub snapshot from an earlier visit is adult; the switch
      // fetch fails, so setCategory paints that snapshot, then writes
      // prefs. A gate flip inside that prefs write must hide it again.
      await cache.write(
        detail: _detail(title: 'DubAdult', adult: true),
        category: 'dub',
        selectedSeason: 1,
      );
      final prefs = _FlipPrefs();
      final c = DetailCubit(
        repo: _Repo((cat) async {
          if (cat == 'dub') throw Exception('offline');
          return _detail(title: 'Before');
        }),
        url: const WebUrl('https://src.example/show/1'),
        sourceId: const SourceId('src'),
        prefs: prefs,
        offlineCache: cache,
      );
      await c.load();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(c.state.detail!.title, 'Before');
      prefs.onSet = () => gate = flip();
      expect(await c.setCategory('dub'), isTrue);
      expect(c.state.detail, isNull);
      expect(c.state.status, DetailStatus.error);
      expect(c.state.showingOfflineCache, isFalse);
      await c.close();
    }
    // Control: no flip during prefs, the snapshot switch stands.
    gate = _gate();
    store.map.clear();
    await cache.write(
      detail: _detail(title: 'DubAdult', adult: true),
      category: 'dub',
      selectedSeason: 1,
    );
    final prefs = _FlipPrefs();
    final c = DetailCubit(
      repo: _Repo((cat) async {
        if (cat == 'dub') throw Exception('offline');
        return _detail(title: 'Before');
      }),
      url: const WebUrl('https://src.example/show/1'),
      sourceId: const SourceId('src'),
      prefs: prefs,
      offlineCache: cache,
    );
    await c.load();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(await c.setCategory('dub'), isTrue);
    expect(c.state.detail!.title, 'DubAdult');
    expect(c.state.category, 'dub');
    expect(c.state.showingOfflineCache, isTrue);
    await c.close();
    gate = _gate();
  });

  test('re-review6: rating-board/age genres classify, innocent write',
      () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      'PEGI18',
      'PEGI 18',
      'USK18',
      'USK 18',
      'BBFC18',
      'BBFC 18',
      'Rated18',
      'Rated 18',
      '18歳以上',
      '19금',
      '청불',
      'NotSafeForWork',
      'Not Safe For Work',
      'AgeRestricted',
      'Age Restricted',
      'Adult',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      'PEGI12',
      'USK12',
      'BBFC12',
      'Rated PG',
      '12歳以上',
      'Safe For Work',
      'Age Rating',
      'Action',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });

  test('re-review6: generic Authorization scheme, code/bracket params',
      () async {
    const prose = [
      'Authorization: Token sekret',
      'Authorization: ApiKey sekret',
      'Authorization Token sekret',
      'Authorization ApiKey sekret',
      'Authorization: CustomScheme sekret',
      'authorization: token sekret',
      'Proxy-Authorization: Token sekret',
    ];
    for (final line in prose) {
      store.map.clear();
      final detail = _detail().copyWith(
        description: 'Episode: 1 $line tail',
      );
      await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
      expect(store.map.values.single.contains('sekret'), isFalse,
          reason: line);
      final snap = await read();
      expect(snap!.detail.description, contains('tail'), reason: line);
    }
    // Narrative authorization stands; a nested generic-scheme value
    // drops its parameter.
    store.map.clear();
    final nested = _detail().copyWith(
      description: 'Authorization is required tail',
      episodes: const [
        Episode(
          id: EntityId('e1'),
          title: 'Episode 1',
          number: 1,
          url: WebUrl('https://src.example/watch/1'
              '?next=Authorization%20Token%20sekret&page=2'),
        ),
      ],
    );
    await cache.write(detail: nested, category: 'sub', selectedSeason: 1);
    expect(store.map.values.single.contains('sekret'), isFalse);
    final nestedSnap = await read();
    expect(nestedSnap!.detail.description,
        contains('Authorization is required'));
    expect(nestedSnap.detail.episodes.single.url,
        'https://src.example/watch/1?page=2');
    const names = [
      'verifyCode',
      'oneTimeCode',
      'one_time_code',
      'verifycode',
      'onetimecode',
      'token[foo]',
      'password[foo]',
      'data[token]',
      'nonce',
      'ticket',
      'serviceTicket',
      'service_ticket',
      'xsrf',
      'signing',
      'tokenHash',
      'secretHash',
    ];
    for (final name in names) {
      store.map.clear();
      final detail = _detail().copyWith(
        description: 'see $name=sekret and page=2 end',
        episodes: [
          Episode(
            id: const EntityId('e1'),
            title: 'Episode 1',
            number: 1,
            url: WebUrl('https://src.example/watch/1?$name=sekret&page=2'),
          ),
        ],
      );
      await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
      expect(store.map.values.single.contains('sekret'), isFalse,
          reason: name);
      final snap = await read();
      expect(snap!.detail.episodes.single.url,
          'https://src.example/watch/1?page=2',
          reason: name);
      expect(snap.detail.description, contains('page=2'), reason: name);
    }
    // Innocent bracket/code parameters stand.
    store.map.clear();
    final innocent = _detail().copyWith(
      episodes: const [
        Episode(
          id: EntityId('e1'),
          title: 'Episode 1',
          number: 1,
          url: WebUrl('https://src.example/watch/1'
              '?page[foo]=2&author[foo]=x&episodeCode=3'),
        ),
      ],
    );
    await cache.write(detail: innocent, category: 'sub', selectedSeason: 1);
    final innocentSnap = await read();
    expect(innocentSnap!.detail.episodes.single.url, contains('page'));
    expect(innocentSnap.detail.episodes.single.url, contains('episodeCode'));
  });

  test('re-review6 LOW: is-prose, hash/nonce/ticket prose, Digest spaces',
      () async {
    const prose = [
      'token is sekret',
      'secret is sekret',
      'api key is sekret',
      'API key is: sekret',
      'apikey is sekret',
      'tokenHash: sekret',
      'secretHash: sekret',
      'verifyCode: sekret',
      'oneTimeCode: sekret',
      'nonce: sekret',
      'ticket: sekret',
      'serviceTicket: sekret',
      'xsrf: sekret',
      'signing: sekret',
      'token[foo]: sekret',
      '"password[foo]": "sekret"',
      'Digest response = "sekret"',
      'Digest username = "u", response = "sekret"',
      'Authorization: Digest username = "u", response = sekret',
    ];
    for (final line in prose) {
      store.map.clear();
      final detail = _detail().copyWith(
        description: 'Episode: 1 Title: Foo $line tail',
      );
      await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
      expect(store.map.values.single.contains('sekret'), isFalse,
          reason: line);
      final snap = await read();
      expect(snap!.detail.description, contains('Episode: 1'), reason: line);
      expect(snap.detail.description, contains('tail'), reason: line);
    }
  });

  test('re-review6 LOW: more stream extensions blank', () async {
    for (final ext in [
      'wma',
      'f4v',
      '3gpp',
      'm2v',
      'sub',
      'swf',
      'rmvb',
      'mp2',
      'wax',
      'smil',
    ]) {
      final url = 'https://cdn.example/live.$ext';
      store.map.clear();
      final detail = _detail().copyWith(
        description: 'see $url and live.$ext end',
        episodes: [
          Episode(
            id: const EntityId('e1'),
            title: 'Episode 1',
            number: 1,
            url: WebUrl(url),
          ),
        ],
      );
      await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
      final snap = await read();
      expect(snap!.detail.episodes.single.url, '', reason: ext);
      expect(snap.detail.description, isNot(contains('live.$ext')),
          reason: ext);
      expect(snap.detail.description, contains('end'), reason: ext);
    }
  });

  test('re-review7: intl age-floor genres classify, innocent write',
      () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      'USK ab 18',
      'FSK ab 18',
      'USK/FSK ab 18',
      'ab 18 Jahren',
      '18歳未満禁止',
      '18歳未満お断り',
      '청소년 관람불가',
      '19세 이상',
      '18세 이상',
      '18歲以上',
      '19歲以上',
      '18岁以上',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      'USK ab 12',
      'FSK ab 16',
      '12歳未満禁止',
      '12세 이상',
      '15세 이상',
      '12歲以上',
      '청소년 관람가',
      'Action',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });

  test('re-review7: Authorization equals generic scheme, Proxy strip',
      () async {
    const prose = [
      'Authorization=Bearer sekret',
      'Authorization = Bearer sekret',
      'Authorization=Token sekret',
      'Authorization => CustomScheme sekret',
      'Authorization=>ApiKey sekret',
      'Proxy-Authorization=Basic sekret',
      'Proxy-Authorization = Token sekret',
      'Proxy-Authorization=>Bearer sekret',
      'authorization=token sekret',
      '"Authorization"=Bearer sekret',
      'Authorization=Digest username="u", response="sekret"',
      'Proxy-Authorization=Digest response=sekret',
    ];
    for (final line in prose) {
      store.map.clear();
      final detail = _detail().copyWith(
        description: 'Episode: 1 $line tail',
      );
      await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
      expect(store.map.values.single.contains('sekret'), isFalse,
          reason: line);
      final snap = await read();
      expect(snap!.detail.description, contains('tail'), reason: line);
    }
    // Nested equals-scheme values drop their parameter; innocent
    // neighbours and narrative authorization stand.
    store.map.clear();
    final nested = _detail().copyWith(
      description: 'Authorization is required tail',
      episodes: const [
        Episode(
          id: EntityId('e1'),
          title: 'Episode 1',
          number: 1,
          url: WebUrl('https://src.example/watch/1'
              '?next=Proxy-Authorization%3DBearer%20sekret&page=2'),
        ),
        Episode(
          id: EntityId('e2'),
          title: 'Episode 2',
          number: 2,
          url: WebUrl('https://src.example/watch/2'
              '?authorization=Bearer%20sekret&page=2'),
        ),
      ],
    );
    await cache.write(detail: nested, category: 'sub', selectedSeason: 1);
    expect(store.map.values.single.contains('sekret'), isFalse);
    final nestedSnap = await read();
    expect(nestedSnap!.detail.description,
        contains('Authorization is required'));
    expect(nestedSnap.detail.episodes[0].url,
        'https://src.example/watch/1?page=2');
    expect(nestedSnap.detail.episodes[1].url,
        'https://src.example/watch/2?page=2');
  });

  test('re-review7: nested bracket prose equals/colon/JSON/fragment',
      () async {
    const prose = [
      'token[foo][bar]=sekret',
      'token[foo][bar] = sekret',
      'token[foo][bar]="sekret"',
      '"token[foo][bar]"="sekret"',
      'token[foo][bar]: sekret',
      '"token[foo][bar]": "sekret"',
      '{"token[foo][bar]":"sekret"}',
      '#token[foo][bar]=sekret',
      ';token[foo][bar]=sekret',
      'data[token][foo]=sekret',
      'data[token][foo]: sekret',
      '"data[foo][token]": "sekret"',
      'password[foo][bar][baz]=sekret',
    ];
    for (final line in prose) {
      store.map.clear();
      final detail = _detail().copyWith(
        description: 'Episode: 1 $line tail',
      );
      await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
      expect(store.map.values.single.contains('sekret'), isFalse,
          reason: line);
      final snap = await read();
      expect(snap!.detail.description, contains('tail'), reason: line);
    }
    // Query and fragment spellings drop; innocent nested brackets
    // stand in prose and in the address.
    store.map.clear();
    final detail = _detail().copyWith(
      description: 'page[foo][bar]=2 and page[foo][bar]: 2 tail',
      episodes: const [
        Episode(
          id: EntityId('e1'),
          title: 'Episode 1',
          number: 1,
          url: WebUrl('https://src.example/watch/1'
              '?token[foo][bar]=sekret&page=2'),
        ),
        Episode(
          id: EntityId('e2'),
          title: 'Episode 2',
          number: 2,
          url: WebUrl('https://src.example/watch/2'
              '?page[foo][bar]=2#token[foo][bar]=sekret'),
        ),
      ],
    );
    await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
    expect(store.map.values.single.contains('sekret'), isFalse);
    final snap = await read();
    expect(snap!.detail.description, contains('page[foo][bar]=2'));
    expect(snap.detail.episodes[0].url,
        'https://src.example/watch/1?page=2');
    expect(snap.detail.episodes[1].url, contains('page'));
  });

  test('re-review8: quoted bracket segment + bracket vocab prose/query',
      () async {
    const prose = [
      "data['token']: sekret",
      'data["token"]: sekret',
      "data['token'] = sekret",
      'data["token"]="sekret"',
      '"data[\'token\']": "sekret"',
      "data['token']=sekret",
      'data["token"]=sekret',
      'data[auth]: sekret',
      'data[oauth]: sekret',
      'data[key]: sekret',
      'data[pass] = sekret',
      'data[private]: sekret',
      "data['auth']: sekret",
      'data["key"]: sekret',
      'auth[foo]: sekret',
      'key[foo]: sekret',
    ];
    for (final line in prose) {
      store.map.clear();
      final detail = _detail().copyWith(
        description: 'Episode: 1 $line tail',
      );
      await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
      expect(store.map.values.single.contains('sekret'), isFalse,
          reason: line);
      final snap = await read();
      expect(snap!.detail.description, contains('tail'), reason: line);
    }
    const names = [
      "data['token']",
      'data["token"]',
      'data[auth]',
      'data[oauth]',
      'data[key]',
      'data[pass]',
      'data[private]',
      "data['auth']",
    ];
    for (final name in names) {
      store.map.clear();
      final detail = _detail().copyWith(
        description: 'see $name=sekret and page=2 end',
        episodes: [
          Episode(
            id: const EntityId('e1'),
            title: 'Episode 1',
            number: 1,
            url: WebUrl('https://src.example/watch/1?$name=sekret&page=2'),
          ),
        ],
      );
      await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
      expect(store.map.values.single.contains('sekret'), isFalse,
          reason: name);
      final snap = await read();
      expect(snap!.detail.episodes.single.url,
          'https://src.example/watch/1?page=2',
          reason: name);
      expect(snap.detail.description, contains('page=2'), reason: name);
    }
    // A quoted bracket credential nested in a value drops its
    // parameter; innocent quoted brackets stand in prose and query.
    store.map.clear();
    final detail = _detail().copyWith(
      description: "page['foo']: 2 and page['foo']=2 tail",
      episodes: const [
        Episode(
          id: EntityId('e1'),
          title: 'Episode 1',
          number: 1,
          url: WebUrl('https://src.example/watch/1'
              '?next=data%5B%27token%27%5D%3Dsekret&page=2'),
        ),
        Episode(
          id: EntityId('e2'),
          title: 'Episode 2',
          number: 2,
          url: WebUrl('https://src.example/watch/2?page[\'foo\']=2'),
        ),
      ],
    );
    await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
    expect(store.map.values.single.contains('sekret'), isFalse);
    final snap = await read();
    expect(snap!.detail.description, contains("page['foo']: 2"));
    expect(snap.detail.episodes[0].url,
        'https://src.example/watch/1?page=2');
    expect(snap.detail.episodes[1].url, contains('page'));
  });

  test('re-review8: under-age genre prohibitions, ab18 innocent compounds',
      () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      '18岁以下禁止',
      '未满18岁禁止',
      '未滿18歲',
      '19岁未满',
      '18세 미만 관람불가',
      '19세 미만 금지',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      'Grab18',
      'Lab18',
      'ab180',
      '未满12岁禁止',
      '12세 미만 관람불가',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });


  test('re-review9: compound bracket segment prose colon + query', () async {
    const segments = [
      'oauth_token',
      'session_token',
      'bearer_token',
      'api_token',
      'sessionToken',
      'oauthToken',
      'x-api-key',
    ];
    for (final segment in segments) {
      store.map.clear();
      final detail = _detail().copyWith(
        description: 'Episode: 1 data[$segment]: sekret '
            '$segment: sekret tail',
        episodes: [
          Episode(
            id: const EntityId('e1'),
            title: 'Episode 1',
            number: 1,
            url: WebUrl(
                'https://src.example/watch/1?data[$segment]=sekret&page=2'),
          ),
        ],
      );
      await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
      expect(store.map.values.single.contains('sekret'), isFalse,
          reason: segment);
      final snap = await read();
      expect(snap!.detail.description, contains('tail'), reason: segment);
      expect(snap.detail.episodes.single.url,
          'https://src.example/watch/1?page=2',
          reason: segment);
    }
  });

  test('re-review9: bracket space/backtick/curly/JSON-escape prose+query',
      () async {
    const prose = [
      'data[ token ]: sekret',
      'data[`token`]: sekret',
      'data[“token”]: sekret',
      'data[‘token’]: sekret',
      r'data[\"token\"]: sekret',
      r'data[\u0074oken]: sekret',
      r'\"data[token]\": \"sekret\"',
      'data[ oauth_token ]: sekret',
      'data[ token ]=sekret',
      'data[`token`]=sekret',
      'data[“token”]=sekret',
      r'data[\"token\"]=sekret',
      r'data[\u0074oken]=sekret',
    ];
    for (final line in prose) {
      store.map.clear();
      final detail = _detail().copyWith(
        description: 'Episode: 1 $line tail',
      );
      await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
      expect(store.map.values.single.contains('sekret'), isFalse,
          reason: line);
      final snap = await read();
      expect(snap!.detail.description, contains('tail'), reason: line);
    }
    const names = [
      'data[ token ]',
      'data[`token`]',
      'data[“token”]',
      'data[‘token’]',
      r'data[\"token\"]',
      r'data[\u0074oken]',
      'data[ oauth_token ]',
    ];
    for (final name in names) {
      store.map.clear();
      final detail = _detail().copyWith(
        episodes: [
          Episode(
            id: const EntityId('e1'),
            title: 'Episode 1',
            number: 1,
            url: WebUrl('https://src.example/watch/1?$name=sekret&page=2'),
          ),
        ],
      );
      await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
      expect(store.map.values.single.contains('sekret'), isFalse,
          reason: name);
      final snap = await read();
      expect(snap!.detail.episodes.single.url,
          'https://src.example/watch/1?page=2',
          reason: name);
    }
    // Innocent spaced/quoted brackets stand in prose and query; a
    // spaced bracket credential nested in a value drops its pair.
    store.map.clear();
    final detail = _detail().copyWith(
      description: 'page[ foo ]: 2 and page[`foo`]: 2 tail',
      episodes: const [
        Episode(
          id: EntityId('e1'),
          title: 'Episode 1',
          number: 1,
          url: WebUrl('https://src.example/watch/1'
              '?next=data%5B%20token%20%5D%3Asekret&page=2'),
        ),
        Episode(
          id: EntityId('e2'),
          title: 'Episode 2',
          number: 2,
          url: WebUrl('https://src.example/watch/2?page[ foo ]=2'),
        ),
      ],
    );
    await cache.write(detail: detail, category: 'sub', selectedSeason: 1);
    expect(store.map.values.single.contains('sekret'), isFalse);
    final snap = await read();
    expect(snap!.detail.description, contains('page[ foo ]: 2'));
    expect(snap.detail.episodes[0].url,
        'https://src.example/watch/1?page=2');
    expect(snap.detail.episodes[1].url, contains('page'));
  });

  test('re-review9: under-age genre zh/ko prohibitions generalized',
      () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      '19歲以下禁止',
      '18岁以下不得观看',
      '18歲以下不得觀看',
      '未成年人不得观看',
      '미성년자 관람불가',
      '미성년자 관람금지',
      '미성년자 금지',
      '19세 미만 이용불가',
      '18세 미만 이용불가',
      '청소년 시청불가',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      '12岁以下禁止',
      '12歲以下禁止',
      '12세 미만 이용불가',
      '미성년자 관람가',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });


  test('re-review16: floor guard same clause only, standalone 청불 등급',
      () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      // Explicit 청불 in a separate clause is not excused by a
      // lower floor elsewhere in the string.
      '12세 미만 시청불가, 별도로 청불 등급',
      '15세 이하 시청불가, 별도로 청불입니다',
      '12세 미만 시청불가와 달리 청불 등급입니다',
      '열두 살 미만 시청불가, 달리 청불 등급',
      '12세 미만 시청불가. 청불',
      '12세 미만 시청불가, 청불',
      // Standalone 청불 등급 is adult on its own, floor or not.
      '12세 미만, 청불 등급',
      '15세 이하 어린이, 청불 등급으로 확인하세요',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      // Long innocent floor sentences still stand.
      '12세 미만 어린이 여러분께서는 이 작품을 시청불가 등급으로 확인하세요',
      '15세 이하 어린이 여러분께서는 이 작품을 시청불가 등급으로 확인하세요',
      '열두 살 미만 어린이 여러분께서는 이 작품의 시청불가 등급을 확인하세요',
      // Separator before the floor subject does not break the guard.
      '별도로 12세 미만 시청불가',
      // Negated standalone rating stands innocent.
      '청불 등급이 아닙니다',
      '청불 등급은 아닙니다',
      '청불 등급 아님',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });

  test('re-review17: clause separators, 아니 stem, whole-before floor',
      () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      // Every clause-separator punctuation — the same complete set
      // the subject-ban construction allows — puts explicit 청불
      // in a separate clause the lower floor cannot excuse.
      '12세 미만 시청불가-청불',
      '12세 미만 시청불가—청불',
      '12세 미만 시청불가–청불',
      '12세 미만 시청불가~청불',
      '12세 미만 시청불가、청불',
      '12세 미만 시청불가•청불',
      '12세 미만 시청불가※청불',
      '12세 미만 시청불가▶청불',
      '12세 미만 시청불가「청불」',
      '12세 미만 시청불가『청불』',
      '12세 미만 시청불가…청불',
      '15세 이하 시청불가_청불',
      '15세 이하 시청불가»청불',
      '15세 이하 시청불가*청불',
      // A negated 청불 does not excuse a later explicit label.
      '청불 아니에요, 청불 등급',
      // Separator after a long floor sentence still separates.
      '12세 미만 어린이 여러분께서는 이 작품을 가족과 함께 안전하게 '
          '시청할 수 있도록 보호자와 충분히 상의하시고 학교 선생님과도 '
          '이야기를 나눈 뒤 등급 안내를 꼼꼼히 확인한 뒤에 시청불가-청불',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      // 아니 stem: every ending stands innocent, particle or bare.
      '청불 아니에요',
      '청불 아니랍니다',
      '청불이 아니에요',
      '청불은 아니랍니다',
      '청불도 아니에요',
      // 등급 negated, with 도 or its own particle.
      '청불 등급 아니에요',
      '청불 등급 아니랍니다',
      '청불 등급도 아닙니다',
      '청불 등급도 아니에요',
      // Particle on 청불 and 등급이 negated.
      '청불은 등급이 아닙니다',
      '청불이 등급이 아닙니다',
      '청불은 등급이 아니에요',
      '청불이 등급이 아니랍니다',
      // Negated ban with 아니 stem stands innocent too.
      '청소년 시청불가 아니에요',
      '미성년자 시청금지 아니랍니다',
      '청소년 관람불가 등급이 아니에요',
      // Floor searched in the whole text before 청불: the floor
      // sits more than 64 compact chars before it and still
      // excuses its own long innocent sentence.
      '12세 미만 어린이 여러분께서는 이 작품을 가족과 함께 안전하게 '
          '시청할 수 있도록 보호자와 충분히 상의하시고 학교 선생님과도 '
          '이야기를 나눈 뒤 등급 안내를 꼼꼼히 확인한 뒤에 시청불가 '
          '등급으로 확인하세요',
      '15세 이하 어린이 여러분께서는 이 작품을 가족과 함께 안전하게 '
          '시청할 수 있도록 보호자와 충분히 상의하시고 학교 선생님과도 '
          '이야기를 나눈 뒤 등급 안내를 꼼꼼히 확인한 뒤에 시청불가 '
          '등급으로 확인하세요',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });

  test('re-review18: ko double negation, separators, 조차/으로는', () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      // Double negation affirms the adult label / minor ban.
      '청불이 아니지 않습니다',
      '청불 아니지 않아요',
      '청불이 아니라고 할 수 없습니다',
      '청불 아니라고 할 수 없어요',
      '청불 등급이 아니지 않습니다',
      '미성년자 시청불가가 아니지 않습니다',
      '청소년 시청금지 아니라고 할 수 없습니다',
      // Separator adverbs put explicit 청불 in its own clause the
      // lower floor cannot excuse (bare 청불, no 등급 label).
      '12세 미만 시청불가와 별개로 청불',
      '15세 이하 시청불가와 상관없이 청불',
      '12세 미만 시청불가와 관계없이 청불',
      '12세 미만 시청불가와 무관하게 청불',
      '12세 미만 시청불가와 무관히 청불',
      '청불이 아닌 것은 아닙니다',
      '미성년자 시청을 금지하지 않지 않습니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      // Single negation with 아닌 작품 / 조차 / 등급으로는 stands.
      '청불이 아닌 작품',
      '청불 아닌 작품',
      '청소년 시청불가가 아닌 작품',
      '청불조차 아니에요',
      '청불 조차 아닙니다',
      '청불 등급으로는 아닙니다',
      '청불 등급으로는 아니에요',
      '청소년 시청불가조차 아니에요',
      '미성년자 시청금지 등급으로는 아닙니다',
      '청불 등급으로서는 아닙니다',
      '청불마저 아니에요',
      // Double negation of a lower floor affirms only that floor.
      '12세 미만 시청불가가 아니지 않습니다',
      // Can-say-not is a single negation, not a double one.
      '청불이 아니라고 할 수 있습니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });

  test('re-review19: ko free-verb cannot-say, 않는 것은 아닙니다, separators',
      () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      // Free bounded verb between 아니라고 and 수(는|도)없 affirms.
      '청불이 아니라고 주장할 수 없습니다',
      '청불이 아니라고 보장할 수는 없습니다',
      '청불 아니라고 확신할 수 없어요',
      '청불이 아니라고 장담할 수도 없습니다',
      '청불이 아니라고 여길 수 없습니다',
      '미성년자 시청금지가 아니라고 단언할 수 없습니다',
      '청소년 시청불가가 아니라고 말할 수는 없습니다',
      // 하지 않는 것은 아닙니다 affirms the ban verb.
      '미성년자 시청을 금지하지 않는 것은 아닙니다',
      '청소년 관람을 금지하지 않는 건 아니에요',
      '미성년자 시청을 금지하지 않은 것은 아닙니다',
      '청불 등급으로 분류하지 않는 것은 아닙니다',
      '미성년자 시청을 금지하지 않는다고 할 수 없습니다',
      // 무관한/독립적/개별적 separators: explicit 청불 in its own
      // clause the lower floor cannot excuse.
      '12세 미만 시청불가와 무관한 청불',
      '12세 미만 시청불가와 독립적으로 청불',
      '15세 이하 시청불가와 개별적으로 청불',
      '12세 미만 시청불가와 독립적인 청불',
      '12세 미만 시청불가와 개별적인 청불',
      '12세 미만 시청불가와 독립적으로 시청불가',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      // Can-claim-not is a single negation, untouched.
      '청불이 아니라고 주장할 수 있습니다',
      '청불 등급이 아니라고 할 수 있습니다',
      // Affirming a lower floor / an allowing stays innocent.
      '12세 미만 시청불가가 아니라고 주장할 수 없습니다',
      '12세 미만 시청을 금지하지 않는 것은 아닙니다',
      '미성년자 시청을 허용하지 않는 것은 아닙니다',
      '미성년자 시청을 금지하지 않는 작품',
      // Separator adverbs before the floor clause excuse nothing
      // and condemn nothing; 무관한 with no second label stands.
      '독립적으로 12세 미만 시청불가',
      '개별적으로 12세 미만 시청불가',
      '12세 미만은 독립적으로 시청불가',
      '12세 미만은 개별적으로 시청불가',
      '12세 미만 시청불가와 무관한 작품',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });

  test('re-review20: ko 않았던 것은 아닙니다, 수 없는 것은 아닙니다, separators',
      () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      // 하지 않았던 것은 아닙니다 affirms the ban verb, like
      // 하지 않는 것은 아닙니다.
      '미성년자 시청을 금지하지 않았던 것은 아닙니다',
      '청소년 관람을 금지하지 않았던 건 아니에요',
      '미성년자 시청을 금지하지 않았던 게 아닙니다',
      '청불 등급으로 분류하지 않았던 것은 아닙니다',
      // 독립된/개별된/독립한/개별한 separators: explicit 청불 in
      // its own clause the lower floor cannot excuse.
      '12세 미만 시청불가와 독립된 청불',
      '15세 이하 시청불가와 개별된 청불',
      '12세 미만 시청불가와 독립한 청불',
      '15세 이하 시청불가와 개별한 청불',
      '12세 미만 시청불가 독립된 청불',
      '12세 미만 시청불가와 개별한 시청불가',
      // A bare cannot stays a cannot.
      '청소년은 시청할 수 없습니다',
      '청불이 아니라고 할 수 없습니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      // 수 없는 것은 아닙니다 negates the cannot: the can stands.
      '청소년은 시청할 수 없는 것은 아닙니다',
      '미성년자는 관람할 수 없는 건 아니에요',
      '청소년은 시청할 수 없었던 것은 아닙니다',
      // Can-say-not through a negated cannot is a single negation.
      '청불이 아니라고 할 수 없는 것은 아닙니다',
      // Affirming a lower floor / an allowing stays innocent, and
      // a single past negated verb condemns nothing.
      '12세 미만 시청을 금지하지 않았던 것은 아닙니다',
      '미성년자 시청을 허용하지 않았던 것은 아닙니다',
      '미성년자 시청을 금지하지 않았던 작품',
      // Separator adnominals before the floor clause excuse
      // nothing and condemn nothing; with no second label the
      // floor clause stands.
      '독립된 12세 미만 시청불가',
      '개별한 12세 미만 시청불가',
      '12세 미만은 독립된 시청불가',
      '12세 미만은 개별한 시청불가',
      '12세 미만 시청불가와 독립된 작품',
      '12세 미만 시청불가와 개별된 작품',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });

  test('re-review22: ko intensifier stacked, separators, 인 것은 innocent',
      () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      // Each further intensifier between 것은 and 아닙니다 still
      // affirms the negated ban verb / the 아닌 label.
      '미성년자 시청을 금지하지 않는 것은 절대 아닙니다',
      '청소년 관람을 금지하지 않았던 것은 당연히 아닙니다',
      '청불 등급으로 분류하지 않는 것은 분명히 아닙니다',
      '미성년자 시청을 금지하지 않는 건 확실히 아니에요',
      '청불이 아닌 것은 결단코 아닙니다',
      // Stacked intensifiers in the same slot judge alike.
      '미성년자 시청을 금지하지 않는 것은 결코 절대로 아닙니다',
      '청소년 관람을 금지하지 않는 것은 절대 당연히 분명히 아닙니다',
      '청불이 아닌 것은 확실히 결단코 물론 아닙니다',
      // Further adnominal separators / 에서부터 directly on the
      // label put the explicit 청불 in its own clause.
      '12세 미만 시청불가와 추가의 청불',
      '15세 이하 시청불가와 신규의 청불',
      '12세 미만 시청불가와 상이한 청불',
      '12세 미만 시청불가와 한가지의 청불',
      '12세 미만 시청불가에서부터 청불',
      '12세 미만 시청불가에서부터의 청불',
      // 인 것은 through a double negation still affirms the ban:
      // the innocent 인 것은 fold must not claim these first.
      '미성년자 시청이 금지인 것은 아니라고 할 수 없습니다',
      '미성년자 시청이 금지인 것은 아니지 않습니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      // Intensifier (also stacked) in the negated-cannot form
      // still affirms the can; can-say-not through it is a
      // single negation.
      '청소년은 시청할 수 없는 것은 절대 아닙니다',
      '미성년자는 관람할 수 없는 것은 당연히 분명히 아닙니다',
      '청불이 아니라고 할 수 없는 것은 확실히 결단코 아닙니다',
      // Affirming a lower floor / an allowing, and the innocent
      // 된/한 것은 form, stay innocent through the intensifiers.
      '12세 미만 시청을 금지하지 않는 것은 절대 아닙니다',
      '미성년자 시청을 허용하지 않는 것은 당연히 아닙니다',
      '미성년자 시청이 금지된 것은 분명히 아닙니다',
      '청소년 관람이 불가한 것은 확실히 결단코 아닙니다',
      // LOW: 인 것은 결코 아닙니다 negates the ban/label itself
      // and stands innocent, bare and through the intensifier.
      '미성년자 시청이 금지인 것은 결코 아닙니다',
      '청소년 관람이 불가인 것은 결코 아닙니다',
      '청불인 것은 결코 아닙니다',
      '청불 등급인 것은 결코 아닙니다',
      '미성년자 시청불가인 것은 결코 아닙니다',
      '미성년자 시청이 금지인 것은 아닙니다',
      '청불인 건 결코 아니에요',
      // Guard: the same separator before the floor ban itself
      // belongs to the floor clause and condemns nothing.
      '12세 미만은 추가의 시청불가',
      '12세 미만은 신규의 시청불가',
      '12세 미만은 상이한 시청불가',
      '12세 미만은 한가지의 시청불가',
      '12세 미만에서부터 시청불가',
      '12세 미만에서부터의 시청불가',
      '추가의 12세 미만 시청불가',
      '12세 미만 시청불가와 추가의 작품',
      '12세 미만 시청불가와 상이한 작품',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });

  test('re-review23: ko 아닌 것 또한/아님 fold, 된/한 것 또한 innocent',
      () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      // 아닌 것 double negation affirms through the 또한 particle,
      // the bare 아님 tail, and stacked intensifiers alike.
      '청불이 아닌 것은 절대로 결코 아님',
      '청불이 아닌 것 또한 결코 아닙니다',
      '청불이 아닌 것은 아님',
      '청불이 아닌 것 또한 아님',
      '청불이 아닌 건 또한 결코 아님',
      '청불이 아닌 게 또한 아니에요',
      '청불 등급이 아닌 것은 아님',
      '미성년자 시청불가가 아닌 것은 아님',
      '청소년 시청금지가 아닌 것 또한 결코 아님',
      '미성년자 시청이 금지된 것이 아닌 것은 아님',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      // 인 것 / 된/한 것 single negation stands innocent through
      // the same 또한 particle, intensifier and 아님 tail.
      '청불인 것 또한 결코 아닙니다',
      '청불인 것은 아님',
      '미성년자 시청이 금지된 것 또한 결코 아닙니다',
      '청소년 관람이 불가한 것 또한 아닙니다',
      '미성년자 시청이 금지된 것은 아님',
      '청소년 관람이 불가한 게 또한 결코 아님',
      // Affirming a lower floor only, and negating a cannot,
      // stay innocent through the same forms.
      '12세 미만 시청불가가 아닌 것은 아님',
      '12세 미만 시청불가가 아닌 것 또한 결코 아닙니다',
      '청소년은 시청할 수 없는 것 또한 결코 아닙니다',
      '청불이 아닌 작품',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });

  test('re-review24: ko 전혀/절대적으로, 역시, tanda baca slot 것 또한',
      () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      // 전혀 / 절대적으로 between 것은 and 아닙니다 affirm the
      // negated label / ban verb like the earlier intensifiers,
      // stacked alike.
      '청불이 아닌 것은 전혀 아닙니다',
      '청불이 아닌 것은 절대적으로 아닙니다',
      '미성년자 시청을 금지하지 않는 것은 전혀 아닙니다',
      '청소년 관람을 금지하지 않았던 것은 절대적으로 아닙니다',
      '청불이 아닌 것은 전혀 결코 아닙니다',
      '청불이 아닌 것은 절대적으로 결단코 아닙니다',
      // The 역시 particle carries the same slot as 또한.
      '청불이 아닌 것 역시 아닙니다',
      '청불이 아닌 것 역시 결코 아닙니다',
      '미성년자 시청을 금지하지 않는 것 역시 전혀 아닙니다',
      '청불이 아닌 건 역시 아님',
      // Punctuation inside the 것 또한 intensifier slot does
      // not strand the double negation.
      '청불이 아닌 것, 또한 결코 아닙니다',
      '청불이 아닌 것 또한, 결코 아닙니다',
      '청불이 아닌 것 또한: 전혀 아닙니다',
      '청불이 아닌 것, 또한 아닙니다',
      '청불이 아닌 것 또한 — 절대적으로 아닙니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      // Negating a cannot / can-say-not through the new
      // intensifiers stays innocent.
      '청소년은 시청할 수 없는 것은 전혀 아닙니다',
      '청불이 아니라고 할 수 없는 것은 절대적으로 아닙니다',
      '청소년은 시청할 수 없는 것 역시 아닙니다',
      // Affirming a lower floor / an allowing stays innocent.
      '12세 미만 시청을 금지하지 않는 것은 전혀 아닙니다',
      '미성년자 시청을 허용하지 않는 것은 절대적으로 아닙니다',
      '12세 미만 시청불가가 아닌 것, 또한 결코 아닙니다',
      // 인 것 / 된·한 것 single negation stands innocent
      // through 역시, the new intensifiers and punctuation.
      '미성년자 시청이 금지된 것 역시 결코 아닙니다',
      '청불인 것 역시 아닙니다',
      '청불인 것 또한 전혀 아닙니다',
      '청소년 관람이 불가한 것, 또한 결코 아닙니다',
      '미성년자 시청이 금지된 것 또한, 결코 아닙니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });

  test(
      're-review25: ko 조차/마저/까지 slot, 단연코/도무지/추호도/조금도, '
      '것 또한 아니지 않습니다, negated allowing', () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      // 조차/마저/까지 (also 조차도/마저도/까지도) carry the 것
      // slot like 또한/역시: the double negation still affirms.
      '청불이 아닌 것조차 결코 아닙니다',
      '청불이 아닌 것마저 결코 아닙니다',
      '청불이 아닌 것까지 결코 아닙니다',
      '청불이 아닌 것조차도 전혀 아닙니다',
      '청불이 아닌 것마저도 아닙니다',
      '청불이 아닌 것까지도 결코 아님',
      '청불이 아닌 것, 조차 결코 아닙니다',
      '미성년자 시청을 금지하지 않는 것조차 결코 아닙니다',
      // 단연코/도무지/추호도/조금도 in the intensifier slot,
      // stacked with the older intensifiers and slot punctuation
      // alike, affirm the same way.
      '청불이 아닌 것은 단연코 아닙니다',
      '청불이 아닌 것은 도무지 아닙니다',
      '청불이 아닌 것은 추호도 아닙니다',
      '청불이 아닌 것은 조금도 아닙니다',
      '청불이 아닌 것 또한 단연코 아닙니다',
      '청불이 아닌 것은 결코 단연코 아닙니다',
      '청불이 아닌 것은 단연코 전혀 아닙니다',
      '미성년자 시청을 금지하지 않는 것은 도무지 아닙니다',
      '청불이 아닌 것 또한, 조금도 아닙니다',
      // 것 또한 아니지 않습니다 affirms the nominal before it:
      // a cannot, an 인 것 ban and a non-allowing 것 stay adult.
      '청소년은 시청할 수 없는 것 또한 아니지 않습니다',
      '청소년은 시청할 수 없는 것은 아니지 않습니다',
      '청소년은 시청할 수 없는 것조차 아니지 않습니다',
      '청소년은 시청할 수 없는 것 또한 전혀 아니지 않습니다',
      '미성년자 시청이 금지인 것은 아니지 않습니다',
      '청불인 것은 아니지 않습니다',
      '미성년자 시청이 금지된 것 또한 아니지 않습니다',
      '미성년자 시청을 허용하지 않는 것 또한 아니지 않습니다',
      // Negating an allowing nominal (허용된/허용되는/가능한/
      // 관람가인 것) is a ban, through every particle,
      // intensifier, punctuation and ending in the slot.
      '미성년자 시청이 허용된 것 또한 전혀 아닙니다',
      '미성년자 시청이 허용된 것은 아닙니다',
      '청소년 관람이 가능한 것 또한 전혀 아닙니다',
      '미성년자 관람가인 것 또한 전혀 아닙니다',
      '미성년자 시청이 허용된 것조차 결코 아닙니다',
      '미성년자 시청이 허용되는 것은 단연코 아닙니다',
      '청소년 관람이 가능한 건 아닙니다',
      '미성년자 관람가인 게 또한 아니에요',
      '미성년자 시청이 허용된 것, 또한 결코 아닙니다',
      '미성년자 시청이 허용된 것은 아니랍니다',
      '미성년자 시청이 허용된 것 또한 아닙니다만',
      '미성년자 시청이 허용된 것이 아닌 작품',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      // The same 조차/마저/까지 slot on a single negation of the
      // ban/label stands innocent, as do negating a cannot and
      // affirming a lower floor through it.
      '미성년자 시청이 금지된 것조차 결코 아닙니다',
      '미성년자 시청이 금지된 것마저 결코 아닙니다',
      '청불인 것조차 결코 아닙니다',
      '청불인 것까지도 아닙니다',
      '청소년 관람이 불가한 것마저도 결코 아님',
      '청소년은 시청할 수 없는 것조차 결코 아닙니다',
      '12세 미만 시청불가가 아닌 것조차 결코 아닙니다',
      // The new intensifiers on the innocent forms judge alike.
      '미성년자 시청이 금지된 것은 단연코 아닙니다',
      '청불인 것은 도무지 아닙니다',
      '청소년 관람이 불가한 것은 추호도 아닙니다',
      '청소년은 시청할 수 없는 것은 조금도 아닙니다',
      '12세 미만 시청불가가 아닌 것은 단연코 아닙니다',
      '미성년자 시청을 허용하지 않는 것은 도무지 아닙니다',
      // 것 또한 아니지 않습니다 affirming a non-ban / an
      // allowing nominal stays innocent.
      '청불이 아닌 것 또한 전혀 아니지 않습니다',
      '미성년자 시청을 금지하지 않는 것 또한 아니지 않습니다',
      '청불이 아닌 것은 아니지 않습니다',
      '미성년자 시청이 허용된 것 또한 아니지 않습니다',
      '청소년 관람이 가능한 것 또한 아니지 않습니다',
      // Affirming an allowing, and the double negation of an
      // allowing nominal, stay innocent; a lower floor's negated
      // allowing excuses only its own floor.
      '미성년자 시청을 허용하지 않는 것은 아닙니다',
      '미성년자 시청이 허용된 것이 아닌 것 아닙니다',
      '청소년 관람이 가능한 것이 아닌 것 아닙니다',
      '미성년자 관람가인 것이 아닌 것 아닙니다',
      '미성년자 시청이 허용된 작품',
      '미성년자 관람가',
      '12세 미만 시청이 허용된 것은 아닙니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });


  test(
      're-review26: ko partikel bertumpuk 것, cermin 아닌 작품, '
      'slot nominal 작품', () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      // 1. 조차/마저/까지/또한/역시 bertumpuk 은/는/도/만 dan 만은
      // membawa slot 것/건: negasi ganda tetap affirm adult.
      '청불이 아닌 것조차는 결코 아닙니다',
      '청불이 아닌 것마저는 결코 아닙니다',
      '청불이 아닌 것까지는 아닙니다',
      '청불이 아닌 것역시도 아닙니다',
      '청불이 아닌 것또한도 아닙니다',
      '청불이 아닌 것역시는 아닙니다',
      '청불이 아닌 것또한은 아닙니다',
      '청불이 아닌 것만은 아닙니다',
      '청불이 아닌 건조차는 아닙니다',
      '청불이 아닌 건마저는 아닙니다',
      '청불이 아닌 것조차만 아닙니다',
      '청불이 아닌 것마저만 아닙니다',
      '청불이 아닌 것까지만 아닙니다',
      '청불이 아닌 것또한만 아닙니다',
      '청불이 아닌 것역시만 아닙니다',
      '청불이 아닌 것, 조차는 결코 아닙니다',
      '청불이 아닌 것조차는, 결코 단연코 아닙니다',
      '청불이 아닌 것마저는 도무지 아닙니다',
      '청불이 아닌 것만은 조금도 아닙니다',
      '청불이 아닌 것조차는 아니에요',
      '청불이 아닌 것마저는 아님',
      '미성년자 시청이 허용된 것조차는 아닙니다',
      '미성년자 시청이 허용된 것만은 아닙니다',
      '미성년자 시청이 허용된 건조차는 아닙니다',
      '미성년자 시청을 허용하지 않는 것조차는 입니다',
      '미성년자 시청을 금지하지 않는 것마저는 아닙니다',
      '청소년은 시청할 수 없는 것조차는 아니지 않습니다',
      '미성년자 시청이 금지된 것만은 아니지 않습니다',
      '미성년자 시청을 허용하지 않는 것또한도 아니지 않습니다',
      '청불인 건조차는 아니지 않습니다',
      // 2. Cermin allowing …것이 아닌 작품 tetap adult, dan
      // negasi ganda atas cermin ban affirm ban.
      '미성년자 시청이 허용된 것이 아닌 작품',
      '청소년 관람이 가능한 것이 아닌 작품',
      '미성년자 관람가인 것이 아닌 작품',
      '미성년자 시청이 허용되는 것이 아닌 작품',
      '미성년자 시청이 허용된 게 아닌 작품',
      '미성년자 시청이 허용된 작품이 아닌 작품',
      '미성년자 시청이 허용된 작품이 아닌 것',
      '미성년자 시청이 금지된 것이 아닌 작품이 아닙니다',
      '청불인 것이 아닌 작품이 아닙니다',
      '청소년은 시청할 수 없는 것이 아닌 작품이 아닙니다',
      '미성년자 시청이 금지된 것이 아닌 것 아닙니다',
      '청불이 아닌 것이 아닌 작품',
      '미성년자 시청을 금지하지 않는 것이 아닌 작품',
      '미성년자 시청이 허용된 것조차는 아닌 작품',
      '미성년자 시청이 허용된 것이 결코 아닌 작품',
      // 3. 작품 di slot predikat nominal: negasi allowing dan
      // affirm non-allowing adalah ban.
      '미성년자 시청이 허용된 작품이 아닙니다',
      '청소년 관람이 가능한 작품이 아닙니다',
      '미성년자 관람가인 작품이 아닙니다',
      '미성년자 시청이 허용되는 작품이 아닙니다',
      '미성년자 시청을 허용하지 않는 작품입니다',
      '미성년자 시청이 허용된 작품조차는 아닙니다',
      '청소년 관람이 가능한 작품마저는 아닙니다',
      '미성년자 관람가인 작품만은 아닙니다',
      '미성년자 시청이 허용되는 작품또한도 아닙니다',
      '미성년자 시청을 허용하지 않는 작품조차는 입니다',
      '미성년자 시청을 허용하지 않는 작품만은 입니다',
      '미성년자 시청이 허용된 작품은 결코 단연코 아닙니다',
      '청소년 관람이 가능한 작품조차는 전혀 아닙니다',
      '미성년자 시청이 허용된 작품, 또한도 결코 아닙니다',
      '미성년자 시청이 허용된 작품또한도, 전혀 아닙니다',
      '미성년자 시청이 허용된 작품이 아니에요',
      '청소년 관람이 가능한 작품은 아님',
      '미성년자 관람가인 작품이 아니랍니다',
      '미성년자 시청이 금지된 작품이 아니지 않습니다',
      '청소년은 시청할 수 없는 작품이 아니지 않습니다',
      '청불인 작품또한도 아니지 않습니다',
      '미성년자 시청을 허용하지 않는 작품이 아니지 않습니다',
      '청불이 아닌 작품이 아닙니다',
      '청불이 아닌 작품조차는 아닙니다',
      '미성년자 시청을 금지하지 않는 작품이 아닙니다',
      '미성년자 시청이 허용된 작품\u200B이 아닙니다',
      '청소년 관람이 가능한\u00A0작품이 아닙니다',
      // Sekelas: adnominal verb/pasif dan ending 일/이라고 수 없습니다.
      '미성년자 시청이 금지되지 않은 것이 아닌 작품',
      '미성년자 시청이 금지되지 않은 작품이 아닙니다',
      '청소년이 시청할 수 있는 작품이 아닙니다',
      '청소년이 시청할 수 있는 것이 아닌 작품',
      '미성년자 시청을 허용하는 작품이 아닙니다',
      '미성년자 시청을 허용하는 것이 아닌 작품',
      '미성년자 시청이 허용된 작품일 수 없습니다',
      '미성년자 시청이 허용된 작품이라고 할 수 없습니다',
      '미성년자 시청이 금지된 것이 아닌 작품이라고 할 수 없습니다',
      '미성년자 시청이 금지된 것이 아닌 작품일 수 없습니다',
      '청불이 아닌 작품일 수 없습니다',
      '청불이 아닌 작품이라고 할 수 없습니다',
      '미성년자 시청이 허용되지 않은 작품이 아니라고 할 수 없습니다',
      '청소년은 시청할 수 없는 작품이 아니라고 할 수 없습니다',
      '미성년자 시청이 금지된 작품이 아니라고 할 수 없습니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      // 1. Slot bertumpuk yang sama pada negasi tunggal ban/label
      // tetap innocent.
      '미성년자 시청이 금지된 것조차는 아닙니다',
      '미성년자 시청이 금지된 것만은 아닙니다',
      '미성년자 시청이 금지된 건조차는 아닙니다',
      '청소년 관람이 불가한 것마저는 아닙니다',
      '청소년 관람이 불가한 것까지는 아닙니다',
      '청소년 관람이 불가한 것역시도 아닙니다',
      '청소년 관람이 불가한 것또한도 아닙니다',
      '청소년 관람이 불가한 것역시는 아닙니다',
      '청소년 관람이 불가한 것또한은 아닙니다',
      '청불인 것조차는 아닙니다',
      '청불인 것만은 아닙니다',
      '청소년은 시청할 수 없는 것조차는 아닙니다',
      '청소년은 시청할 수 없는 것만은 아닙니다',
      '미성년자 시청을 허용하지 않는 것조차는 아닙니다',
      '청불이 아닌 것조차는 아니지 않습니다',
      '미성년자 시청이 허용된 것조차는 아니지 않습니다',
      '12세 미만 시청불가가 아닌 것조차는 아닙니다',
      '청불조차는 아니에요',
      '청불마저는 아닙니다',
      '청불까지는 아닙니다',
      '청불역시도 아닙니다',
      '청불또한도 아닙니다',
      '미성년자 시청이 금지된 것조차는 결코 단연코 아닙니다',
      // 2. Cermin adnominal ban …것이 아닌 작품 innocent.
      '미성년자 시청이 금지된 것이 아닌 작품',
      '청소년 관람이 불가한 것이 아닌 작품',
      '미성년자 시청이 금지인 것이 아닌 작품',
      '청불인 것이 아닌 작품',
      '청소년은 시청할 수 없는 것이 아닌 작품',
      '미성년자 시청이 금지된 게 아닌 작품',
      '청소년 관람이 불가한 게 아닌 작품',
      '청불인 게 아닌 작품',
      '청소년은 시청할 수 없는 게 아닌 작품',
      '미성년자 시청이 금지된 작품이 아닌 작품',
      '미성년자 시청이 금지된 작품이 아닌 것',
      '청소년 관람이 불가한 작품이 아닌 작품',
      '청불인 작품이 아닌 작품',
      '청소년은 시청할 수 없는 작품이 아닌 작품',
      '미성년자 시청이 금지된 것조차는 아닌 작품',
      '미성년자 시청이 금지된 것만은 아닌 작품',
      '청불인 것마저는 아닌 작품',
      '청소년은 시청할 수 없는 것또한도 아닌 작품',
      '미성년자 시청이 금지된 것이 결코 아닌 작품',
      '청불인 것이 전혀 아닌 작품',
      '청소년은 시청할 수 없는 것이 단연코 아닌 작품',
      '미성년자 시청이 금지된 것이, 아닌 작품',
      '미성년자 시청이 금지된 것이 아닌, 작품',
      '미성년자 시청이 금지된 것이 아닌 작품입니다',
      '청불인 것이 아닌 작품이에요',
      '미성년자 시청이 금지된 것이 아닌 작품이 아니지 않습니다',
      '미성년자 시청을 허용하지 않는 것이 아닌 작품',
      '미성년자 시청이 허용된 것이 아닌 작품이 아닙니다',
      '12세 미만 시청이 금지된 것이 아닌 작품',
      '15세 미만 관람이 불가한 것이 아닌 작품',
      // 3. 작품 di slot predikat: negasi ban/label/cannot dan
      // lantai 12/15 tetap innocent.
      '미성년자 시청이 금지된 작품이 아닙니다',
      '청소년 관람이 불가한 작품이 아닙니다',
      '청불인 작품이 아닙니다',
      '미성년자 시청이 금지인 작품이 아닙니다',
      '청소년은 시청할 수 없는 작품이 아닙니다',
      '미성년자 시청이 금지된 작품조차는 아닙니다',
      '청소년 관람이 불가한 작품마저는 아닙니다',
      '청불인 작품만은 아닙니다',
      '청소년은 시청할 수 없는 작품또한도 아닙니다',
      '미성년자 시청이 금지인 작품역시도 아닙니다',
      '미성년자 시청이 금지된 작품은 결코 단연코 아닙니다',
      '청불인 작품, 또한도 전혀 아닙니다',
      '청소년은 시청할 수 없는 작품이 아니에요',
      '청소년 관람이 불가한 작품은 아님',
      '미성년자 시청이 허용된 작품이 아니지 않습니다',
      '청소년 관람이 가능한 작품조차는 아니지 않습니다',
      '미성년자 시청을 허용하지 않는 작품이 아닙니다',
      '청불이 아닌 작품',
      '청불이 아닌 작품입니다',
      '12세 미만 시청이 허용된 작품이 아닙니다',
      '15세 미만 관람이 가능한 작품이 아닙니다',
      '12세 미만 시청이 금지된 작품이 아닙니다',
      '15세 미만 관람이 불가한 작품이 아닙니다',
      '12세 미만 관람가인 작품이 아닙니다',
      '15세 미만 관람가인 작품이 아닙니다',
      '미성년자 시청이 금지된 작품\u200B이 아닙니다',
      '청소년 관람이 불가한\u00A0작품이 아닙니다',
      '미성년자 시청이 허용되지 않은 작품이 아닙니다',
      '미성년자 시청이 허용되지 않은 것이 아닌 작품',
      '미성년자 시청이 금지되지 않은 작품입니다',
      '미성년자 시청을 금지하는 작품이 아닙니다',
      '미성년자 시청을 금지하는 것이 아닌 작품',
      '미성년자 시청이 금지된 작품일 수 없습니다',
      '미성년자 시청이 금지된 작품이라고 할 수 없습니다',
      '청소년은 시청할 수 없는 작품일 수 없습니다',
      '청불인 작품일 수 없습니다',
      '미성년자 시청이 허용된 것이 아닌 작품이라고 할 수 없습니다',
      '미성년자 시청이 허용된 것이 아닌 작품일 수 없습니다',
      '청불조차는 등급이 아닙니다',
      '청불등급조차는 아닙니다',
      '미성년자 시청을 금지하지 않는 작품이 아니라고 할 수 없습니다',
      '미성년자 시청이 금지되지 않은 작품이 아니라고 할 수 없습니다',
      '미성년자 시청이 허용된 작품이 아니라고 할 수 없습니다',
      '청불이 아니라고 할 수 없는 것은 아닙니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });

  test(
      're-review27: ko allowing kala lain/가능하지 않, label langsung, '
      'ban kala lain/불가능한/이었던, intensifier label, 불가능하지 않',
      () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      // 1. Allowing kala lain dinegasikan predikat/cermin adult.
      '청소년 시청을 허용할 작품이 아닙니다',
      '청소년 시청이 허용했던 작품이 아닙니다',
      '청소년 시청이 허용되었던 작품이 아닙니다',
      '청소년 시청이 허용될 작품이 아닙니다',
      '청소년 관람이 가능했던 작품이 아닙니다',
      '청소년 시청을 허용할 것이 아닌 작품',
      '청소년 시청이 허용했던 것이 아닌 작품',
      '청소년 시청이 허용되었던 것이 아닌 작품',
      '청소년 시청이 허용될 것이 아닌 작품',
      '청소년 관람이 가능했던 것이 아닌 작품',
      '청소년 시청을 허용할 작품은 결코 아닙니다',
      '청소년 관람이 가능했던 작품조차는 전혀 아닙니다',
      '18세 미만 시청을 허용할 작품이 아닙니다',
      // 1. 가능하지 않 adalah ban setara 허용되지.
      '청소년 시청이 가능하지 않은 작품입니다',
      '청소년 시청이 가능하지 않습니다',
      '미성년자 관람이 가능하지 않습니다',
      '19세 미만 시청이 가능하지 않습니다',
      '청소년 시청이 가능하지는 않습니다',
      '청소년 시청이 가능하지 않아요',
      '청소년 시청을 허용하지 않습니다',
      // 2. Label allowing langsung dinegasikan adult.
      '청소년 관람가 아닙니다',
      '청소년 관람가는 결코 아닙니다',
      '미성년자 관람가 아닙니다',
      '청소년 시청 허용은 결코 아닙니다',
      '청소년 관람가도 아닙니다',
      '청소년 관람가조차는 결코 단연코 아닙니다',
      '미성년자 관람가만 아닙니다',
      '청소년 시청 허용이 아닙니다',
      '청소년 시청 허용도 결코 아닙니다',
      '청소년 관람가, 아닙니다',
      '19세 미만 관람가 아닙니다',
      '18세 미만 시청 허용은 아닙니다',
      '청소년 관람\u200B가 아닙니다',
      '청소년 관람가일 수 없습니다',
      '청소년 시청 허용일 수 없습니다',
      // 3. Cermin/affirm ban kala lain, 불가능한, 이었던 adult.
      '청소년 시청이 금지되는 작품입니다',
      '청소년 시청을 금지할 작품입니다',
      '청소년 시청이 불가능한 작품입니다',
      '청불이었던 작품입니다',
      '청소년 시청이 금지되는 것이 아닌 작품이 아닙니다',
      '청소년 시청을 금지할 것이 아닌 작품이 아닙니다',
      '청소년 시청이 금지했던 것이 아닌 작품이 아닙니다',
      '청소년 시청이 금지되었던 것이 아닌 작품이 아닙니다',
      '청소년 시청이 금지될 것이 아닌 작품이 아닙니다',
      '청소년 시청이 불가능한 것이 아닌 작품이 아닙니다',
      '청불이었던 것이 아닌 작품이 아닙니다',
      // 4. Affirm label ban langsung tetap adult.
      '청불은 결코 입니다',
      '청불, 입니다',
      '[청불] 입니다',
      '「청불」 입니다',
      '청불만 입니다',
      '청불 등급만 입니다',
      '청소년 시청 금지는 입니다',
      '청불은 결코 아니지 않습니다',
      '청불, 아니지 않습니다',
      '청불만 아니지 않습니다',
      // 5. Negasi ganda 불가능하지 않 adult.
      '청소년 시청이 불가능하지 않은 작품이 아닙니다',
      '청소년 시청이 불가능하지 않은 것이 아닌 작품',
      '청소년 시청이 불가능하지 않지 않습니다',
      '청소년 시청이 불가능하지 않을 수 없습니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      // 1. Affirm allowing kala lain, negasi 가능하지 않, lantai 12.
      '청소년 시청을 허용할 작품입니다',
      '청소년 시청이 허용했던 작품입니다',
      '청소년 관람이 가능했던 작품입니다',
      '청소년 시청을 허용할 것이 아닌 작품이 아닙니다',
      '청소년 관람이 가능했던 작품이 아니지 않습니다',
      '청소년 시청이 가능하지 않은 작품이 아닙니다',
      '청소년 시청이 가능하지 않은 것이 아닌 작품',
      '청소년 시청이 가능하지 않은 것은 아닙니다',
      '청소년 시청이 가능하지 않을 수 없습니다',
      '청소년 시청이 가능하지 않지 않습니다',
      '청소년 시청을 허용하지 않지 않습니다',
      '12세 미만 시청을 허용할 작품이 아닙니다',
      '15세 미만 관람이 가능했던 작품이 아닙니다',
      '12세 미만 시청이 가능하지 않습니다',
      '15세 미만 관람이 가능하지 않은 작품입니다',
      // 2. Affirm label allowing, negasi ganda, lantai 12, tanpa subjek.
      '청소년 관람가입니다',
      '미성년자 관람가입니다',
      '청소년 시청 허용입니다',
      '청소년 관람가가 아니지 않습니다',
      '청소년 시청 허용은 아니지 않습니다',
      '12세 미만 관람가 아닙니다',
      '12세 미만 시청 허용은 결코 아닙니다',
      '관람가 아닙니다',
      '허용은 결코 아닙니다',
      // 3. Negasi ban kala lain, 불가능한, 이었던 innocent.
      '청소년 시청이 금지되는 작품이 아닙니다',
      '청소년 시청을 금지할 작품이 아닙니다',
      '청소년 시청이 금지했던 작품이 아닙니다',
      '청소년 시청이 금지되었던 작품이 아닙니다',
      '청소년 시청이 금지될 작품이 아닙니다',
      '청소년 시청이 불가능한 작품이 아닙니다',
      '청불이었던 작품이 아닙니다',
      '청소년 시청이 금지되는 것이 아닌 작품',
      '청소년 시청을 금지할 것이 아닌 작품',
      '청소년 시청이 금지했던 것이 아닌 작품',
      '청소년 시청이 금지되었던 것이 아닌 작품',
      '청소년 시청이 금지될 것이 아닌 작품',
      '청소년 시청이 불가능한 것이 아닌 작품',
      '청불이었던 것이 아닌 작품',
      '청소년 시청이 금지되는 것은 아닙니다',
      '청소년 시청이 불가능한 것은 아닙니다',
      '청불이었던 것은 아닙니다',
      '청소년 시청이 금지되는 작품은 결코 아닙니다',
      '청소년 시청이 불가능한 작품조차는 전혀 아닙니다',
      '청불이었던 작품만은 아닙니다',
      '청소년 시청이 금지되는 작품이 아니에요',
      '청소년 시청이 불가능한 작품은 아님',
      '청불이었던 작품이 아니랍니다',
      // 4. Negasi label ban langsung: intensifier bertumpuk,
      // tanda baca, 만 polos innocent.
      '청불은 결코 아닙니다',
      '청불조차는 단연코 도무지 아닙니다',
      '청불 등급은 결코 아닙니다',
      '청소년 시청 금지는 결코 아닙니다',
      '청소년 시청 불가는 전혀 아닙니다',
      '청불, 아닙니다',
      '[청불] 아닙니다',
      '「청불」 아닙니다',
      '청불만 아닙니다',
      '청불 등급만 아닙니다',
      '시청금지, 아닙니다',
      '청소년 시청금지, 아닙니다',
      '청불은 결코 절대로 전혀 단연코 도무지 추호도 조금도 아닙니다',
      '청불은 결코, 절대로 전혀 아닙니다',
      '청불등급조차는 결코 단연코 아닙니다',
      '금지는 결코 아닙니다',
      '금지만 아닙니다',
      '금지, 아닙니다',
      '[금지] 아닙니다',
      '불가는 결코 아닙니다',
      '불가만 아닙니다',
      '시청불가, 아닙니다',
      '청소년 시청불가, 아닙니다',
      '청불\u200B은 결코 아닙니다',
      // 5. 불가능하지 않 innocent.
      '청소년 시청이 불가능하지 않습니다',
      '미성년자 관람이 불가능하지 않습니다',
      '19세 미만 시청이 불가능하지 않습니다',
      '청소년 시청이 불가능하지는 않습니다',
      '청소년 시청이 불가능하지 않아요',
      '청소년 시청이 불가능하지 않은 작품입니다',
      '청소년 시청이 불가능하지 않은 것은 아니지 않습니다',
      '청소년 시청이 불가능\u200B하지 않습니다',
      '청불일 수 없습니다',
      '청소년 시청 금지일 수 없습니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });


  test(
      're-review28: ko 한/하였던/였던 stem, 하진, label 가능, '
      '일 리/이라 할 수 없습니다 양방향',
      () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      // 1. Allowing 한/였던 negated (predicate/mirror/particle/
      // intensifier) is a ban.
      '청소년 시청을 허용한 작품이 아닙니다',
      '청소년 시청을 허용한 것이 아닌 작품',
      '청소년 시청을 허용한 건조차는 전혀 아닙니다',
      '청소년 시청을 허용한 작품은 결코 아닙니다',
      '청소년 관람가였던 작품이 아닙니다',
      '청소년 시청이 허용였던 작품이 아닙니다',
      '청소년 관람이 가능였던 작품이 아닙니다',
      '청소년 관람가였던 것이 아닌 작품',
      '청소년 시청이 허용였던 것이 아닌 작품',
      '청소년 관람이 가능였던 것이 아닌 작품',
      '청소년 관람가였던 건조차는 전혀 아닙니다',
      '18세 미만 시청을 허용한 작품이 아닙니다',
      // 2. 하진 non-allowing is a ban; ban-side double negation too.
      '청소년 시청이 가능하진 않습니다',
      '청소년 시청을 허용하진 않습니다',
      '청소년 시청이 가능하진 않은 작품입니다',
      '청소년 시청이 불가능하진 않지 않습니다',
      '청소년 시청이 불가능하지는 않지 않습니다',
      '청소년 시청이 불가능하진 않은 작품이 아닙니다',
      '청소년 시청이 불가능하진 않은 것이 아닌 작품',
      '청소년 시청이 불가능하진 않을 수 없습니다',
      '청소년 시청이 불가능하진 않을 리 없습니다',
      '청소년 시청을 금지하진 않은 작품이 아닙니다',
      '청소년 시청을 금지하진 않지 않습니다',
      '청소년 시청을 금하진 않은 작품이 아닙니다',
      '청소년 시청이 불가하진 않은 작품이 아닙니다',
      // 3. Direct 가능 label negated is a ban.
      '청소년 시청 가능이 아닙니다',
      '청소년 시청 가능은 결코 아닙니다',
      '청소년 시청 가능 아닙니다',
      '청소년 시청 가능도 아닙니다',
      '청소년 시청 가능만 아닙니다',
      '청소년 시청 가능조차는 결코 아닙니다',
      '청소년 시청 가\u200B능은 아닙니다',
      '19세 미만 시청 가능은 아닙니다',
      // 4. 일 리(가)/이라·라 할 수 없습니다 negates an allowing
      // label/nominal like 일 수/이라고; mirror further negation
      // affirms the ban; can-say a ban label stays adult.
      '청소년 관람가일 리 없습니다',
      '청소년 관람가일 리가 없습니다',
      '청소년 시청 허용일 리 없습니다',
      '청소년 시청 가능일 리가 없습니다',
      '청소년 관람가이라 할 수 없습니다',
      '청소년 관람가라 할 수 없습니다',
      '청소년 시청 허용이라 할 수 없습니다',
      '청소년 시청 가능라 할 수 없습니다',
      '청소년 시청을 허용한 작품일 리 없습니다',
      '청소년 시청을 허용한 작품이라 할 수 없습니다',
      '청소년 시청이 금지된 것이 아닌 작품일 리 없습니다',
      '청소년 시청이 금지된 것이 아닌 작품이라 할 수 없습니다',
      '청불이라 할 수 있습니다',
      '청불은 아닐 리가 없습니다',
      // 5. Affirmed ban 한/하였던/이었던/였던 stays adult.
      '청소년 시청을 금지한 작품입니다',
      '청소년 시청을 금한 작품입니다',
      '청소년 시청이 불가능하였던 작품입니다',
      '청소년 시청이 불가능이었던 작품입니다',
      '청불였던 작품입니다',
      '청소년 시청이 금지였던 작품입니다',
      '청소년 관람불가였던 작품입니다',
      '청소년 시청을 금지한 것이 아닌 작품이 아닙니다',
      '청불였던 것이 아닌 작품이 아닙니다',
      '청불였던 작품이 아니지 않습니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      // 1. Affirmed/double-negated allowing 한/였던, lower floor.
      '청소년 시청을 허용한 작품입니다',
      '청소년 관람가였던 작품입니다',
      '청소년 시청이 허용였던 작품입니다',
      '청소년 관람이 가능였던 작품입니다',
      '청소년 시청을 허용한 것이 아닌 작품이 아닙니다',
      '청소년 관람가였던 작품이 아니지 않습니다',
      '12세 미만 시청을 허용한 작품이 아닙니다',
      '15세 미만 관람가였던 작품이 아닙니다',
      '12세 미만 관람이 가능였던 작품이 아닙니다',
      // 2. 불가능하진 negated, negated 가능하진, lower floor.
      '청소년 시청이 불가능하진 않습니다',
      '미성년자 시청이 불가능하진 않습니다',
      '청소년 시청이 불가능하진 않은 작품입니다',
      '청소년 시청이 불가능하진 않은 것은 아니지 않습니다',
      '청소년 시청이 가능하진 않은 작품이 아닙니다',
      '청소년 시청이 가능하진 않은 것이 아닌 작품',
      '청소년 시청이 가능하진 않을 수 없습니다',
      '청소년 시청이 가능하진 않을 리 없습니다',
      '청소년 시청이 가능하진 않지 않습니다',
      '청소년 시청을 허용하진 않지 않습니다',
      '청소년 시청이 가능하지는 않을 수 없습니다',
      '청소년 시청을 허용하진 않은 작품이 아닙니다',
      '청소년 시청을 금지하진 않습니다',
      '청소년 시청을 금하진 않습니다',
      '청소년 시청이 불가하진 않습니다',
      '청소년 시청을 금지하진 않은 작품입니다',
      '12세 미만 시청이 가능하진 않습니다',
      '12세 미만 시청이 가능하진 않지 않습니다',
      '12세 미만 시청이 불가능하진 않지 않습니다',
      // 3. Affirmed 가능, negated 불가능 label, double negation,
      // lower floor, no subject.
      '청소년 시청이 가능합니다',
      '청소년 시청 가능은 아니지 않습니다',
      '청소년 시청 불가능이 아닙니다',
      '청소년 시청 불가능은 결코 아닙니다',
      '청소년 시청 불가능 아닙니다',
      '청소년 시청 불가능도 아닙니다',
      '청소년 시청 불가능만 아닙니다',
      '청소년 시청 불가능조차는 결코 아닙니다',
      '청소년 시청 불가\u200B능은 아닙니다',
      '12세 미만 시청 가능은 아닙니다',
      '시청 가능은 아닙니다',
      // 4. 일 리(가)/이라·라 할 수 없습니다 negates a ban
      // label/nominal; affirmed allowing can-say; lower floor.
      '청불일 리 없습니다',
      '청불일 리가 없습니다',
      '청소년 시청 금지일 리 없습니다',
      '청소년 시청 불가일 리가 없습니다',
      '청소년 관람불가일 리 없습니다',
      '청소년 시청 불가능일 리 없습니다',
      '청소년 시청 불가능일 리가 없습니다',
      '청불이라 할 수 없습니다',
      '청불라 할 수 없습니다',
      '청소년 시청 금지라 할 수 없습니다',
      '청소년 시청 금지이라 할 수 없습니다',
      '청소년 시청 불가능이라 할 수 없습니다',
      '청소년 시청 불가능라 할 수 없습니다',
      '청소년 시청이 금지된 작품일 리 없습니다',
      '청소년 시청이 금지된 작품이라 할 수 없습니다',
      '청소년 시청을 허용한 것이 아닌 작품일 리 없습니다',
      '청소년 관람가라 할 수 있습니다',
      '청소년 관람가는 아닐 리가 없습니다',
      '12세 미만 관람가일 리 없습니다',
      '관람가일 리 없습니다',
      // 5. Negated ban 한/하였던/이었던/였던 stands innocent.
      '청소년 시청을 금지한 작품이 아닙니다',
      '청소년 시청을 금한 작품이 아닙니다',
      '청소년 시청을 금지한 것이 아닌 작품',
      '청소년 시청을 금지한 건조차는 전혀 아닙니다',
      '청소년 시청을 금지한 것은 아닙니다',
      '청소년 시청이 불가능하였던 작품이 아닙니다',
      '청소년 시청이 불가능이었던 작품이 아닙니다',
      '청소년 시청이 불가능하였던 것이 아닌 작품',
      '청소년 시청이 불가능이었던 것은 아닙니다',
      '청불였던 작품이 아닙니다',
      '청소년 시청이 금지였던 작품이 아닙니다',
      '청소년 관람불가였던 작품이 아닙니다',
      '청불였던 것은 아닙니다',
      '청불였던 것이 아닌 작품',
      '청소년 시청이 금지였던 건조차는 전혀 아닙니다',
      '청소년 관람불가였던 것이 아닌 작품',
      '청불였던 작품만은 아닙니다',
      '청불였던 작품이 아니랍니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });

  test(
      're-review29: ko stem 금/불가 kala, kontraksi 않진/아니진, '
      '일 리/일 수 partikel 도/는 양방향',
      () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      // 1. Stem 금/불가 affirmed kala lain tetap adult, cermin
      // non-ban 금하지 않은 것이 아닌 작품 adult.
      '청소년 시청을 금했던 작품입니다',
      '청소년 시청을 금할 작품입니다',
      '청소년 시청을 금하였던 작품입니다',
      '청소년 시청이 불가했던 작품입니다',
      '청소년 시청이 불가할 작품입니다',
      '청소년 시청이 불가하였던 작품입니다',
      '청소년 시청을 금\u200B했던 작품입니다',
      '청소년 시청을 금하진 않은 것이 아닌 작품',
      '청소년 시청을 금하지 않은 것이 아닌 작품',
      '청소년 시청을 금하지는 않은 것이 아닌 작품',
      '청소년 시청이 불가하지 않은 것이 아닌 작품',
      '청소년 시청을 금했던 것이 아닌 작품이 아닙니다',
      '청소년 시청이 불가할 것이 아닌 작품이 아닙니다',
      // 2. Kontraksi 않진/아니진 negasi ganda ban adult.
      '청소년 시청이 불가능하지 않진 않습니다',
      '청소년 시청을 금지하지 않진 않습니다',
      '청소년 시청을 금하지 않진 않습니다',
      '청소년 시청이 불가하지 않진 않습니다',
      '청소년 시청 불가능은 아니진 않습니다',
      '청불은 아니진 않습니다',
      '청소년 시청을 금지한 작품이 아니진 않습니다',
      '청불은 아닐 리도 없습니다',
      // 3. 일 리도/리는, 일 수도/수는 negasi allowing adult;
      // guard 불가능하지 않을 리도/수도 adult.
      '청소년 관람가일 리도 없습니다',
      '청소년 관람가일 리는 없습니다',
      '청소년 관람가일 수도 없습니다',
      '청소년 관람가일 수는 없습니다',
      '청소년 시청을 허용한 작품일 리도 없습니다',
      '청소년 시청을 허용한 작품일 수도 없습니다',
      '청소년 시청을 허용한 것일 리도 없습니다',
      '청소년 시청이 불가능하지 않을 리도 없습니다',
      '청소년 시청이 불가능하지 않을 수도 없습니다',
      '청소년 시청이 불가능하지 않을 리는 없습니다',
      '청소년 시청이 불가능하지 않을 수는 없습니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      // 1. Stem 금/불가 kala lain dinegasikan predikat/cermin
      // innocent; non-ban 금하지 affirmed; lantai 12.
      '청소년 시청을 금하였던 작품이 아닙니다',
      '청소년 시청이 불가하였던 작품이 아닙니다',
      '청소년 시청이 불가했던 작품이 아닙니다',
      '청소년 시청이 불가할 작품이 아닙니다',
      '청소년 시청을 금했던 작품이 아닙니다',
      '청소년 시청을 금할 작품이 아닙니다',
      '청소년 시청을 금하였던 것이 아닌 작품',
      '청소년 시청이 불가하였던 것이 아닌 작품',
      '청소년 시청이 불가했던 것이 아닌 작품',
      '청소년 시청이 불가할 것이 아닌 작품',
      '청소년 시청을 금했던 건조차는 전혀 아닙니다',
      '청소년 시청이 불가할 작품만은 아닙니다',
      '청소년 시청을 금하지 않은 작품입니다',
      '청소년 시청을 금하진 않은 작품입니다',
      '청소년 시청을 금하지 않습니다',
      '12세 미만 시청을 금했던 작품입니다',
      // 2. Cermin kontraksi 않진/아니진 innocent.
      '청소년 시청이 가능하지 않진 않습니다',
      '청소년 시청을 허용하지 않진 않습니다',
      '청소년 시청 가능은 아니진 않습니다',
      '청소년 관람가는 아니진 않습니다',
      '청소년 시청을 허용한 작품이 아니진 않습니다',
      '청소년 관람가는 아닐 리도 없습니다',
      '12세 미만 시청이 가능하지 않진 않습니다',
      // 3. 일 리도/리는, 일 수도/수는 negasi ban innocent;
      // guard 가능하지 않을 리도/수도 innocent; lantai/tanpa subjek.
      '청불일 리도 없습니다',
      '청불일 리는 없습니다',
      '청불일 수도 없습니다',
      '청불일 수는 없습니다',
      '청소년 시청을 금지한 작품일 리도 없습니다',
      '청소년 시청을 금지한 작품일 수도 없습니다',
      '청소년 시청을 금지한 것일 리도 없습니다',
      '청소년 시청이 가능하지 않을 리도 없습니다',
      '청소년 시청이 가능하지 않을 수도 없습니다',
      '청소년 시청이 가능하지 않을 리는 없습니다',
      '청소년 시청이 가능하지 않을 수는 없습니다',
      '청소년 시청을 허용하지 않을 리도 없습니다',
      '12세 미만 관람가일 리도 없습니다',
      '관람가일 리도 없습니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });


  test(
      're-review30: ko slot 리/수 partikel+intensifier, nominal 영화류, '
      'cannot-prohibit, 않다고 할 수 없습니다 양방향',
      () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      // A. 일 리/수 + 조차/마저/까지(+도), intensifier sesudah 리도,
      // koma: negasi allowing adult; guard 불가능하지 않을 adult.
      '청소년 관람가일 리조차 없습니다',
      '청소년 관람가일 수조차 없습니다',
      '청소년 관람가일 리마저 없습니다',
      '청소년 관람가일 리까지 없습니다',
      '청소년 관람가일 수마저 없습니다',
      '청소년 관람가일 수까지도 없습니다',
      '청소년 관람가일 리조차도 없습니다',
      '청소년 관람가일 리도 결코 없습니다',
      '청소년 관람가일 리, 없습니다',
      '청소년 관람가일 리조차도 결코, 없습니다',
      '청소년 시청이 허용된 작품일 리조차 없습니다',
      '청소년 시청이 불가능하지 않을 리조차 없습니다',
      '청소년 시청이 불가능하지 않을 수마저 없습니다',
      '청불은 아닐 리조차 없습니다',
      // B. Intensifier 정말/진짜/명백히/정말로/진짜로 pada label
      // dan 것은; partikel 이라곤/라곤 negasi allowing adult.
      '청소년 관람가인 것은 정말 아닙니다',
      '청소년 관람가인 것은 진짜 아닙니다',
      '청소년 관람가인 것은 명백히 아닙니다',
      '청소년 시청이 허용된 것은 정말로 아닙니다',
      '청소년 시청이 허용된 것은 진짜로 아닙니다',
      '청소년 관람가 정말 아닙니다',
      '청소년 관람가이라곤 아닙니다',
      '청소년 관람가라곤 아닙니다',
      '청소년 관람가이라곤 결코 아닙니다',
      // C. Nominal 영화/애니메이션/영상 negasi allowing adult,
      // cermin allowing adult.
      '청소년 시청이 허용된 영화가 아닙니다',
      '청소년 시청이 가능한 영화가 아닙니다',
      '청소년 시청이 허용된 영화일 리도 없습니다',
      '청소년 시청이 허용된 애니메이션이 아닙니다',
      '청소년 시청이 가능한 영상이 아닙니다',
      '청소년 시청이 허용된 애니메이션일 리조차 없습니다',
      '청소년 시청이 허용된 것이 아닌 영화',
      // D. Cannot-allow tetap adult.
      '청소년 시청을 허용할 수 없습니다',
      '청소년 시청을 허용할 수 없는 작품입니다',
      '청소년 시청을 허용할 수 없는 영화입니다',
      // E. 불가능/금지하지 않다고(는) 할 수 없습니다 ban adult;
      // can-say-not 가능하지 않다고 할 수 있습니다 adult.
      '청소년 시청이 불가능하지 않다고 할 수 없습니다',
      '청소년 시청이 불가능하지 않다고는 할 수 없습니다',
      '청소년 시청을 금지하지 않다고 할 수 없습니다',
      '청소년 시청을 금지하지 않다고는 할 수 없습니다',
      '청소년 시청이 가능하지 않다고 할 수 있습니다',
      // Negasi ganda D/E tetap adult.
      '청소년 시청을 금지할 수 없는 작품이 아닙니다',
      '청소년 시청이 가능하지 않다고 할 수 없는 것은 아닙니다',
      '청소년 시청을 금지할 수 없지 않습니다',
      '청소년 시청을 금지할 수 없는 것이 아닌 작품',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      // A. Cermin 청불/금지된 작품/가능하지 않을 innocent.
      '청불일 리조차 없습니다',
      '청불일 수조차 없습니다',
      '청불일 리마저 없습니다',
      '청불일 리까지 없습니다',
      '청불일 수마저 없습니다',
      '청불일 수까지도 없습니다',
      '청불일 리조차도 없습니다',
      '청불일 리도 결코 없습니다',
      '청불일 리, 없습니다',
      '청소년 시청이 금지된 작품일 리조차 없습니다',
      '청소년 시청이 가능하지 않을 리조차 없습니다',
      '청소년 시청이 허용하지 않을 수마저 없습니다',
      '청소년 관람가는 아닐 리조차 없습니다',
      '12세 미만 관람가일 리조차 없습니다',
      '관람가일 리조차 없습니다',
      // B. Cermin intensifier dan 이라곤/라곤 innocent.
      '청불인 것은 정말 아닙니다',
      '청불인 것은 진짜 아닙니다',
      '청불인 것은 명백히 아닙니다',
      '청소년 시청이 금지된 것은 정말로 아닙니다',
      '청소년 시청이 금지된 것은 진짜로 아닙니다',
      '청불 정말 아닙니다',
      '청불이라곤 아닙니다',
      '청불라곤 아닙니다',
      '청불이라곤 결코 아닙니다',
      // C. Cermin nominal 영화/애니메이션/영상 innocent.
      '청소년 시청이 금지된 영화가 아닙니다',
      '청소년 시청이 불가한 영화가 아닙니다',
      '청소년 시청이 금지된 영화일 리도 없습니다',
      '청소년 시청이 금지된 것이 아닌 영화',
      '청소년 시청이 금지된 애니메이션이 아닙니다',
      '청소년 시청이 불가한 영상이 아닙니다',
      '청소년 시청이 금지된 애니메이션일 리조차 없습니다',
      '청소년 시청이 금지된 것이 아닌 애니메이션',
      // D. Cannot-prohibit innocent.
      '청소년 시청을 금지할 수 없습니다',
      '청소년 시청을 금할 수 없습니다',
      '청소년 시청을 금지할 수 없는 작품입니다',
      '청소년 시청을 금할 수 없는 작품입니다',
      '청소년 시청을 금지할 수 없는 영화입니다',
      // E. 가능하지/허용하지 않다고(는) 할 수 없습니다 innocent;
      // can-say-not 불가능하지 않다고 할 수 있습니다 innocent.
      '청소년 시청이 가능하지 않다고 할 수 없습니다',
      '청소년 시청이 가능하지 않다고는 할 수 없습니다',
      '청소년 시청을 허용하지 않다고 할 수 없습니다',
      '청소년 시청을 허용하지 않다고는 할 수 없습니다',
      '청소년 시청이 불가능하지 않다고 할 수 있습니다',
      // Negasi ganda D/E innocent.
      '청소년 시청을 허용할 수 없는 작품이 아닙니다',
      '청소년 시청이 불가능하지 않다고 할 수 없는 것은 아닙니다',
      '청소년 시청을 허용할 수 없지 않습니다',
      '청소년 시청을 허용할 수 없는 것이 아닌 작품',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });

  test(
      'fixer42: ko punct dalam stackToken + bare stackToken/만은 '
      'label/mirror/nominal/cannot/dblneg/must/guard 양방향, lantai 12',
      () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      '청소년 관람가 결코 역시,도 아닙니다',
      '청소년 시청 허용은 결코 또한,만은 아닙니다',
      '청소년 시청이 허용된 것 결코 (역시)도 아닌 작품입니다',
      '청소년 시청이 허용된 작품 결코 역시(도) 아닌 영화입니다',
      '청소년 시청을 금지하지 않는 것이 아닌 결코 역시,도 작품입니다',
      '청소년 시청이 가능하지 않다고 할 수 없는 것이 아닌 결코 (역시)도 영화입니다',
      '청소년 시청이 허용된 작품 결코 역시(도) 아닙니다',
      '청소년 시청이 허용된 것은 결코 또한,만은 아닙니다',
      '청소년 시청을 허용하지 않는 것 결코 역시,도 입니다',
      '청소년 시청이 금지된 것 결코 (역시)도 아니지 않습니다',
      '청소년 시청을 허용할 수 결코 또한,만은 없습니다',
      '청소년 시청이 허용될 리 결코 역시,도 없습니다',
      '청소년 관람가일 수 결코 (역시)도 없습니다',
      '청소년 시청이 금지될 수 없지 결코 역시,도 않습니다',
      '청소년 시청이 불가능할 리 없지조차 결코 또한,만은 않습니다',
      '청소년 시청이 금지될 수 없으면 결코 역시,도 안 됩니다',
      '청소년 시청이 불가능할 수 없으면 결코 (역시)도 안 됩니다',
      '청소년 관람가 결\u200B코 역시,도 아닙니다',
      '청소년 시청을 허용할 수 결코 또\u200B한,만은 없습니다',
      '청소년 시청이 허용된 작품 결코 역\u200B시(도) 아닙니다',
      '청소년 관람가 역시만은 아닙니다',
      '청소년 시청 허용은 또한만은 아닙니다',
      '청소년 시청이 허용된 것 역시만은 아닌 작품입니다',
      '청소년 시청이 허용된 작품 또한만은 아닌 영화입니다',
      '청소년 시청을 금지하지 않는 것이 아닌 역시도 작품입니다',
      '청소년 시청이 가능하지 않다고 할 수 없는 것이 아닌 역시도 영화입니다',
      '청소년 시청이 허용된 작품 또한만은 아닙니다',
      '청소년 시청이 허용된 것은 역시만은 아닙니다',
      '청소년 시청을 허용하지 않는 것 역시만은 입니다',
      '청소년 시청이 금지된 것 역시만은 아니지 않습니다',
      '청소년 시청이 금지된 것 또한 아니지 않습니다',
      '청소년 시청을 허용할 수 역시만은 없습니다',
      '청소년 시청을 허용할 수 역시,도 없습니다',
      '청소년 시청이 금지될 수 없지 역시만은 않습니다',
      '청소년 시청이 금지될 수 없지 역시,도 않습니다',
      '청소년 시청이 금지될 수 없으면 역시,도 안 됩니다',
      '청소년 관람가 역시,도 아닙니다',
      '청소년 관람가 (역시)도 아닙니다',
      '청소년 관람가 역시(도) 아닙니다',
      '청소년 시청이 허용된 작품 역시,도 아닙니다',
      '청소년 시청이 허용된 것 (역시)도 아닌 작품입니다',
      '청소년 시청이 허용된 작품 역시(도) 아닙니다',
      '청소년 시청을 금지하지 않는 것이 아닌 역시만은 작품입니다',
      '청소년 시청을 금지하지 않는 것이 아닌 역시,도 작품입니다',
      '청소년 시청이 가능하지 않다고 할 수 없는 것이 아닌 역시만은 영화입니다',
      '청소년 시청이 가능하지 않다고 할 수 없는 것이 아닌 역시,도 영화입니다',
      '청소년 시청을 금지하지 않는 것이 역시도 아닌 작품입니다',
      '청소년 시청을 금지하지 않는 것이 역시만은 아닌 작품입니다',
      '청소년 시청을 금지하지 않는 것이 역시,도 아닌 작품입니다',
      '청소년 시청이 가능하지 않다고 할 수 없는 것이 역시도 아닌 영화입니다',
      '청소년 시청이 가능하지 않다고 할 수 없는 것이 역시만은 아닌 영화입니다',
      '청소년 관람가 등급 역시만은 아닙니다',
      '청소년 관람가 등급이 역시,도 아닙니다',
      '청소년 시청이 허용된 작품 조차만은 아닙니다',
      '청소년 관람가 마저,만은 아닙니다',
      '청소년 시청이 금지된 것이 아닌 역시도 작품 역시만은 아닙니다',
      '청소년 시청이 금지된 것이 아닌 역시만은 작품 역시,도 아닙니다',
      '청소년 시청이 불가능하지 않다고 할 수 없는 것이 아닌 역시도 영화 역시만은 아닙니다',
      '청소년 시청이 금지된 것이 아닌 역시도 작품일 수 없습니다',
      '청소년 시청을 금지할 수 없는 작품 역시만은 아닙니다',
      '청소년 시청을 금지하지 않는 작품 역시만은 아닙니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      '청소년 청불 결코 역시,도 아닙니다',
      '청소년 시청금지는 결코 또한,만은 아닙니다',
      '청소년 시청이 금지된 것 결코 (역시)도 아닌 작품입니다',
      '청소년 시청이 금지된 작품 결코 역시(도) 아닌 영화입니다',
      '청소년 시청이 금지된 것이 아닌 결코 역시,도 작품입니다',
      '청소년 시청이 불가능하지 않다고 할 수 없는 것이 아닌 결코 (역시)도 영화입니다',
      '청소년 시청이 금지된 작품 결코 역시(도) 아닙니다',
      '청소년 시청이 금지된 것은 결코 또한,만은 아닙니다',
      '청소년 시청을 금지하지 않는 것 결코 역시,도 입니다',
      '청소년 시청이 허용된 것 결코 (역시)도 아니지 않습니다',
      '청소년 시청을 금지할 수 결코 또한,만은 없습니다',
      '청소년 시청이 금지될 리 결코 역시,도 없습니다',
      '청소년 청불일 수 결코 (역시)도 없습니다',
      '청소년 시청이 허용될 수 없지 결코 역시,도 않습니다',
      '청소년 시청이 가능할 리 없지조차 결코 또한,만은 않습니다',
      '청소년 시청이 허용될 수 없으면 결코 역시,도 안 됩니다',
      '청소년 시청이 가능할 수 없으면 결코 (역시)도 안 됩니다',
      '청소년 청불 결\u200B코 역시,도 아닙니다',
      '청소년 시청을 금지할 수 결코 또\u200B한,만은 없습니다',
      '청소년 시청이 금지된 작품 결코 역\u200B시(도) 아닙니다',
      '청소년 청불 역시만은 아닙니다',
      '청소년 시청금지는 또한만은 아닙니다',
      '청소년 시청이 금지된 것 역시만은 아닌 작품입니다',
      '청소년 시청이 금지된 작품 또한만은 아닌 영화입니다',
      '청소년 시청이 금지된 것이 아닌 역시도 작품입니다',
      '청소년 시청이 불가능하지 않다고 할 수 없는 것이 아닌 역시도 영화입니다',
      '청소년 시청이 금지된 작품 또한만은 아닙니다',
      '청소년 시청이 금지된 것은 역시만은 아닙니다',
      '청소년 시청을 금지하지 않는 것 역시만은 입니다',
      '청소년 시청이 허용된 것 역시만은 아니지 않습니다',
      '청소년 시청이 허용된 것 또한 아니지 않습니다',
      '청소년 시청을 금지할 수 역시만은 없습니다',
      '청소년 시청을 금지할 수 역시,도 없습니다',
      '청소년 시청이 허용될 수 없지 역시만은 않습니다',
      '청소년 시청이 허용될 수 없지 역시,도 않습니다',
      '청소년 시청이 허용될 수 없으면 역시,도 안 됩니다',
      '청소년 청불 역시,도 아닙니다',
      '청소년 청불 (역시)도 아닙니다',
      '청소년 청불 역시(도) 아닙니다',
      '청소년 시청이 금지된 작품 역시,도 아닙니다',
      '청소년 시청이 금지된 것 (역시)도 아닌 작품입니다',
      '청소년 시청이 금지된 작품 역시(도) 아닙니다',
      '청소년 시청이 금지된 것이 아닌 역시만은 작품입니다',
      '청소년 시청이 금지된 것이 아닌 역시,도 작품입니다',
      '청소년 시청이 불가능하지 않다고 할 수 없는 것이 아닌 역시만은 영화입니다',
      '청소년 시청이 불가능하지 않다고 할 수 없는 것이 아닌 역시,도 영화입니다',
      '청소년 시청을 허용하지 않는 것이 역시도 아닌 작품입니다',
      '청소년 시청을 허용하지 않는 것이 역시만은 아닌 작품입니다',
      '청소년 시청을 허용하지 않는 것이 역시,도 아닌 작품입니다',
      '청소년 시청이 불가능하지 않다고 할 수 없는 것이 역시도 아닌 영화입니다',
      '청소년 시청이 불가능하지 않다고 할 수 없는 것이 역시만은 아닌 영화입니다',
      '청소년 청불 등급 역시만은 아닙니다',
      '청소년 청불 등급이 역시,도 아닙니다',
      '청소년 시청이 금지된 작품 조차만은 아닙니다',
      '청소년 청불 마저,만은 아닙니다',
      '청소년 시청이 허용된 것이 아닌 역시도 작품 역시만은 아닙니다',
      '청소년 시청이 허용된 것이 아닌 역시만은 작품 역시,도 아닙니다',
      '청소년 시청이 가능하지 않다고 할 수 없는 것이 아닌 역시도 영화 역시만은 아닙니다',
      '청소년 시청이 허용된 것이 아닌 역시도 작품일 수 없습니다',
      '청소년 시청을 허용할 수 없는 작품 역시만은 아닙니다',
      '청소년 시청을 허용하지 않는 작품 역시만은 아닙니다',
      '12세 미만 관람가 역시만은 아닙니다',
      '12세 미만 관람가 결코 역시,도 아닙니다',
      '12세 미만 시청이 허용된 작품 또한만은 아닙니다',
      '12세 미만 시청을 허용할 수 결코 또한,만은 없습니다',
      '12세 미만 시청이 금지될 수 없으면 결코 역시,도 안 됩니다',
      '12세 미만 시청이 허용된 것 역시만은 아닌 작품입니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });
  test(
      'fixer41: ko intensifier+역시도/또한도/역시는/역시만은 tumpuk '
      'label/mirror/nominal/cannot/dblneg/must 양방향, lantai 12',
      () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      '청소년 관람가 결코 역시도 아닙니다',
      '청소년 관람가 절대로 또한도 아닙니다',
      '청소년 관람가 물론 역시는 아닙니다',
      '청소년 관람가 결코 역시만은 아닙니다',
      '청소년 관람가 결코 또한만,은 아닙니다',
      '청소년 시청 허용은 결코 역시도 아닙니다',
      '청소년 시청이 허용된 것 결코 역시도 아닌 작품입니다',
      '청소년 시청이 허용된 작품 결코 또한도 아닌 영화입니다',
      '청소년 시청이 허용된 것 절대로 역시는 아닌 작품입니다',
      '청소년 시청이 허용된 작품 물론 역시만은 아닌 영화입니다',
      '청소년 시청을 금지하지 않는 것이 아닌 결코 역시도 작품입니다',
      '청소년 시청이 가능하지 않다고 할 수 없는 것이 아닌 결코 역시도 영화입니다',
      '청소년 시청이 허용된 작품 결코 역시도 아닙니다',
      '청소년 시청이 허용된 것은 결코 또한도 아닙니다',
      '청소년 시청이 허용된 것 결코 역시는 아닙니다',
      '청소년 시청이 허용된 작품 결코 역시만은 아닙니다',
      '청소년 시청을 허용하지 않는 것 결코 역시도 입니다',
      '청소년 시청이 금지된 것 또한 아니지 않습니다',
      '청소년 시청이 금지된 것 결코 역시도 아니지 않습니다',
      '청소년 시청을 허용할 수 결코 역시도 없습니다',
      '청소년 시청이 허용될 리 결코 또한도 없습니다',
      '청소년 시청이 가능할 수 절대로 역시는 없습니다',
      '청소년 시청을 허용할 수 물론 역시만은 없습니다',
      '청소년 시청을 허용할 수 결코 역시만,은 없습니다',
      '청소년 관람가일 수 결코 역시도 없습니다',
      '청소년 시청이 금지될 수 없지 결코 역시도 않습니다',
      '청소년 시청이 금지될 리 없지조차 결코 또한도 않습니다',
      '청소년 시청이 불가능할 수 없지 결코 역시는 않습니다',
      '청소년 시청이 금지될 수 없지조차 결코 역시만은 않습니다',
      '청소년 시청이 금지될 수 없으면 결코 역시도 안 됩니다',
      '청소년 시청이 불가능할 리 없으면 결코 또한도 안 됩니다',
      '청소년 시청이 금지될 수 없으면 역시는 안 됩니다',
      '청소년 시청이 금지될 수 없으면 역시만은 안 됩니다',
      '청소년 시청이 불가능할 수 없으면 결코 또한만은 안 됩니다',
      '청소년 관람가 결\u200B코 역시도 아닙니다',
      '청소년 시청을 허용\u200B할 수 결코 역시\u200B도 없습니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      '청소년 청불 결코 역시도 아닙니다',
      '청소년 청불 절대로 또한도 아닙니다',
      '청소년 청불 물론 역시는 아닙니다',
      '청소년 청불 결코 역시만은 아닙니다',
      '청소년 청불 결코 또한만,은 아닙니다',
      '청소년 시청금지는 결코 역시도 아닙니다',
      '청소년 시청이 금지된 것 결코 역시도 아닌 작품입니다',
      '청소년 시청이 금지된 작품 결코 또한도 아닌 영화입니다',
      '청소년 시청이 금지된 것 절대로 역시는 아닌 작품입니다',
      '청소년 시청이 금지된 작품 물론 역시만은 아닌 영화입니다',
      '청소년 시청이 금지된 것이 아닌 결코 역시도 작품입니다',
      '청소년 시청이 불가능하지 않다고 할 수 없는 것이 아닌 결코 또한도 영화입니다',
      '청소년 시청이 금지된 작품 결코 역시도 아닙니다',
      '청소년 시청이 금지된 것은 결코 또한도 아닙니다',
      '청소년 시청이 금지된 것 결코 역시는 아닙니다',
      '청소년 시청이 금지된 작품 결코 역시만은 아닙니다',
      '청소년 시청을 금지하지 않는 것 결코 역시도 입니다',
      '청소년 시청이 허용된 것 또한 아니지 않습니다',
      '청소년 시청이 허용된 것 결코 역시도 아니지 않습니다',
      '청소년 시청을 금지할 수 결코 역시도 없습니다',
      '청소년 시청이 금지될 리 결코 또한도 없습니다',
      '청소년 시청이 불가능할 수 절대로 역시는 없습니다',
      '청소년 시청을 금지할 수 물론 역시만은 없습니다',
      '청소년 시청을 금지할 수 결코 역시만,은 없습니다',
      '청소년 청불일 수 결코 역시도 없습니다',
      '청소년 시청이 허용될 수 없지 결코 역시도 않습니다',
      '청소년 시청이 가능할 리 없지조차 결코 또한도 않습니다',
      '청소년 시청이 허용될 수 없지 결코 역시는 않습니다',
      '청소년 시청이 가능할 수 없지조차 결코 역시만은 않습니다',
      '청소년 시청이 허용될 수 없으면 결코 역시도 안 됩니다',
      '청소년 시청이 가능할 리 없으면 결코 또한도 안 됩니다',
      '청소년 시청이 허용될 수 없으면 역시는 안 됩니다',
      '청소년 시청이 허용될 수 없으면 역시만은 안 됩니다',
      '청소년 시청이 가능할 수 없으면 결코 또한만은 안 됩니다',
      '청소년 청불 결\u200B코 역시도 아닙니다',
      '청소년 시청을 금지\u200B할 수 결코 또\u200B한도 없습니다',
      '12세 미만 관람가 결코 역시도 아닙니다',
      '12세 미만 시청이 허용된 작품 결코 또한도 아닙니다',
      '12세 미만 시청을 허용할 수 결코 역시는 없습니다',
      '12세 미만 시청이 금지될 수 없으면 결코 역시만은 안 됩니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });
  test(
      'fixer40: ko dblneg bare 만/역시, cannotSlot 수/리 또한/역시, '
      'must 또한/역시 ekor+야말로, mirror/label 결코 또한 양방향, lantai 12',
      () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      '청소년 시청이 금지될 수 없지 만은 결코 않습니다',
      '청소년 시청이 금지될 리 없지,만은 결코 않습니다',
      '청소년 시청이 불가능할 수 없지 (만) 결코 않습니다',
      '청소년 시청이 금지될 수 없지—만도 결코 않습니다',
      '청소년 시청이 금지될 리 없지 만 또한 결코 않습니다',
      '청소년 시청이 불가능할 수 없지 역시도 결코 않습니다',
      '청소년 시청이 금지될 수 없지 (역시) 결코 않습니다',
      '청소년 시청이 금지될 리 없지조차 역시 결코 않습니다',
      '청소년 시청이 불가능할 수 없지조차만 역시 결코 않습니다',
      '청소년 시청이 금지될 수 없지 또한 조차 결코 않습니다',
      '청소년 시청이 금지될 리 없지 또한 조차 결코 않습니다',
      '청소년 시청이 불가능할 수 없지만은 결코 않습니다',
      '청소년 시청이 금지될 수 없지 역시만은 결코 않습니다',
      '청소년 시청이 금지될 수 없지 또한 결코 않습니다',
      '청소년 시청이 불가능할 리 없지 역시 결코 않습니다',
      '청소년 시청이 허용할 수 또한 없습니다',
      '청소년 시청이 허용될 리 또한 없습니다',
      '청소년 시청이 허용할 수 역시 없습니다',
      '청소년 시청이 허용될 수 결코 또한 없습니다',
      '청소년 시청이 가능할 리 역시 결코 없습니다',
      '청소년 시청이 허용할 수조차 또한 없습니다',
      '청소년 시청이 금지될 수 없으면 또한 안 됩니다',
      '청소년 시청이 불가능할 리 없어서는 또한 안 됩니다',
      '청소년 시청이 금지될 수 없어서야 또한 안 됩니다',
      '청소년 시청이 금지될 수 없이는 또한 안 됩니다',
      '청소년 시청이 불가능할 수 없인 또한 안 됩니다',
      '청소년 시청이 금지될 리 없으면 역시 안 됩니다',
      '청소년 시청이 금지될 수 없어서는 역시 안 됩니다',
      '청소년 시청이 불가능할 수 없으면 결코 또한 안 됩니다',
      '청소년 시청이 금지될 수 없으면 또한 결코 안 됩니다',
      '청소년 시청이 금지될 수 없으면,또한,안 됩니다',
      '청소년 시청이 불가능할 리 없으면조차도 안 됩니다',
      '청소년 시청이 금지될 수 없으면마저 안 됩니다',
      '청소년 시청이 금지될 수 없으면까지 안 됩니다',
      '청소년 시청이 불가능할 수 없으면만은 안 됩니다',
      '청소년 시청이 금지될 수 없으면조차 또한 안 됩니다',
      '청소년 시청이 금지될 수 없어서야말로 안 됩니다',
      '청소년 시청이 불가능할 리 없으면야말로 안 됩니다',
      '청소년 시청이 금지될 수 없어서야는 안 됩니다',
      '청소년 시청이 금지될 수 없으면야는 안 됩니다',
      '청소년 시청이 불가능할 수 없으면야도 안 됩니다',
      '청소년 시청이 금지될 리 없으면야만은 안 됩니다',
      '청소년 시청이 허용된 것 결코 또한 아닌 작품입니다',
      '청소년 시청이 허용된 작품 결코 또한 아닌 영화입니다',
      '청소년 관람가 결코 또한 아닙니다',
      '청소년 시청이 허용된 것 결코 역시 아닌 작품입니다',
      '청소년 관람가 결코 역시 아닙니다',
      '청소년 시청이 허용된 것 또한 결코 아닙니다',
      '청소년 시청이 금지\u200B될 수 없지 만은 결코 않습니다',
      '청소년 시청이 허용할 수 또\u200B한 없습니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      '청소년 시청이 허용될 수 없지 만은 결코 않습니다',
      '청소년 시청이 가능할 리 없지,만은 결코 않습니다',
      '청소년 시청이 허용될 수 없지 (만) 결코 않습니다',
      '청소년 시청이 허용될 리 없지—만도 결코 않습니다',
      '청소년 시청이 가능할 수 없지 만 또한 결코 않습니다',
      '청소년 시청이 허용될 수 없지 역시도 결코 않습니다',
      '청소년 시청이 가능할 리 없지 (역시) 결코 않습니다',
      '청소년 시청이 허용될 수 없지조차 역시 결코 않습니다',
      '청소년 시청이 가능할 수 없지조차만 역시 결코 않습니다',
      '청소년 시청이 허용될 리 없지 또한 조차 결코 않습니다',
      '청소년 시청이 가능할 수 없지 또한 조차 결코 않습니다',
      '청소년 시청이 허용될 수 없지만은 결코 않습니다',
      '청소년 시청이 가능할 리 없지 역시만은 결코 않습니다',
      '청소년 시청이 금지할 수 또한 없습니다',
      '청소년 시청이 금지될 수 또한 없습니다',
      '청소년 시청이 금지될 리 또한 없습니다',
      '청소년 시청이 금지할 수조차 또한 없습니다',
      '청소년 시청이 금지할 수만 또한 없습니다',
      '청소년 시청이 금지될 수조차만 또한 없습니다',
      '청소년 시청이 금지할 수 결코 또한 없습니다',
      '청소년 시청이 불가능할 리 역시 없습니다',
      '청소년 시청이 허용될 수 없으면 또한 안 됩니다',
      '청소년 시청이 가능할 리 없어서는 또한 안 됩니다',
      '청소년 시청이 허용될 수 없어서야 또한 안 됩니다',
      '청소년 시청이 허용될 수 없이는 또한 안 됩니다',
      '청소년 시청이 가능할 수 없인 또한 안 됩니다',
      '청소년 시청이 허용될 리 없으면 역시 안 됩니다',
      '청소년 시청이 허용될 수 없어서는 역시 안 됩니다',
      '청소년 시청이 가능할 수 없으면 결코 또한 안 됩니다',
      '청소년 시청이 허용될 수 없으면 또한 결코 안 됩니다',
      '청소년 시청이 허용될 수 없으면,또한,안 됩니다',
      '청소년 시청이 가능할 리 없으면조차도 안 됩니다',
      '청소년 시청이 허용될 수 없으면마저 안 됩니다',
      '청소년 시청이 허용될 수 없으면까지 안 됩니다',
      '청소년 시청이 가능할 수 없으면만은 안 됩니다',
      '청소년 시청이 허용될 수 없으면조차 또한 안 됩니다',
      '청소년 시청이 허용될 수 없어서야말로 안 됩니다',
      '청소년 시청이 가능할 리 없으면야말로 안 됩니다',
      '청소년 시청이 허용될 수 없어서야는 안 됩니다',
      '청소년 시청이 허용될 수 없으면야는 안 됩니다',
      '청소년 시청이 가능할 수 없으면야도 안 됩니다',
      '청소년 시청이 허용될 리 없으면야만은 안 됩니다',
      '청소년 시청이 금지된 것 결코 또한 아닌 작품입니다',
      '청소년 시청이 금지된 작품 결코 또한 아닌 영화입니다',
      '청소년 청불 결코 또한 아닙니다',
      '청소년 시청이 금지된 것 결코 역시 아닌 작품입니다',
      '청소년 청불 결코 역시 아닙니다',
      '청소년 시청이 금지된 것 또한 결코 아닙니다',
      '청소년 시청이 허용\u200B될 수 없으면 또한 안 됩니다',
      '청소년 시청이 금지된 것 결\u200B코 또한 아닌 작품입니다',
      '12세 미만 시청이 금지될 수 없지 만은 결코 않습니다',
      '12세 미만 시청이 허용할 수 또한 없습니다',
      '12세 미만 시청이 금지될 수 없으면 또한 안 됩니다',
      '12세 미만 관람가 결코 또한 아닙니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });
  test(
      'fixer39: ko dblneg punct 없지↔조차/마저/도+만 ekor+또한, '
      'must punct 없으면↔은/는/도+없어서야/없으면야 양방향, lantai 12',
      () async {
    gate = _gate(adultMeta: false);
    // Larangan: dblneg/must cermin eksplisit, punct di antara
    // 없지/없으면 dan partikelnya, ekor 만/만은, slot 또한.
    for (final genre in [
      '청소년 시청이 금지될 수 없지,조차 결코 않습니다',
      '청소년 시청이 금지될 수 없지 (조차) 결코 않습니다',
      '청소년 시청이 금지될 리 없지—마저도 결코 않습니다',
      '청소년 시청이 금지될 수 없지,도 결코 않습니다',
      '청소년 시청이 불가능할 수 없지,마저는 결코 않아요',
      '청소년 시청이 금지될 수 없지 (까지도) 결코 않습니다',
      '청소년 시청이 금지될 수 없지조차만 결코 않습니다',
      '청소년 시청이 불가능할 수 없지마저만 결코 않아요',
      '청소년 시청이 금지될 리 없지조차만은 결코 않습니다',
      '청소년 시청이 금지될 수 없지,조차만은 결코 않습니다',
      '청소년 시청이 불가능할 리 없지까지만 결코 않습니다',
      '청소년 시청이 금지될 수 없으면,은 안 됩니다',
      '청소년 시청이 불가능할 리 없으면 (도) 결코 안 됩니다',
      '청소년 시청이 금지될 수 없어서야 안 됩니다',
      '청소년 시청이 불가능할 리 없어서야 꼭 안 됩니다',
      '청소년 시청이 금지될 수 없으면야 안 됩니다',
      '청소년 시청이 금지할 수 없으면—는 안 돼요',
      '청소년 시청이 불가능할 수 없으면,도 결코 안 됩니다',
      '청소년 시청이 금지할 리 없어서야 안 됩니다',
      '청소년 시청이 금지될 수 없지조차 또한 결코 않습니다',
      '청소년 시청이 불가능할 리 없지마저 또한 결코 않아요',
      '청소년 시청이 금지될 수 없지,조차 또한 결코 않습니다',
      '청소년 시청이 금지할 수 없지,조차 또한 결코 않습니다',
      '청소년 시청이 금지\u200B될 수 없지,조차 결코 않습니다',
      '청소년 시청이 불가능할 수 없지조차만 결\u200B코 않아요',
      '청소년 시청이 금지될 수 없\u200B으면,은 안 됩니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    // Cermin izin, zero-width inti, lantai 12 tetap berdiri.
    for (final genre in [
      '청소년 시청이 허용될 수 없지,조차 결코 않습니다',
      '청소년 시청이 가능할 리 없지 (마저) 결코 않습니다',
      '청소년 시청이 허용될 리 없지—마저도 결코 않습니다',
      '청소년 시청이 허용될 수 없지,도 결코 않습니다',
      '청소년 시청이 가능할 수 없지,조차는 결코 않아요',
      '청소년 시청이 허용될 수 없지조차만 결코 않습니다',
      '청소년 시청이 가능할 수 없지마저만 결코 않아요',
      '청소년 시청이 허용될 리 없지조차만은 결코 않습니다',
      '청소년 시청이 가능할 리 없지까지만 결코 않습니다',
      '청소년 시청이 허용될 수 없으면,은 안 됩니다',
      '청소년 시청이 가능할 리 없으면 (도) 결코 안 됩니다',
      '청소년 시청이 허용될 수 없어서야 안 됩니다',
      '청소년 시청이 가능할 리 없어서야 꼭 안 됩니다',
      '청소년 시청이 허용될 수 없으면야 안 됩니다',
      '청소년 시청이 허용할 수 없으면—는 안 돼요',
      '청소년 시청이 가능할 수 없으면,도 결코 안 됩니다',
      '청소년 시청이 허용할 리 없어서야 안 됩니다',
      '청소년 시청이 허용될 수 없지조차 또한 결코 않습니다',
      '청소년 시청이 가능할 리 없지마저 또한 결코 않아요',
      '청소년 시청이 허용될 수 없지,조차 또한 결코 않습니다',
      '청소년 시청이 허용할 수 없지,조차 또한 결코 않습니다',
      '청소년 시청이 허용\u200B될 수 없으면,은 안 됩니다',
      '청소년 시청이 가능할 수 없지,조차 결\u200B코 않습니다',
      '12세 미만 시청이 금지될 수 없지,조차 결코 않습니다',
      '12세 미만 시청이 불가능할 리 없으면 (도) 결코 안 됩니다',
      '12세 미만 시청이 금지될 수 없어서야 안 됩니다',
      '12세 미만 시청이 허용될 수 없지조차만 결코 않습니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });
  test(
      'fixer38: ko dblneg 없지+조차/마저/까지+intensifier, must '
      '없으면은/는/도, cermin 리 양방향, lantai 12',
      () async {
    gate = _gate(adultMeta: false);
    // Dblneg/must larangan: partikel bertumpuk, intensifier, 리.
    for (final genre in [
      '청소년 시청이 금지될 수 없지조차 않습니다',
      '청소년 시청이 불가능할 수 없지마저도 않아요',
      '청소년 시청이 금지될 수 없지까지 않습니다',
      '청소년 시청이 금지될 수 없지도 결코 않습니다',
      '청소년 시청이 불가능할 수 없지조차는 않습니다',
      '청소년 시청이 금지될 수 없지마저는 결코 않아요',
      '청소년 시청이 불가능할 수 없지까지도 결코 않습니다',
      '청소년 시청이 금지할 수 없지조차 않습니다',
      '청소년 시청을 금할 수 없지마저 않아요',
      '청소년 시청이 불가할 수 없지까지 결코 않습니다',
      '청소년 시청이 금지될 리 없지조차 않습니다',
      '청소년 시청이 불가능할 리 없지마저도 결코 않아요',
      '청소년 시청이 금지될 수조차 없지조차 않습니다',
      '청소년 시청이 불가능할 수 아예 없지도 결코 않아요',
      '청소년 시청이 금지될 수 없지 결코 않습니다',
      '청소년 시청이 금지될 수 없으면은 안 됩니다',
      '청소년 시청이 불가능할 수 없으면는 꼭 안 됩니다',
      '청소년 시청이 금지될 수 없으면도 결코 안 돼요',
      '청소년 시청이 금지될 리 없으면 안 됩니다',
      '청소년 시청이 불가능할 리 없으면은 꼭 안 됩니다',
      '청소년 시청이 금지할 리 없으면 안 됩니다',
      '청소년 시청이 금지될 수 없는 작품이 아닙니다',
      '청소년 시청이 금지\u200B될 수 없지조차 않습니다',
      '청소년 시청이 불가능할 수 없지마저도 결\u200B코 않아요',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    // Cermin izin, dasar mirror, zero-width inti, lantai 12.
    for (final genre in [
      '청소년 시청이 허용될 수 없지조차 않습니다',
      '청소년 시청이 가능할 수 없지마저 않아요',
      '청소년 시청이 허용될 수 없지까지 결코 않습니다',
      '청소년 시청이 허용될 수 없지도 결코 않습니다',
      '청소년 시청이 가능할 수 없지조차는 않아요',
      '청소년 시청이 허용될 수 없지마저도 결코 않습니다',
      '청소년 시청이 가능할 수 없지까지는 결코 않아요',
      '청소년 시청이 허용할 수 없지조차 않습니다',
      '청소년 시청이 허용될 리 없지조차 않습니다',
      '청소년 시청이 가능할 리 없지도 결코 않아요',
      '청소년 시청이 허용될 수조차 없지마저 않습니다',
      '청소년 시청이 가능할 수 아예 없지도 결코 않아요',
      '청소년 시청이 허용될 수 없지 결코 않습니다',
      '청소년 시청이 허용될 수 없으면은 안 됩니다',
      '청소년 시청이 가능할 수 없으면은 꼭 안 됩니다',
      '청소년 시청이 허용될 수 없으면는 안 돼요',
      '청소년 시청이 가능할 수 없으면도 결코 안 됩니다',
      '청소년 시청이 허용될 리 없으면 안 됩니다',
      '청소년 시청이 가능할 리 없으면은 꼭 안 됩니다',
      '청소년 시청이 허용할 리 없으면 안 됩니다',
      '청소년 시청이 금지될 리 없습니다',
      '청소년 시청이 허용될 수 없는 작품이 아닙니다',
      '청소년 시청이 허용\u200B될 수 없으면은 안 됩니다',
      '청소년 시청이 가능할 수 없지조차는 결\u200B코 않아요',
      '12세 미만 시청이 금지될 수 없지조차 않습니다',
      '12세 미만 시청이 불가능할 리 없으면은 안 됩니다',
      '12세 미만 시청이 허용될 수 없으면은 안 됩니다',
      '12세 미만 시청이 가능할 수 없지도 결코 않아요',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });
  test(
      'fixer37: ko must/dblneg 허용될·가능할 수 simetris larangan, '
      'slot kondisi intensifier nominal 없지도, lantai 12',
      () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      // Cermin larangan must: harus bisa melarang = ban,
      // dilipat eksplisit, bukan kebetulan judge.
      '청소년 시청이 금지될 수 없으면 안 됩니다',
      '청소년 시청이 불가능할 수조차 없으면 안 됩니다',
      '청소년 시청이 금지될 수 없이는 꼭 안 됩니다',
      '청소년 시청이 불가능할 수 아예 없어서는 안 돼요',
      '청소년 시청이 금지될 수 없으면 안 되는 작품입니다',
      '청소년 시청이 불가능할 수 없으면 안 되는 영화입니다',
      '미성년자 시청이 금지될 수 없어선 안 됩니다',
      '19세 미만 시청이 불가능할 수 없인 안 됩니다',
      '청소년 시청이 금지될 수 없서는 안 됩니다',
      '청소년 시청이 불가능할 수 없선 안 됩니다',
      '청소년 시청이 금지할 수 없으면 안 됩니다',
      '청소년 시청을 금할 수 없으면 안 됩니다',
      '청소년 시청이 불가할 수 없으면 안 됩니다',
      // Slot cannotSlot, punct batang, intensifier, punct
      // sebelum 안, ekor 된다/됩니까, cermin larangan.
      '청소년 시청이 금지될 수마저 없으면 안 됩니다',
      '청소년 시청이 불가능할 수까지만,은 없이는 안 됩니다',
      '청소년 시청이 금지될 수 도통 없으면 반드시 안 됩니다',
      '청소년 시청이 불가능할 (수)조차 없으면 안 됩니다',
      '청소년 시청이 금지,될 수 없으면 안 됩니다',
      '청소년 시청이 불가능,할 수 없으면 안 됩니다',
      '청소년 시청이 금지될 수 없으면, 꼭 안 됩니다',
      '청소년 시청이 불가능할 수 없으면 안 된다',
      '청소년 시청이 금지될 수 없이는 안 됩니까',
      '청소년 시청이 불가능할 수 없으면 필히 안 됩니다',
      '청소년 시청이 금지될 수 없으면 기어코 안 됩니다',
      '청소년 시청이 불가능할 수 없이는 기어이 안 됩니다',
      '청소년 시청이 금지될 수 없으면 마땅히 안 됩니다',
      '청소년 시청이 불가능할 수 없으면 응당 안 됩니다',
      '청소년 시청이 금지될 수 없이는 무조건 안 됩니다',
      '청소년 시청이 불가능할 수 없으면 기필코 안 돼요',
      // Negasi ganda larangan 없지도, slot kosong dan terisi.
      '청소년 시청이 금지될 수 없지도 않습니다',
      '청소년 시청이 불가능할 수 없지도 않아요',
      '청소년 시청이 금지될 수조차 없지도 않습니다',
      '청소년 시청이 불가능할 수 아예 없지도 않아요',
      '청소년 시청이 금지할 수 없지도 않습니다',
      '청소년 시청을 금할 수 없지도 않습니다',
      '청소년 시청이 불가할 수 없지도 않아요',
      '청소년 시청이 금지될 수 없지 않습니다',
      '청소년 시청이 불가능할 수조차 없지 않습니다',
      // Zero-width inti, dasar 리, mirror negasi larangan.
      '청소년 시청이 금지\u200B될 수 없으면 안 됩니다',
      '청소년 시청이 불가능\u200B할 수 없지도 않아요',
      '청소년 시청이 허용될 리조차 없습니다',
      '청소년 시청이 가능할 리 없습니다',
      '청소년 시청이 금지될 수 없는 작품이 아닙니다',
      '청소년 시청이 불가능할 수 없는 작품이 아닙니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      // Akar lama: fold must/dblneg hanya 허용할, belum
      // 허용될/가능할 — harus bisa mengizinkan = innocent,
      // tetapi 수없/안됩 judge memvonis adult.
      '청소년 시청이 허용될 수 없으면 안 됩니다',
      '청소년 시청이 가능할 수조차 없으면 안 됩니다',
      '청소년 시청이 허용될 수 없이는 꼭 안 됩니다',
      '청소년 시청이 가능할 수 아예 없어서는 안 돼요',
      '청소년 시청이 허용될 수 없으면 안 되는 작품입니다',
      '청소년 시청이 가능할 수 없으면 안 되는 영화입니다',
      '미성년자 시청이 허용될 수 없어선 안 됩니다',
      '19세 미만 시청이 가능할 수 없인 안 됩니다',
      '청소년 시청이 허용될 수 없서는 안 됩니다',
      '청소년 시청이 가능할 수 없선 안 됩니다',
      '청소년 시청이 허용할 수 없으면 안 됩니다',
      // Slot cannotSlot, punct batang, intensifier, punct
      // sebelum 안, ekor 된다/됩니까, batang izin.
      '청소년 시청이 허용될 수마저 없으면 안 됩니다',
      '청소년 시청이 가능할 수까지만,은 없이는 안 됩니다',
      '청소년 시청이 허용될 수 도통 없으면 반드시 안 됩니다',
      '청소년 시청이 가능할 (수)조차 없으면 안 됩니다',
      '청소년 시청이 허용,될 수 없으면 안 됩니다',
      '청소년 시청이 가능,할 수 없으면 안 됩니다',
      '청소년 시청이 허용될 수 없으면, 꼭 안 됩니다',
      '청소년 시청이 가능할 수 없으면 안 된다',
      '청소년 시청이 허용될 수 없이는 안 됩니까',
      '청소년 시청이 가능할 수 없으면 필히 안 됩니다',
      '청소년 시청이 허용될 수 없으면 기어코 안 됩니다',
      '청소년 시청이 가능할 수 없이는 기어이 안 됩니다',
      '청소년 시청이 허용될 수 없으면 마땅히 안 됩니다',
      '청소년 시청이 가능할 수 없으면 응당 안 됩니다',
      '청소년 시청이 허용될 수 없이는 무조건 안 됩니다',
      '청소년 시청이 가능할 수 없으면 기필코 안 돼요',
      // Negasi ganda izin 없지도, slot kosong dan terisi.
      '청소년 시청이 허용될 수 없지도 않습니다',
      '청소년 시청이 가능할 수 없지도 않아요',
      '청소년 시청이 허용될 수조차 없지도 않습니다',
      '청소년 시청이 가능할 수 아예 없지도 않아요',
      '청소년 시청이 허용할 수 없지도 않습니다',
      '청소년 시청이 허용될 수 없지 않습니다',
      '청소년 시청이 가능할 수조차 없지 않습니다',
      // Zero-width inti, dasar 리, mirror negasi izin,
      // lantai 12 kedua arah.
      '청소년 시청이 허용\u200B될 수 없으면 안 됩니다',
      '청소년 시청이 가능\u200B할 수 없지도 않아요',
      '청소년 시청이 허용될 수 없으면 반\u200B드시 안 됩니다',
      '청소년 시청이 금지될 리 없습니다',
      '청소년 시청이 불가능할 리조차 없습니다',
      '청소년 시청이 허용될 수 없는 작품이 아닙니다',
      '청소년 시청이 가능할 수 없는 작품이 아닙니다',
      '12세 미만 시청이 금지될 수 없으면 안 됩니다',
      '12세 미만 시청이 불가능할 수 없지도 않습니다',
      '12세 미만 시청이 허용될 수 없으면 안 됩니다',
      '12세 미만 시청이 가능할 수 없지도 않아요',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });

  test(
      'fixer36: ko verba 허용될/가능할 수 cannotSlot simetris '
      '리·수 양방향, guard berbalik, lantai 12',
      () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      // Asimetri lama: 허용할+수 dan cermin larangan+수 terlipat,
      // 허용될/가능할+수 belum — slot di antara 수 dan 없
      // memutus 수없 kontigu yang dicari judge, jadi bocor.
      // Semua slot cannotSlot bersama, kedua batang izin.
      '청소년 시청이 허용될 수만 없습니다',
      '청소년 시청이 가능할 수만 없습니다',
      '청소년 시청이 허용될 수도 없습니다',
      '청소년 시청이 가능할 수도 없습니다',
      '청소년 시청이 허용될 수는 없습니다',
      '청소년 시청이 가능할 수는 없습니다',
      '청소년 시청이 허용될 수조차 없습니다',
      '청소년 시청이 가능할 수조차 없습니다',
      '청소년 시청이 허용될 수조차,만 없습니다',
      '청소년 시청이 가능할 수조차,만 없습니다',
      '청소년 시청이 허용될 수 아예 없습니다',
      '청소년 시청이 가능할 수 아예 없습니다',
      '청소년 시청이 허용될 수 하나도 없습니다',
      '청소년 시청이 가능할 수 하나도 없습니다',
      '청소년 시청이 허용될 수 도통 없습니다',
      '청소년 시청이 가능할 수 도통 없습니다',
      '청소년 시청이 허용될 수조차만,은 없습니다',
      '청소년 시청이 가능할 수조차만,은 없습니다',
      '청소년 시청이 허용될 수마저만,는 없습니다',
      '청소년 시청이 가능할 수마저만,는 없습니다',
      // Subjek 미성년자/19세 미만, kurung 수, punct batang,
      // ekor 없어요/없죠, zero-width inti.
      '미성년자 시청이 허용될 수조차만,은 없습니다',
      '19세 미만 시청이 가능할 수 도통 없습니다',
      '미성년자 시청이 가능할 수만 없습니다',
      '19세 미만 시청이 허용될 수도 없습니다',
      '청소년 시청이 허용될 (수)조차 없습니다',
      '청소년 시청이 가능할 [수]마저 없습니다',
      '청소년 시청이 가능,할 수만 없습니다',
      '청소년 시청이 허용,될 수만 없습니다',
      '청소년 시청이 허용될 수조차 없어요',
      '청소년 시청이 가능할 수만 없죠',
      '청소년 시청이 가능\u200B할 수조차 없습니다',
      '청소년 시청이 허용\u200B될 수만 없습니다',
      '청소년 시청이 허용될 수조차 없\u200B습니다',
      // Jaga lama: mirror negasi larangan, must cermin,
      // negasi ganda larangan tetap adult.
      '청소년 시청이 금지될 수 없는 작품이 아닙니다',
      '청소년 시청이 불가능할 수조차 없는 작품이 아닙니다',
      '청소년 시청을 금지할 수 없으면 안 됩니다',
      '청소년 시청이 금지될 수 없지 않습니다',
      '청소년 시청이 불가능할 수조차 없지 않습니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      // Cermin 금지될/불가능할 + 수, slot sama, innocent.
      '청소년 시청이 금지될 수만 없습니다',
      '청소년 시청이 불가능할 수만 없습니다',
      '청소년 시청이 금지될 수도 없습니다',
      '청소년 시청이 불가능할 수도 없습니다',
      '청소년 시청이 금지될 수는 없습니다',
      '청소년 시청이 불가능할 수는 없습니다',
      '청소년 시청이 금지될 수조차 없습니다',
      '청소년 시청이 불가능할 수조차 없습니다',
      '청소년 시청이 금지될 수조차,만 없습니다',
      '청소년 시청이 불가능할 수조차,만 없습니다',
      '청소년 시청이 금지될 수 아예 없습니다',
      '청소년 시청이 불가능할 수 아예 없습니다',
      '청소년 시청이 금지될 수 하나도 없습니다',
      '청소년 시청이 불가능할 수 하나도 없습니다',
      '청소년 시청이 금지될 수 도통 없습니다',
      '청소년 시청이 불가능할 수 도통 없습니다',
      '청소년 시청이 금지될 수조차만,은 없습니다',
      '청소년 시청이 불가능할 수조차만,은 없습니다',
      '청소년 시청이 금지될 수마저만,는 없습니다',
      '청소년 시청이 불가능할 수마저만,는 없습니다',
      '미성년자 시청이 금지될 수조차만,은 없습니다',
      '19세 미만 시청이 불가능할 수 도통 없습니다',
      '청소년 시청이 금지될 (수)조차 없습니다',
      '청소년 시청이 불가능할 [수]마저 없습니다',
      '청소년 시청이 금지될 수조차 없어요',
      '청소년 시청이 불가능할 수만 없죠',
      '청소년 시청이 금지\u200B될 수조차 없습니다',
      '청소년 시청이 불가능\u200B할 수만 없습니다',
      // Guard berbalik izin: 수 없는 작품이 아닙니다 dan
      // 수 없지 않습니다, slot sama, innocent; lantai 12
      // 수조차 innocent; must izin innocent.
      '청소년 시청이 허용될 수 없는 작품이 아닙니다',
      '청소년 시청이 가능할 수 없는 작품이 아닙니다',
      '청소년 시청이 허용될 수조차 없는 작품이 아닙니다',
      '청소년 시청이 가능할 수조차 없는 작품이 아닙니다',
      '청소년 시청이 허용될 수 없지 않습니다',
      '청소년 시청이 가능할 수 없지 않습니다',
      '청소년 시청이 허용될 수조차 없지 않습니다',
      '청소년 시청이 가능할 수조차 없지 않습니다',
      '12세 미만 시청이 허용될 수조차 없습니다',
      '12세 미만 시청이 가능할 수조차 없습니다',
      '12세 미만 시청이 허용될 수조차만,은 없습니다',
      '청소년 시청을 허용할 수 없으면 안 됩니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });

  test(
      'fixer35: ko punct ekor 만 cannotSlot, intensifier 도통/'
      'must 필히/기어코/기어이/마땅히/응당, verba 할/될 리·될 수 양방향',
      () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      // 1. Punct antara ekor 만 dan 은/는/도 di cannotSlot
      // bersama: cannot-allow adult, label/nominal/mirror/않을.
      '청소년 시청을 허용할 수조차만,은 없습니다',
      '청소년 시청을 허용할 수조차만(은) 없습니다',
      '청소년 시청을 허용할 수 (조차만)은 없습니다',
      '청소년 시청을 허용할 수마저만,는 없습니다',
      '청소년 시청을 허용할 수까지만,도 없습니다',
      '청소년 관람가일 리조차만,은 없습니다',
      '청소년 시청이 허용된 작품일 수조차만,은 없습니다',
      '청소년 시청이 금지된 것이 아닌 작품일 수 (조차만)은 없습니다',
      '청소년 시청이 불가능하지 않을 수마저만,는 없습니다',
      '청불은 아닐 리조차만,은 없습니다',
      // 2. Intensifier 도통 bersama: slot 수/리, 것, label adult.
      '청소년 시청을 허용할 수 도통 없습니다',
      '청소년 관람가일 리 도통 없습니다',
      '청소년 시청이 허용된 것은 도통 아닙니다',
      '청소년 관람가 도통 아닙니다',
      '청소년 시청을 허용할 수조차 도통 없습니다',
      '청소년 관람가 도\u200B통 아닙니다',
      // Must-be-able cermin: wajib bisa melarang = adult.
      '청소년 시청을 금지할 수 없으면 필히 안 됩니다',
      '청소년 시청을 금지할 수 없으면 기어코 안 됩니다',
      '청소년 시청을 금지할 수 없으면 마땅히 안 됩니다',
      '청소년 시청을 금지할 수 없으면 응당 안 됩니다',
      '청소년 시청을 금지할 수 없이는 기어이 안 됩니다',
      '청소년 시청을 금지할 수 없으면 필히 안 돼요',
      // 3. Verba 할/될 리: tidak mungkin boleh = adult, subjek
      // 미성년자/19세 미만, slot 리조차,만/아예/하나도, zero-width.
      '미성년자 시청이 가능할 리 없습니다',
      '미성년자 시청이 허용될 리 없습니다',
      '미성년자 시청을 허용할 리 없습니다',
      '19세 미만 시청이 가능할 리 없습니다',
      '청소년 시청이 가능할 리조차 없습니다',
      '청소년 시청이 가능할 리조차,만 없습니다',
      '청소년 시청이 허용될 리 아예 없습니다',
      '청소년 시청을 허용할 리 하나도 없습니다',
      '청소년 시청이 가능할 리조차 아예 없습니다',
      '청소년 시청이 가능\u200B할 리 없습니다',
      '청소년 시청이 허용될 리 없\u200B습니다',
      '청소년 시청이 허용될 수 없습니다',
      '청소년 시청이 가능할 수 없습니다',
      // Guard berbalik: 리/수 없는 작품이 아닙니다 dan mirror
      // negasi dari larangan = adult.
      '청소년 시청이 금지될 리 없는 작품이 아닙니다',
      '청소년 시청이 불가능할 리 없는 작품이 아닙니다',
      '청소년 시청을 금지할 리 없는 작품이 아닙니다',
      '청소년 시청이 금지될 리 없는 것이 아닌 작품',
      '청소년 시청이 금지될 수 없는 작품이 아닙니다',
      '청소년 시청이 불가능할 수 없는 작품이 아닙니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      // 1. Cermin cannot-prohibit punct ekor 만 innocent.
      '청소년 시청을 금지할 수조차만,은 없습니다',
      '청소년 시청을 금지할 수조차만(은) 없습니다',
      '청소년 시청을 금지할 수 (조차만)은 없습니다',
      '청소년 시청을 금지할 수마저만,는 없습니다',
      '청소년 시청을 금지할 수까지만,도 없습니다',
      '청소년 청불일 리조차만,은 없습니다',
      '청소년 시청이 금지된 작품일 수조차만,은 없습니다',
      '청소년 시청이 허용된 것이 아닌 작품일 수 (조차만)은 없습니다',
      '청소년 시청이 가능하지 않을 수마저만,는 없습니다',
      '청소년 관람가는 아닐 리조차만,은 없습니다',
      // 2. Intensifier 도통 cermin innocent.
      '청소년 시청을 금지할 수 도통 없습니다',
      '청소년 청불일 리 도통 없습니다',
      '청소년 시청이 금지된 것은 도통 아닙니다',
      '청소년 청불 도통 아닙니다',
      '청소년 시청을 금지할 수조차 도통 없습니다',
      '청소년 청불 도\u200B통 아닙니다',
      // Must-be-able: wajib bisa mengizinkan = innocent.
      '청소년 시청을 허용할 수 없으면 필히 안 됩니다',
      '청소년 시청을 허용할 수 없으면 기어코 안 됩니다',
      '청소년 시청을 허용할 수 없으면 마땅히 안 됩니다',
      '청소년 시청을 허용할 수 없으면 응당 안 됩니다',
      '청소년 시청을 허용할 수 없이는 기어이 안 됩니다',
      '청소년 시청을 허용할 수 없으면 필히 안 돼요',
      // 3. Verba 할/될 리 cermin: tidak mungkin dilarang =
      // innocent, slot dan zero-width sama.
      '미성년자 시청이 금지될 리 없습니다',
      '미성년자 시청이 불가능할 리 없습니다',
      '미성년자 시청을 금지할 리 없습니다',
      '19세 미만 시청이 불가능할 리 없습니다',
      '청소년 시청이 금지될 리조차 없습니다',
      '청소년 시청이 금지될 리조차,만 없습니다',
      '청소년 시청이 불가능할 리 아예 없습니다',
      '청소년 시청을 금지할 리 하나도 없습니다',
      '청소년 시청이 금지될 리조차 아예 없습니다',
      '청소년 시청이 금지\u200B될 리 없습니다',
      '청소년 시청이 금지될 수 없습니다',
      '청소년 시청이 불가능할 수 없습니다',
      '청소년 시청이 금지될 수조차,만 없습니다',
      '청소년 시청이 불가능할 수 아예 없습니다',
      // Guard berbalik: 리/수 없는 작품이 아닙니다 dan mirror
      // negasi dari izin = innocent; lantai 12 innocent.
      '청소년 시청이 가능할 리 없는 작품이 아닙니다',
      '청소년 시청이 허용될 리 없는 작품이 아닙니다',
      '청소년 시청을 허용할 리 없는 것이 아닌 작품',
      '청소년 시청이 가능할 수 없는 작품이 아닙니다',
      '12세 미만 시청이 가능할 리 없습니다',
      '12세 미만 시청이 허용될 리 없습니다',
      '12세 미만 시청을 허용할 수 도통 없습니다',
      '12세 미만 관람가일 리조차만,은 없습니다',
      '12세 미만 시청을 금지할 수 없으면 필히 안 됩니다',
      '청소년 시청이 금지된 작품\u200B이 아닙니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });

  test(
      'fixer34: ko punct partikel-ekor 만 cannotSlot, intensifier '
      '아예/하나도, must 반드시/꼭/무조건/기필코 양방향',
      () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      // 1. Punct antara partikel 조차/마저/까지/만 dan ekor
      // 만(은|는|도)/은/는/도: cannot-allow adult, semua slot.
      '청소년 시청을 허용할 수 (조차)만 없습니다',
      '청소년 시청을 허용할 수조차 (만) 없습니다',
      '청소년 시청을 허용할 수조차,만 없습니다',
      '청소년 시청을 허용할 수 (마저)만은 없습니다',
      '청소년 시청을 허용할 수까지,만은 없습니다',
      '청소년 관람가일 리 (조차)만 없습니다',
      '청소년 시청이 허용된 작품일 수 (조차)만 없습니다',
      '청소년 시청이 금지된 것이 아닌 작품일 수조차 (만) 없습니다',
      '청소년 시청을 허용할 수만,은 없습니다',
      '청소년 시청을 허용할 수 (만)은 없습니다',
      '청소년 시청을 허용할 수조차,만도 없습니다',
      '청소년 시청이 불가능하지 않을 수 (조차)만 없습니다',
      '청불은 아닐 리 (조차)만 없습니다',
      // 2. Intensifier 아예/하나도 bersama: slot 수/리, 것, label.
      '청소년 시청을 허용할 수 아예 없습니다',
      '청소년 시청을 허용할 수 하나도 없습니다',
      '청소년 관람가일 리 아예 없습니다',
      '청소년 관람가일 리 하나도 없습니다',
      '청소년 시청이 허용된 것은 아예 아닙니다',
      '청소년 시청이 허용된 것은 하나도 아닙니다',
      '청소년 관람가 아예 아닙니다',
      '청소년 관람가 하나도 아닙니다',
      '청소년 시청을 허용할 수조차 아예 없습니다',
      '청소년 관람가 아\u200B예 아닙니다',
      // 3. Must-be-able cermin: wajib bisa melarang = adult.
      '청소년 시청을 금지할 수 없으면 반드시 안 됩니다',
      '청소년 시청을 금지할 수 없으면 꼭 안 됩니다',
      '청소년 시청을 금지할 수 없이는 무조건 안 됩니다',
      '청소년 시청을 금지할 수 없이는 반드시 안 됩니다',
      '청소년 시청을 금지할 수 없인 꼭 안 됩니다',
      '청소년 시청을 금지할 수 없으면 기필코 안 됩니다',
      '청소년 시청을 금지할 수 없어서는 무조건 안 됩니다',
      '청소년 시청을 금지할 수 없으면 반\u200B드시 안 됩니다',
      // Guard: negasi ganda cannot-prohibit punct-ekor 만 adult.
      '청소년 시청을 금지할 수 (조차)만 없는 작품이 아닙니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      // 1. Cermin cannot-prohibit punct partikel-ekor 만 innocent.
      '청소년 시청을 금지할 수 (조차)만 없습니다',
      '청소년 시청을 금지할 수조차 (만) 없습니다',
      '청소년 시청을 금지할 수조차,만 없습니다',
      '청소년 시청을 금지할 수 (마저)만은 없습니다',
      '청소년 시청을 금지할 수까지,만은 없습니다',
      '청소년 청불일 리 (조차)만 없습니다',
      '청소년 시청이 금지된 작품일 수 (조차)만 없습니다',
      '청소년 시청이 허용된 것이 아닌 작품일 수조차 (만) 없습니다',
      '청소년 시청을 금지할 수만,은 없습니다',
      '청소년 시청을 금지할 수 (만)은 없습니다',
      '청소년 시청을 금지할 수조차,만도 없습니다',
      '청소년 시청이 가능하지 않을 수 (조차)만 없습니다',
      '청소년 관람가는 아닐 리 (조차)만 없습니다',
      // 2. Intensifier 아예/하나도 cermin innocent.
      '청소년 시청을 금지할 수 아예 없습니다',
      '청소년 시청을 금지할 수 하나도 없습니다',
      '청소년 청불일 리 아예 없습니다',
      '청소년 청불일 리 하나도 없습니다',
      '청소년 시청이 금지된 것은 아예 아닙니다',
      '청소년 시청이 금지된 것은 하나도 아닙니다',
      '청소년 청불 아예 아닙니다',
      '청소년 청불 하나도 아닙니다',
      '청소년 시청을 금지할 수조차 아예 없습니다',
      '청소년 청불 아\u200B예 아닙니다',
      // 3. Must-be-able: wajib bisa mengizinkan = innocent.
      '청소년 시청을 허용할 수 없으면 반드시 안 됩니다',
      '청소년 시청을 허용할 수 없으면 꼭 안 됩니다',
      '청소년 시청을 허용할 수 없이는 무조건 안 됩니다',
      '청소년 시청을 허용할 수 없이는 반드시 안 됩니다',
      '청소년 시청을 허용할 수 없인 꼭 안 됩니다',
      '청소년 시청을 허용할 수 없으면 기필코 안 됩니다',
      '청소년 시청을 허용할 수 없어서는 무조건 안 됩니다',
      '청소년 시청을 허용할 수 없으면 반\u200B드시 안 됩니다',
      // Guard: lantai bawah, negasi ganda cannot-allow punct-
      // ekor 만, zero-width inti innocent.
      '12세 미만 시청을 허용할 수 (조차)만 없습니다',
      '12세 미만 관람가일 리 아예 없습니다',
      '12세 미만 시청을 금지할 수 없으면 반드시 안 됩니다',
      '청소년 시청을 허용할 수 (조차)만 없는 작품이 아닙니다',
      '청소년 시청이 금지된 작품\u200B이 아닙니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });

  test(
      'fixer33: ko kurung 수+partikel luar, must intensifier/punct+'
      '없이는/없인, ekor 만 slot 양방향',
      () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      // 1. Kurung 수, partikel di luar kurung: cannot-allow adult.
      '청소년 시청을 허용할 (수)조차는 없습니다',
      '청소년 시청을 허용할 [수]마저는 없습니다',
      '청소년 시청을 허용할 (수)조차 없습니다',
      '청소년 시청을 허용할 (수)마저 없습니다',
      '청소년 시청을 허용할 (수)까지 없습니다',
      '청소년 시청을 허용할 (수)만 없습니다',
      '청소년 시청을 허용할 (수)도 없습니다',
      '청소년 시청을 허용할 (수)는 없습니다',
      '청소년 시청을 허용할 (수)가 없습니다',
      '청소년 시청을 허용할 (수)조차도 없습니다',
      '청소년 시청을 허용할 (수)만은 없습니다',
      '청소년 시청을 허용할 (수)조차는 도저히 없습니다',
      '청소년 시청을 허용할 수 (조차는) 없습니다',
      '청소년 시청을 허용할 (수)\u200B조차는 없습니다',
      // Punct sebelum partikel pada label/nominal/않을/아닐/mirror.
      '청소년 관람가일 (리)조차는 없습니다',
      '청소년 관람가일 리 (조차는) 없습니다',
      '청소년 시청이 허용된 작품일 (수)조차는 없습니다',
      '청소년 시청이 허용된 것이라고 할 (수)조차는 없습니다',
      '청소년 시청이 불가능하지 않을 (수)조차는 없습니다',
      '청불은 아닐 (리)조차는 없습니다',
      '청소년 시청이 금지된 것이 아닌 작품일 (수)조차는 없습니다',
      // 2. Must-be-able cermin: intensifier/punct sebelum 안 dan
      // 없이는/없인, wajib bisa melarang = adult.
      '청소년 시청을 금지할 수 없으면 절대 안 됩니다',
      '청소년 시청을 금지할 수 없으면 결코 안 됩니다',
      '청소년 시청을 금지할 수 없으면 절대로 안 됩니다',
      '청소년 시청을 금지할 수 없으면 당연히 안 됩니다',
      '청소년 시청을 금지할 수 없으면 분명히 안 됩니다',
      '청소년 시청을 금지할 수 없으면 도저히 안 됩니다',
      '청소년 시청을 금지할 수 없으면 도대체 안 됩니다',
      '청소년 시청을 금지할 수 없어서는 결코 안 됩니다',
      '청소년 시청을 금지할 수 없으면, 안 됩니다',
      '청소년 시청을 금지할 수 없으면 — 안 됩니다',
      '청소년 시청을 금지할 수 없으면; 안 됩니다',
      '청소년 시청을 금지할 수 없으면: 안 됩니다',
      '청소년 시청을 금지할 수 없이는 안 됩니다',
      '청소년 시청을 금지할 수 없인 안 됩니다',
      '청소년 시청을 금할 수 없이는 결코 안 됩니다',
      '청소년 시청을 금지할 (수)조차는 없으면 안 됩니다',
      // 3. Ekor 만 sesudah 조차/마저/까지: cannot-allow adult.
      '청소년 시청을 허용할 수조차만 없습니다',
      '청소년 시청을 허용할 수마저만 없습니다',
      '청소년 시청을 허용할 수까지만 없습니다',
      '청소년 관람가일 리조차만 없습니다',
      // Eksploratori: kurung 할 cannot-allow adult.
      '청소년 시청을 허용(할) 수 없습니다',
      '청소년 시청을 허용(할) 수조차는 없습니다',
      // Guard: negasi ganda cannot-prohibit kurung/ekor 만 adult.
      '청소년 시청을 금지할 (수)조차는 없는 작품이 아닙니다',
      '청소년 시청을 금지할 수조차만 없는 작품이 아닙니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      // 1. Cermin cannot-prohibit kurung 수+partikel luar innocent.
      '청소년 시청을 금지할 (수)조차는 없습니다',
      '청소년 시청을 금지할 [수]마저는 없습니다',
      '청소년 시청을 금지할 (수)조차 없습니다',
      '청소년 시청을 금지할 (수)마저 없습니다',
      '청소년 시청을 금지할 (수)까지 없습니다',
      '청소년 시청을 금지할 (수)만 없습니다',
      '청소년 시청을 금지할 (수)도 없습니다',
      '청소년 시청을 금지할 (수)는 없습니다',
      '청소년 시청을 금지할 (수)가 없습니다',
      '청소년 시청을 금지할 (수)조차도 없습니다',
      '청소년 시청을 금지할 (수)만은 없습니다',
      '청소년 시청을 금지할 (수)조차는 도저히 없습니다',
      '청소년 시청을 금지할 수 (조차는) 없습니다',
      '청소년 시청을 금할 (수)조차는 없습니다',
      '청소년 시청을 금지할 (수)\u200B조차는 없습니다',
      // Punct sebelum partikel label/nominal/않을/아닐/mirror innocent.
      '청소년 청불일 (리)조차는 없습니다',
      '청소년 청불일 리 (조차는) 없습니다',
      '청소년 시청이 금지된 작품일 (수)조차는 없습니다',
      '청소년 시청이 금지된 것이라고 할 (수)조차는 없습니다',
      '청소년 시청이 가능하지 않을 (수)조차는 없습니다',
      '청소년 관람가는 아닐 (리)조차는 없습니다',
      '청소년 시청이 허용된 것이 아닌 작품일 (수)조차는 없습니다',
      // 2. Must-be-able: wajib bisa mengizinkan = innocent.
      '청소년 시청을 허용할 수 없으면 절대 안 됩니다',
      '청소년 시청을 허용할 수 없으면 결코 안 됩니다',
      '청소년 시청을 허용할 수 없으면 절대로 안 됩니다',
      '청소년 시청을 허용할 수 없으면 당연히 안 됩니다',
      '청소년 시청을 허용할 수 없으면 분명히 안 됩니다',
      '청소년 시청을 허용할 수 없으면 도저히 안 됩니다',
      '청소년 시청을 허용할 수 없으면 도대체 안 됩니다',
      '청소년 시청을 허용할 수 없어서는 결코 안 됩니다',
      '청소년 시청을 허용할 수 없으면, 안 됩니다',
      '청소년 시청을 허용할 수 없으면 — 안 됩니다',
      '청소년 시청을 허용할 수 없으면; 안 됩니다',
      '청소년 시청을 허용할 수 없으면: 안 됩니다',
      '청소년 시청을 허용할 수 없이는 안 됩니다',
      '청소년 시청을 허용할 수 없인 안 됩니다',
      '청소년 시청을 허용할 수 없이는 결코 안 됩니다',
      '청소년 시청을 허용할 (수)조차는 없으면 안 됩니다',
      '청소년 시청을 허용할 수 없으면 절\u200B대 안 됩니다',
      // 3. Ekor 만 cermin cannot-prohibit innocent.
      '청소년 시청을 금지할 수조차만 없습니다',
      '청소년 시청을 금지할 수마저만 없습니다',
      '청소년 시청을 금지할 수까지만 없습니다',
      '청소년 시청을 금할 수조차만 없습니다',
      '청소년 청불일 리조차만 없습니다',
      // Eksploratori: kurung 할 cannot-prohibit innocent.
      '청소년 시청을 금지(할) 수 없습니다',
      '청소년 시청을 금(할) 수 없습니다',
      '청소년 시청을 금지(할) 수조차는 없습니다',
      // Guard: lantai bawah, negasi ganda cannot-allow kurung/
      // ekor 만, zero-width inti innocent.
      '12세 미만 시청을 허용할 (수)조차는 없습니다',
      '청소년 시청을 허용할 (수)조차는 없는 작품이 아닙니다',
      '청소년 시청을 허용할 수조차만 없는 작품이 아닙니다',
      '청소년 시청이 금지된 작품\u200B이 아닙니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });

  test(
      'fixer32: ko cannotSlot partikel bertumpuk+도저히/도대체, '
      'kurung 수, must-be-able 없으면/없어서는 안 양방향',
      () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      // 1. Cannot-allow: 은/는 bertumpuk sesudah 조차/마저/까지/만
      // dan intensifier 도저히/도대체 tetap adult.
      '청소년 시청을 허용할 수조차는 없습니다',
      '청소년 시청을 허용할 수마저는 없습니다',
      '청소년 시청을 허용할 수까지는 없습니다',
      '청소년 시청을 허용할 수만은 없습니다',
      '청소년 시청을 허용할 수조차은 없습니다',
      '청소년 시청을 허용할 수만도 없습니다',
      '청소년 시청을 허용할 수 도저히 없습니다',
      '청소년 시청을 허용할 수 도대체 없습니다',
      '청소년 시청을 허용할 수조차 도저히 없습니다',
      '청소년 시청을 허용할 수마저는 도대체 없습니다',
      '청소년 시청을 허용할 수\u200B조차는 없습니다',
      '청소년 시청을 허용할 수 도저\u200B히 없습니다',
      // Intensifier bersama slot lain: label/nominal/리 adult.
      '청소년 관람가는 도저히 아닙니다',
      '청소년 시청이 허용된 것은 도대체 아닙니다',
      '청소년 관람가일 리 도저히 없습니다',
      // 2. Kurung 수 cannot-allow adult.
      '청소년 시청을 허용할 (수) 없습니다',
      '청소년 시청을 허용할 [수] 없습니다',
      // 3. Must-be-able cermin: wajib bisa melarang = adult.
      '청소년 시청을 금지할 수 없으면 안 됩니다',
      '청소년 시청을 금지할 수 없어서는 안 됩니다',
      '청소년 시청을 금지할 수 없어선 안 됩니다',
      '청소년 시청을 금할 수 없으면 안 됩니다',
      '청소년 시청을 금할 수 없어서는 안 됩니다',
      '청소년 시청을 금할 수 없어선 안 돼요',
      // Guard lama: negasi ganda cannot-prohibit tetap adult.
      '청소년 시청을 금지할 수조차는 없는 작품이 아닙니다',
      '청소년 시청을 금지할 수 없지 않습니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      // 1. Cermin cannot-prohibit slot bertumpuk+intensifier
      // innocent (금지할/금할).
      '청소년 시청을 금지할 수조차는 없습니다',
      '청소년 시청을 금지할 수마저는 없습니다',
      '청소년 시청을 금지할 수까지는 없습니다',
      '청소년 시청을 금지할 수만은 없습니다',
      '청소년 시청을 금지할 수 도저히 없습니다',
      '청소년 시청을 금지할 수 도대체 없습니다',
      '청소년 시청을 금지할 수조차 도저히 없습니다',
      '청소년 시청을 금할 수조차는 없습니다',
      '청소년 시청을 금할 수만은 없습니다',
      '청소년 시청을 금할 수 도대체 없습니다',
      // Intensifier bersama slot lain innocent.
      '청소년 청불은 도저히 아닙니다',
      '청소년 시청이 금지된 것은 도대체 아닙니다',
      '청소년 청불일 리 도대체 없습니다',
      // 2. Kurung 수 cannot-prohibit innocent.
      '청소년 시청을 금지할 (수) 없습니다',
      '청소년 시청을 금지할 [수] 없습니다',
      '청소년 시청을 금할 (수) 없습니다',
      // 3. Must-be-able: wajib bisa mengizinkan = innocent.
      '청소년 시청을 허용할 수 없으면 안 됩니다',
      '청소년 시청을 허용할 수 없어서는 안 됩니다',
      '청소년 시청을 허용할 수 없어선 안 됩니다',
      '청소년 시청을 허용할 수 없으면 안 돼요',
      // Guard lama: lantai bawah, negasi ganda cannot-allow,
      // zero-width inti innocent.
      '12세 미만 시청을 허용할 수조차는 없습니다',
      '청소년 시청을 허용할 수조차는 없는 작품이 아닙니다',
      '청소년 시청을 허용할 수 없지 않습니다',
      '청소년 시청이 금지된 작품\u200B이 아닙니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });

  test(
      'fixer31: ko cannot-allow slot 수, ending cannot-prohibit, '
      '않다고 할 수 없는 nominal이 아닌 nominal 양방향',
      () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      // 1. Cannot-allow dengan slot 수 (partikel/koma/intensifier)
      // tetap adult; ending polos cannot-allow juga adult.
      '청소년 시청을 허용할 수만 없습니다',
      '청소년 시청을 허용할 수도 없습니다',
      '청소년 시청을 허용할 수는 없습니다',
      '청소년 시청을 허용할 수가 없습니다',
      '청소년 시청을 허용할 수, 없습니다',
      '청소년 시청을 허용할 수 정말 없습니다',
      '청소년 시청을 허용할 수조차도 없습니다',
      '청소년 시청을 허용할 수마저도 없습니다',
      '청소년 시청을 허용할 수까지도 없습니다',
      '청소년 시청을 허용할 수조차 정말 없습니다',
      '청소년 시청을 허용할 수 없어',
      '청소년 시청을 허용할 수 없죠',
      '청소년 시청을 허용할 수 없답니다',
      // 2. Guard: double negation cannot-prohibit tetap adult.
      '청소년 시청을 금지할 수 없지 않습니다',
      '청소년 시청을 금지할 수 없는 작품이 아닙니다',
      '청소년 시청을 금지할 수 없는 것이 아닌 작품',
      // 3. 가능하지 않다고 할 수 없는 nominal이 아닌 nominal adult.
      '청소년 시청이 가능하지 않다고 할 수 없는 것이 아닌 영화',
      '청소년 시청이 가능하지 않다고 할 수 없는 것이 아닌 작품',
      '청소년 시청이 가능하지 않다고 할 수 없는 것이 아닌 애니메이션',
      '청소년 시청이 가능하지 않다고 할 수 없는 것이 아닌 영상',
      '청소년 시청이 가능하지 않다고 할 수 없는 건이 아닌 작품',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      // 1. Cermin cannot-prohibit slot 수 innocent.
      '청소년 시청을 금지할 수만 없습니다',
      '청소년 시청을 금지할 수도 없습니다',
      '청소년 시청을 금지할 수는 없습니다',
      '청소년 시청을 금지할 수가 없습니다',
      '청소년 시청을 금지할 수, 없습니다',
      '청소년 시청을 금지할 수 정말 없습니다',
      '청소년 시청을 금지할 수조차도 없습니다',
      '청소년 시청을 금지할 수마저도 없습니다',
      '청소년 시청을 금지할 수까지도 없습니다',
      '청소년 시청을 금지할 수조차 정말 없습니다',
      // 2. Ending cannot-prohibit bersama+polos innocent.
      '청소년 시청을 금지할 수 없어',
      '청소년 시청을 금지할 수 없죠',
      '청소년 시청을 금지할 수 없네요',
      '청소년 시청을 금지할 수 없답니다',
      '청소년 시청을 금지할 수 없으며',
      '청소년 시청을 금지할 수 없다고',
      '청소년 시청을 금지할 수 없지만',
      '청소년 시청을 금지할 수 없지요',
      '청소년 시청을 금할 수 없죠',
      '청소년 시청을 금할 수 없답니다',
      '청소년 시청을 금지할 수조차 없죠',
      // Guard cannot-allow double negation innocent.
      '청소년 시청을 허용할 수 없는 작품이 아닙니다',
      '청소년 시청을 허용할 수 없지 않습니다',
      '청소년 시청을 허용할 수 없는 것이 아닌 작품',
      // 3. Cermin 불가능하지 않다고 할 수 없는 nominal이 아닌
      // nominal innocent.
      '청소년 시청이 불가능하지 않다고 할 수 없는 것이 아닌 영화',
      '청소년 시청이 불가능하지 않다고 할 수 없는 것이 아닌 작품',
      '청소년 시청이 불가능하지 않다고 할 수 없는 것이 아닌 애니메이션',
      '청소년 시청이 불가능하지 않다고 할 수 없는 것이 아닌 영상',
      '청소년 시청이 불가능하지 않다고 할 수 없는 건이 아닌 작품',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });

  test('re-review21: ko intensifier 것은 아닙니다, adnominal separators',
      () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      // Intensifier between 것은 and 아닙니다 in the negated-verb
      // form still affirms the ban verb.
      '미성년자 시청을 금지하지 않는 것은 결코 아닙니다',
      '청소년 관람을 금지하지 않았던 것은 절대로 아닙니다',
      '청불 등급으로 분류하지 않는 것은 물론 아닙니다',
      '미성년자 시청을 금지하지 않는 건 결코 아니에요',
      '청불이 아닌 것은 결코 아닙니다',
      // Adnominal modifier / 로부터 directly on the label put the
      // explicit 청불 in its own clause the floor cannot excuse.
      '12세 미만 시청불가와 또다른 청불',
      '15세 이하 시청불가와 하나의 청불',
      '12세 미만 시청불가 새로운 청불',
      '12세 미만 시청불가와 다른 청불',
      '12세 미만 시청불가로부터 청불',
      '12세 미만 시청불가로부터의 청불',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      // Intensifier in the negated-cannot form still affirms the
      // can; can-say-not through it is a single negation.
      '청소년은 시청할 수 없는 것은 결코 아닙니다',
      '미성년자는 관람할 수 없는 것은 절대로 아닙니다',
      '청소년은 시청할 수 없었던 것은 물론 아닙니다',
      '청불이 아니라고 할 수 없는 것은 결코 아닙니다',
      // Affirming a lower floor / an allowing with an intensifier
      // stays innocent, as does the innocent 된/한 것은 form.
      '12세 미만 시청을 금지하지 않는 것은 결코 아닙니다',
      '미성년자 시청을 허용하지 않는 것은 절대로 아닙니다',
      '미성년자 시청이 금지된 것은 결코 아닙니다',
      '청소년 관람이 불가한 것은 절대로 아닙니다',
      // Guard: the same adnominal modifier before the floor ban
      // itself belongs to the floor clause and condemns nothing;
      // with no second label the floor clause stands.
      '12세 미만은 또다른 시청불가',
      '12세 미만은 하나의 시청불가',
      '12세 미만은 새로운 시청불가',
      '12세 미만은 다른 시청불가',
      '12세 미만으로부터 시청불가',
      '12세 미만으로부터의 시청불가',
      '또다른 12세 미만 시청불가',
      '새로운 12세 미만 시청불가',
      '12세 미만 시청불가와 또다른 작품',
      '12세 미만 시청불가와 새로운 작품',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });

  test('re-review10: genre zh full-years and ko cannot-watch', () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      '18周岁以下禁止观看',
      '未满18周岁',
      '18周岁以上',
      '19周岁以下禁止',
      '未满19周岁禁止观看',
      '18周岁以下不得观看',
      '18週歲以下禁止觀看',
      '未滿18週歲',
      '미성년자는 관람할 수 없습니다',
      '청소년은 시청할 수 없습니다',
      '미성년자는 이용할 수 없습니다',
      '19세이하 관람불가',
      '18세 이하 관람불가',
      '19세 이하 시청할 수 없습니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      '12周岁以下禁止观看',
      '未满12周岁',
      '12周岁以上',
      '12週歲以下禁止',
      '12세이하 관람불가',
      '청소년은 관람할 수 있습니다',
      '미성년자는 시청할 수 있습니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });

  test('re-review11: genre ko particle 이 불가/금지', () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      '미성년자는 시청이 불가합니다',
      '청소년은 관람이 불가합니다',
      '미성년자/청소년 이용이 불가능합니다',
      '19세 미만은 시청이 불가합니다',
      '미성년자는 관람이 금지되어 있습니다',
      '청소년은 시청이 금지됩니다',
      '18세 미만은 관람이 불가합니다',
      '미성년자는 이용이 금지됩니다',
      '19세 이하는 시청이 불가합니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      '12세 미만은 시청이 불가합니다',
      '청소년은 관람할 수 있습니다',
      '미성년자는 시청이 가능합니다',
      '미성년자는 이용이 가능합니다',
      '청소년은 시청이 가능합니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });

  test('re-review12: genre ko subject/adverb/noun/particle/punct', () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      // Subject spellings: 미성년 without 자, 미만자/이하자 after the
      // floor, and the bare floor nouns.
      '미성년 관람불가',
      '미성년은 시청이 불가합니다',
      '19세 미만자 관람불가',
      '18세 이하자 시청금지',
      '19세미만자 이용이 불가합니다',
      '미만자 관람불가',
      '이하자 시청이 불가합니다',
      // Intensifiers on either side of the viewing noun.
      '미성년자는 절대 시청이 불가합니다',
      '청소년은 엄격히 관람이 금지됩니다',
      '19세 미만은 전면 이용이 불가합니다',
      '미성년자는 일체 관람할 수 없습니다',
      '청소년 시청 절대 불가합니다',
      '미성년자 관람 엄격히 금지됩니다',
      // 재생/열람/감상 as the viewing noun.
      '미성년자 재생불가',
      '청소년 열람금지',
      '19세 미만 감상불가',
      '미성년자는 재생할 수 없습니다',
      '청소년은 열람이 불가합니다',
      '18세 이하는 감상이 금지됩니다',
      // Particle 도 on subject or noun.
      '미성년자도 시청이 불가합니다',
      '청소년도 관람이 금지됩니다',
      '미성년자는 시청도 불가합니다',
      '19세 미만자도 재생이 불가합니다',
      // Punctuation hugging the subject.
      '미성년자: 시청이 불가합니다',
      '[청소년] 관람이 금지됩니다',
      '미성년자, 재생이 불가합니다',
      '(19세 미만자) 감상이 금지됩니다',
      '청소년 - 열람이 불가합니다',
      // Combined spellings.
      '미성년: 절대 재생도 불가합니다',
      '청소년도 엄격히 열람할 수 없습니다',
      '미성년자는 시청을 할 수 없습니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      // Lower floors 12/15 stand, whatever the spelling.
      '12세 미만자 시청이 불가합니다',
      '15세 이하자 관람이 불가합니다',
      '12세 미만은 절대 시청이 불가합니다',
      '15세 미만자도 재생이 불가합니다',
      '15세 미만 관람가',
      // 가능합니다 labels stand.
      '미성년자는 시청이 가능합니다',
      '청소년도 재생이 가능합니다',
      '미성년 감상이 가능합니다',
      '미성년자: 열람이 가능합니다',
      '19세 미만자도 시청이 가능합니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });

  test('re-review13: genre ko suffix/ban/adverb/particle/punct/살',
      () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      // Subject suffixes 들/분/분들/인자.
      '미성년자들 관람불가',
      '청소년들 시청이 불가합니다',
      '미성년자분 시청불가',
      '청소년분 관람금지',
      '미성년자분들 이용이 불가합니다',
      '청소년분들 재생이 금지됩니다',
      '미성년인자 관람불가',
      '19세 미만인자 시청불가',
      '18세 이하인분들 열람이 불가합니다',
      '19세 미만인 분들 감상이 금지됩니다',
      '미성년자인자 이용불가',
      // Bans 하실수없/금합니다/안됩니다.
      '미성년자께서는 시청하실 수 없습니다',
      '청소년은 관람하실 수 없습니다',
      '미성년자는 시청을 금합니다',
      '청소년 관람을 금합니다',
      '19세 미만은 이용을 금합니다',
      '미성년자는 시청하면 안됩니다',
      '청소년은 관람하면 안됩니다',
      '19세 미만 시청 안됩니다',
      '미성년자는 재생하시면 안됩니다',
      '청소년은 열람해서는 안됩니다',
      // Intensifiers 결코/일절/엄중히.
      '미성년자는 결코 시청할 수 없습니다',
      '청소년은 일절 관람이 불가합니다',
      '미성년자 시청 엄중히 금지됩니다',
      '19세 미만은 엄중히 이용을 금합니다',
      // Particles 께서는/조차/까지.
      '미성년자께서는 관람이 불가합니다',
      '청소년조차 시청이 불가합니다',
      '미성년자까지 이용이 금지됩니다',
      '청소년은 시청조차 불가합니다',
      '미성년자분들께서는 재생이 불가합니다',
      // Punctuation ' | • * ※ » ▶.
      "미성년자' 시청이 불가합니다",
      '청소년|관람이 금지됩니다',
      '미성년자•시청이 불가합니다',
      '청소년 * 열람이 불가합니다',
      '미성년자 ※ 감상이 금지됩니다',
      '청소년 » 이용이 불가합니다',
      '미성년자 ▶ 재생이 불가합니다',
      '※ 미성년자 시청불가',
      // Age unit 살 at 18/19.
      '19살 미만 관람불가',
      '18살 이하 시청이 불가합니다',
      '19살 미만자 이용불가',
      '19살 이상',
      '18살 이상 관람',
      '19살 미만인자 시청을 금합니다',
      '18살 이하분들께서는 결코 관람하실 수 없습니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      // Negated bans stand: 금하지/금지하지 않습니다.
      '미성년자 시청을 금하지 않습니다',
      '청소년 관람을 금지하지 않습니다',
      '미성년자는 이용을 금하지는 않습니다',
      // Lower floors in 살 stand.
      '12살 미만 시청이 불가합니다',
      '15살 이하자 관람이 불가합니다',
      '12살 미만자도 재생이 불가합니다',
      '15살 미만분들 시청이 불가합니다',
      '12살 이상 관람가',
      '15살 이상 시청이 가능합니다',
      // 가능 labels stand whatever the suffix/particle/punct.
      '미성년자분들께서는 시청이 가능합니다',
      '미성년자께서는 시청하실 수 있습니다',
      '청소년들조차 관람할 수 있습니다',
      '미성년인자 시청이 가능합니다',
      '청소년까지 이용이 가능합니다',
      "미성년자' 시청이 가능합니다",
      '청소년|관람이 가능합니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });

  test('re-review14: genre ko structural minor + prohibition window',
      () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      // Free filler between subject and ban, however phrased.
      '미성년자 여러분께서는 이 작품을 시청하실 수 없습니다',
      '청소년 여러분의 관람을 금합니다',
      '미성년자는 어떤 경우에도 관람이 허용되지 않습니다',
      '청소년은 시청하면 안돼요',
      '미성년자는 관람 못합니다',
      '19세 미만인 분들은 절대로 이 영상을 재생하실 수 없습니다',
      '청소년 여러분께서는 입장하실 수 없습니다',
      '미성년자 관람 허용되지 않음',
      '18살 미만은 다운로드 못해요',
      '미성년자 ★ 시청이 불가합니다',
      '청소년에게는 이 콘텐츠의 이용이 금지되어 있습니다',
      // Ban before subject.
      '관람불가 (미성년자)',
      '금지: 청소년 관람',
      '시청할 수 없습니다 — 미성년자',
      // Spelled-out age floors 열아홉/열여덟/십구.
      '열아홉 살 미만 관람불가',
      '열여덟세 미만 시청금지',
      '십구세 미만 이용불가',
      '열아홉 미만자 관람이 불가합니다',
      '열여덟 살 이하 시청할 수 없습니다',
      '십구세 이하 청소년 관람 금지',
      '열아홉세 이상 관람가',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      // Negated bans stand innocent.
      '미성년자 시청이 금지되지 않습니다',
      '청소년 관람을 금지하지는 않습니다',
      '청소년 관람 금지가 아닙니다',
      '미성년자 시청 불가하지 않습니다',
      '청소년 시청 불가가 아닙니다',
      '미성년자는 관람할 수없지 않습니다',
      '청소년 관람을 금하지는 않습니다',
      '미성년자 시청을 금하지 않습니다',
      '청소년 관람금지되지 않습니다',
      '19세 미만 관람불가하지 않습니다',
      // Lower floors 12/15 stand, digits and spelled alike.
      '12세 미만 관람불가',
      '15세 이하 시청금지',
      '12세 미만 이용불가, 15세 이하 관람금지',
      '열두 살 미만 관람불가',
      '12세 미만 시청불가',
      '15세 이하 시청불가',
      '열다섯세 이하 시청이 불가합니다',
      // No ban / can-watch labels stand.
      '청소년 드라마',
      '미성년자 관람가',
      '청소년은 관람할 수 있습니다',
      '미성년자는 시청이 가능합니다',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });

  test('re-review15: genre ko negated 청불/불가/금지, long floor-12 guard',
      () async {
    gate = _gate(adultMeta: false);
    for (final genre in [
      // Bare 청불 and a real ban still classify.
      '청불 등급',
      '청불이 맞습니다',
      '청소년 관람 불가',
      '미성년자 시청 금지',
      '미성년자 시청이 금지된 작품',
      '청소년 관람이 불가한 작품',
      // A lower floor elsewhere does not excuse a minor subject.
      '12세 미만 관람가, 청소년 시청불가',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isFalse,
        reason: genre,
      );
    }
    for (final genre in [
      // Negated 청불 stands innocent, particle or bare.
      '청불이 아닙니다',
      '청불은 아닙니다',
      '청불 아님',
      '청불이 아님',
      '청불은 아님',
      // Negated 불가/금지 with 아님 stands innocent.
      '청소년 관람 불가 아님',
      '미성년자 시청 금지 아님',
      '청소년 시청금지가 아님',
      // 금지된/불가한 것은 아닙니다 stands innocent.
      '미성년자 시청이 금지된 것은 아닙니다',
      '청소년 관람이 불가한 것은 아닙니다',
      // Floor-12 guard reaches across a long sentence to 청불.
      '12세 미만 어린이 여러분께서는 이 작품을 시청불가 등급으로 확인하세요',
      '열두 살 미만 어린이 여러분께서는 이 작품의 시청불가 등급을 확인하세요',
    ]) {
      store.map.clear();
      expect(
        await cache.write(
          detail: _detail(genres: [genre]),
          category: 'sub',
          selectedSeason: 1,
        ),
        isTrue,
        reason: genre,
      );
    }
    gate = _gate();
  });

  test('re-review10: 40KB unclosed-bracket description does not freeze',
      () async {
    final payloads = <String, String>{
      'a-bracket': 'a[' * 20000,
      'a-bracket-prose': 'Episode: 1 ${'a[' * 20000} tail',
      'data-token-unclosed': 'Episode: 1 ${'data[token' * 4000} tail',
      'bracket-only': 'x ${'[' * 40000} y',
      'long-word-eq': '${'a' * 40000} = tail',
      'slash-eq': '${'a/' * 20000} = tail',
    };
    for (final e in payloads.entries) {
      store.map.clear();
      final sw = Stopwatch()..start();
      await cache.write(
        detail: _detail().copyWith(description: e.value),
        category: 'sub',
        selectedSeason: 1,
      );
      final snap = await read();
      sw.stop();
      expect(snap, isNotNull, reason: e.key);
      expect(sw.elapsed, lessThan(const Duration(seconds: 5)),
          reason: '${e.key} took ${sw.elapsedMilliseconds}ms');
    }
    // Innocent unclosed brackets stand whole, not truncated.
    store.map.clear();
    await cache.write(
      detail: _detail().copyWith(description: 'a[' * 20000),
      category: 'sub',
      selectedSeason: 1,
    );
    expect((await read())!.detail.description!.length, 40000);
    // A credential in front of the bracket junk still strips.
    store.map.clear();
    await cache.write(
      detail: _detail().copyWith(
        description: 'data[token]: sekret ${'a[' * 10000} tail',
      ),
      category: 'sub',
      selectedSeason: 1,
    );
    expect(store.map.values.single.contains('sekret'), isFalse);
    expect((await read())!.detail.description, contains('tail'));
  });

  testWidgets('banner insets body instead of covering it; age ticks',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Column(
            children: [
              const Expanded(
                child: ColoredBox(
                  key: Key('body'),
                  color: Colors.red,
                  child: SizedBox.expand(),
                ),
              ),
              DetailOfflineBanner(savedAt: DateTime.now()),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    final bodyRect = tester.getRect(find.byKey(const Key('body')));
    final bannerRect = tester.getRect(find.byType(DetailOfflineBanner));
    expect(bodyRect.bottom, lessThanOrEqualTo(bannerRect.top));
    // The 30s age tick fires without error and disposes cleanly.
    await tester.pump(const Duration(seconds: 31));
    expect(find.textContaining('Offline'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  test('plum M1: minor-prohibition genre phrases classify adult', () async {
    const adultGenres = [
      'under 18 prohibited', 'minors prohibited', 'no minors',
      'not for children', 'children prohibited', '18 years and over',
      'must be 18', '18 or older', 'dilarang untuk anak di bawah umur',
      'Prohibido para menores de 18 años', 'Interdit aux mineurs',
      'Vietato ai minori', 'Tylko dla dorosłych', 'Pouze pro dospělé',
      'Тільки для дорослих', 'MA15', 'PG18',
    ];
    for (final g in adultGenres) {
      expect(detailOfflineIsAdult(_detail(genres: [g])), isTrue, reason: g);
    }
    for (final g in [
      'Action', 'Children', 'under 12 prohibited', '12 years and over',
      'not for children under 12', 'minors not prohibited', 'Family',
    ]) {
      expect(detailOfflineIsAdult(_detail(genres: [g])), isFalse, reason: g);
    }
  });

  test('plum M2/M3: sanitizer strips short signed params, non-English '
      'credential prose and new stream shapes', () async {
    await cache.write(
      detail: _detail().copyWith(
        description: 'kata sandi: sekret1 mot de passe: sekret2 '
            'contrasena: sekret3 passwort: sekret4 '
            '{"auth":"sekret5"} sig: sekret6 hash: sekret7 '
            'credential_id: sekret8 2fa: sekret9 '
            'https://cdn.example/live.f4m https://cdn.example/a.isml '
            'https://cdn.example/a.vob https://cdn.example/a.mka '
            'https://cdn.example/a.3g2 https://cdn.example/a.rm '
            'https://cdn.example/a.dts https://cdn.example/a.ac3 '
            'https://rr1.googlevideo.com/videoplayback?expire=999&id=x '
            'https://cdn.example/live%252Em3u8',
        cover: const ImageUrl(
          'https://img.example/c.jpg?md5=sekret10&expires=9&st=sekret11'
          '&secure=sekret12&verify=sekret13&expire=9&w=400',
        ),
      ),
      category: 'sub',
      selectedSeason: 1,
    );
    final raw = store.map.values.single;
    for (var i = 1; i <= 13; i++) {
      expect(raw.contains('sekret$i'), isFalse, reason: 'sekret$i');
    }
    for (final ext in ['.f4m', '.isml', '.vob', '.mka', '.3g2', '.dts', '.ac3']) {
      expect(raw.contains(ext), isFalse, reason: ext);
    }
    expect(raw.contains('googlevideo'), isFalse);
    expect(raw.contains('videoplayback'), isFalse);
    expect(raw.contains('m3u8'), isFalse);
    expect(raw.contains('w=400'), isTrue);
  });

  test('plum M4: registry unknown is adult; bare-colon identity closed',
      () async {
    // setUp reset sl: no ProviderRegistry registered.
    expect(currentDetailOfflineSourceIsAdult('src'), isTrue);
    expect(currentDetailOfflineSourceIsAdult(''), isFalse);
    for (final id in [':', 'owner:', ':profile', ' : ', 'owner']) {
      gate = _gate(identity: id);
      expect(
        await cache.write(detail: _detail(), category: 'sub', selectedSeason: 1),
        isFalse,
        reason: id,
      );
    }
    expect(store.map, isEmpty);
  });

  test('plum M6/M7: oversize entry never decoded; eviction stays '
      'inside own identity', () async {
    await cache.write(detail: _detail(), category: 'sub', selectedSeason: 1);
    final ownKey = store.map.keys.single;
    // Oversize tampered entry under own key: read is a miss + delete.
    store.map[ownKey] = 'x' * (600 * 1024);
    expect(await read(), isNull);
    expect(store.map.containsKey(ownKey), isFalse);
    // Another identity's corrupt/expired entries survive our writes.
    const otherKey = 'v2|other%3Aadult|src|sub|deadbeef';
    store.map[otherKey] = 'not json at all';
    const otherExpired = 'v2|other%3Aadult|src|dub|deadbeef';
    store.map[otherExpired] =
        '{"v":2,"savedAtMs":1,"detail":{}}';
    await cache.write(
      detail: _detail(title: 'T2', url: 'https://src.example/show/2'),
      category: 'sub',
      selectedSeason: 1,
    );
    expect(store.map.containsKey(otherKey), isTrue);
    expect(store.map.containsKey(otherExpired), isTrue);
  });

  test('plum H1: fresh adult page hides on adult-toggle/identity flip', () async {
    for (final flip in <DetailOfflineGate Function()>[
      () => _gate(adultMeta: false),
      () => _gate(identity: 'other:adult'),
      () => _gate(incognito: true),
      () => _gate(nsfw: false),
    ]) {
      gate = _gate();
      store.map.clear();
      final c = DetailCubit(
        repo: _Repo((_) async => _detail(title: 'FreshAdult', adult: true)),
        url: const WebUrl('https://src.example/show/1'),
        sourceId: const SourceId('src'),
        prefs: _Prefs(),
        offlineCache: cache,
      );
      await c.load();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(c.state.detail!.title, 'FreshAdult');
      expect(c.state.showingOfflineCache, isFalse);
      gate = flip();
      PlaybackPrefs.nsfwSourcesChanges.value++;
      expect(c.state.detail, isNull);
      expect(c.state.cachedProgress, isNull);
      await c.close();
    }
    // Fresh non-adult page: identity flip hides, incognito alone stays.
    gate = _gate();
    final c = DetailCubit(
      repo: _Repo((_) async => _detail(title: 'FreshClean')),
      url: const WebUrl('https://src.example/show/1'),
      sourceId: const SourceId('src'),
      prefs: _Prefs(),
      offlineCache: cache,
    );
    await c.load();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    gate = _gate(incognito: true);
    PlaybackPrefs.nsfwSourcesChanges.value++;
    expect(c.state.detail!.title, 'FreshClean');
    gate = _gate(identity: 'other:adult');
    PlaybackPrefs.nsfwSourcesChanges.value++;
    expect(c.state.detail, isNull);
    await c.close();
    gate = _gate();
  });
}
