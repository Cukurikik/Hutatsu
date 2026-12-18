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

DetailOfflineGate _gate({
  String identity = 'owner:adult',
  bool loaded = true,
  bool kids = false,
  bool incognito = false,
  bool adultMeta = true,
  bool nsfw = true,
}) => DetailOfflineGate(
  identity: identity,
  profileLoaded: loaded,
  isKids: kids,
  incognito: incognito,
  adultMetadataAllowed: adultMeta,
  nsfwAllowed: nsfw,
);

MediaDetail _detail({
  String title = 'Some Title',
  bool adult = false,
  List<String> genres = const ['Action'],
  String url = 'https://src.example/show/1',
}) => MediaDetail(
  id: const EntityId('t1'),
  title: title,
  url: WebUrl(url),
  type: ProviderType.anime,
  sourceId: const SourceId('src'),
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
    cache = DetailOfflineCache(store: store, gate: () => gate, now: () => now);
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
      _gate(kids: true),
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
    // Written with gate open, unreadable once it closes (Kids/incognito).
    gate = _gate();
    expect(
      await cache.write(
        detail: _detail(adult: true),
        category: 'sub',
        selectedSeason: 1,
      ),
      isTrue,
    );
    gate = _gate(kids: true);
    expect(await read(), isNull);
    gate = _gate(incognito: true);
    expect(await read(), isNull);
    gate = _gate(nsfw: false);
    expect(await read(), isNull);
    gate = _gate();
    expect(await read(), isNotNull);
  });

  test('seed-adult and adult genre classify as adult', () async {
    gate = _gate(kids: true);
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
    gate = _gate(identity: 'owner:kids', kids: true);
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
      const state = DetailState(
        badges: TitleBadges(ageRating: '18'),
        cachedProgress: 9,
      );
      final cleared =
          state.copyWith(clearBadges: true, clearCachedProgress: true);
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
    gate = _gate(kids: true);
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
    gate = _gate(kids: true);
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
    gate = _gate(kids: true);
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
    }
    expect(extraction, contains('<device-transfer>'));
    expect(extraction, contains('<cloud-backup>'));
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
}
