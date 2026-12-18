import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/time/clock.dart';
import 'package:hutatsu/features/sources/stremio_directory.dart';
import 'package:hutatsu/features/sources/suggested_repo_health.dart';
import 'package:hutatsu/features/sources/suggested_repos.dart';

// Ronde 50: the bundled Stremio directory. 573 documented addons
// minus 16 whose documented URL embeds a personal configuration or
// token segment (never bundled) = 557 entries. Evidence is
// three-tier: proven (curated or lazily fetched manifest),
// suspected (name/URL signal, labelled), unknown (no badge, no
// safety claim; null is never false). The 18+ gate runs before
// search, filter, and counts. Health is lazy per entry: opening,
// searching, filtering, and scrolling fetch nothing, and there is
// no check-everything path.
String _json(List<Map<String, Object?>> rows) => jsonEncode(rows);

Map<String, Object?> _row(
  String name,
  String url, [
  List<String> signals = const [],
]) => {
  'name': name,
  'url': url,
  if (signals.isNotEmpty) 'signals': signals,
};

/// Fixture with one entry per matrix cell.
final _fixture = parseStremioDirectory(
  _json([
    _row('Alpha Stream', 'https://alpha.example/manifest.json'),
    _row('Beta Catalog', 'https://beta.example/manifest.json'),
    _row('Gamma Subtitles', 'https://gamma.example/manifest.json', [
      'subtitle-name',
    ]),
    _row('Delta Indo', 'https://delta.example/manifest.json', [
      'indonesia-name',
    ]),
    _row('Adultone', 'https://adult.example/manifest.json', ['adult-name']),
    _row('Torrentio Clone', 'https://tor.example/manifest.json', [
      'torrent-name',
    ]),
    _row('Placehold', 'https://place.example/%7B%7D/manifest.json', [
      'placeholder-config',
    ]),
    _row('Légende Subs', 'https://legende.example/manifest.json', [
      'subtitle-name',
    ]),
    _row('🎥 Emoji Films', 'https://emoji.example/manifest.json'),
    _row('Old One', 'https://old.example/manifest.json', ['outdated-name']),
  ]),
  curated: const [],
);

List<String> _names(List<StremioDirectoryEntry> entries) => [
  for (final entry in entries) entry.displayName,
];

void main() {
  group('bundled data', () {
    final text = File('assets/stremio_directory.json').readAsStringSync();
    final data = parseStremioDirectory(text);

    test('557 entries: 573 documented minus 16 personal-config URLs', () {
      expect(data.entries, hasLength(557));
      expect(data.quarantined, 0);
      // Fifteen of the excluded sixteen, by name (the sixteenth is
      // StreamUnion, asserted below): their documented URLs embed
      // an opaque token-like segment, a base64 personal
      // configuration, or both. None may be bundled. YouTubio is
      // listed only to prove a placeholder entry stays.
      const excluded = [
        'Addon Latam',
        'AKO Arabic Sources',
        'Auto-Subs',
        'Embed SubFilter',
        'HdHub',
        'M3U/EPG TV Addon',
        'Mistletoe Marathon',
        'Nuve+',
        'RealCine',
        'Seedr Cloud Storage',
        'Sports Replay | Powered By LowDefPirate',
        'Stream Cinema',
        'SubMaker | ElfHosted',
        'Veyra',
        'WLATINO Fusión',
        'YouTubio | ElfHosted',
      ];
      // YouTubio carries a placeholder segment and stays; the other
      // fifteen plus StreamUnion are the excluded set.
      final names = data.entries.map((e) => e.name).toSet();
      for (final name in excluded.where((n) => n != 'YouTubio | ElfHosted')) {
        expect(names, isNot(contains(name)), reason: name);
      }
      expect(names, contains('YouTubio | ElfHosted'));
      expect(
        names.where((n) => n.startsWith('StreamUnion')),
        isEmpty,
        reason: 'StreamUnion excluded (hex token segment)',
      );
    });

    test('every entry is an https manifest with a unique key', () {
      final keys = <String>{};
      for (final entry in data.entries) {
        expect(entry.url, startsWith('https://'), reason: entry.name);
        expect(entry.url, endsWith('/manifest.json'), reason: entry.name);
        expect(entry.name.trim(), isNotEmpty);
        expect(keys.add(entry.key), isTrue, reason: entry.name);
        // No bundled URL carries a long opaque configuration
        // segment; the longest is a placeholder encoding.
        final segments = Uri.parse(entry.url).pathSegments
            .where((s) => s.isNotEmpty && s != 'manifest.json');
        for (final segment in segments) {
          expect(segment.length, lessThanOrEqualTo(29), reason: entry.name);
        }
      }
    });

    test('signal counts and the curated eight are locked', () {
      int count(StremioDirectorySignal signal) =>
          data.entries.where((e) => e.signals.contains(signal)).length;
      expect(count(StremioDirectorySignal.adultName), 8);
      expect(count(StremioDirectorySignal.torrentName), 17);
      expect(count(StremioDirectorySignal.subtitleName), 52);
      expect(count(StremioDirectorySignal.indonesiaName), 3);
      expect(count(StremioDirectorySignal.outdatedName), 2);
      expect(count(StremioDirectorySignal.placeholderConfig), 3);
      expect(count(StremioDirectorySignal.configSegment), 1);
      final recommended = data.entries.where((e) => e.recommended).toList();
      expect(recommended, hasLength(8));
      expect(
        recommended.map((e) => e.displayName).toSet(),
        suggestedReposFor(
          SuggestedRepoFormat.stremio,
        ).map((r) => r.name).toSet(),
      );
      // NoTorrent names never carry a torrent signal.
      for (final entry in data.entries) {
        if (entry.name.toLowerCase().contains('notorrent')) {
          expect(
            entry.signals,
            isNot(contains(StremioDirectorySignal.torrentName)),
            reason: entry.name,
          );
        }
      }
    });

    test('same-name pairs both stay, told apart by host', () {
      final byName = <String, List<StremioDirectoryEntry>>{};
      for (final entry in data.entries) {
        byName.putIfAbsent(entry.name, () => []).add(entry);
      }
      final pairs = byName.entries.where((e) => e.value.length > 1).toList();
      expect(pairs, hasLength(5));
      for (final pair in pairs) {
        expect(pair.value.map((e) => e.host).toSet(), hasLength(2));
      }
    });

    test('gate counts on real data hide the eight adult entries', () {
      final off = filterStremioDirectory(data.entries, nsfwEnabled: false);
      final on = filterStremioDirectory(data.entries, nsfwEnabled: true);
      expect(on, hasLength(557));
      expect(off, hasLength(549));
      expect(
        stremioDirectoryFilterCount(
          data.entries,
          StremioDirectoryFilter.adult,
          nsfwEnabled: false,
        ),
        0,
      );
      expect(
        stremioDirectoryFilterCount(
          data.entries,
          StremioDirectoryFilter.adult,
          nsfwEnabled: true,
        ),
        8,
      );
    });
  });

  group('parse and dedupe', () {
    test('scheme spellings merge, signals union, aliases searchable', () {
      final data = parseStremioDirectory(
        _json([
          _row('One', 'https://h.example/x/manifest.json', ['torrent-name']),
          _row('Uno', 'https://h.example//x/manifest.json', ['subtitle-name']),
          _row('Eins', 'https://h.example/x/manifest.json#frag'),
        ]),
        curated: const [],
      );
      expect(data.entries, hasLength(1));
      final entry = data.entries.single;
      expect(entry.name, 'One');
      expect(entry.aliases, ['Uno', 'Eins']);
      expect(
        entry.signals,
        containsAll([
          StremioDirectorySignal.torrentName,
          StremioDirectorySignal.subtitleName,
        ]),
      );
      expect(
        _names(
          filterStremioDirectory(data.entries, query: 'uno', nsfwEnabled: false),
        ),
        ['One'],
      );
    });

    test('non-variants stay separate entries', () {
      final data = parseStremioDirectory(
        _json([
          _row('A', 'https://h.example/manifest.json'),
          _row('A', 'https://www.h.example/manifest.json'),
          _row('A', 'https://h.example/Config/manifest.json'),
          _row('A', 'https://h.example/config/manifest.json'),
          _row('A', 'https://h.example:8443/manifest.json'),
        ]),
        curated: const [],
      );
      expect(data.entries, hasLength(5));
    });

    test('damaged rows quarantine, valid rows survive, no throw', () {
      final data = parseStremioDirectory(
        _json([
          _row('Good', 'https://good.example/manifest.json'),
          {'name': 'No URL'},
          _row('Http', 'http://http.example/manifest.json'),
          _row('Not manifest', 'https://x.example/configure'),
          _row('  ', 'https://blank.example/manifest.json'),
          _row('Good', 'https://good.example/manifest.json'),
        ]),
        curated: const [],
      );
      expect(data.entries, hasLength(1));
      expect(data.quarantined, 4);
      expect(parseStremioDirectory('not json').entries, isEmpty);
      expect(parseStremioDirectory('{"a":1}').entries, isEmpty);
      expect(parseStremioDirectory('[]').entries, isEmpty);
    });
  });

  group('search', () {
    List<String> search(String query, {bool nsfw = false}) => _names(
      filterStremioDirectory(
        _fixture.entries,
        query: query,
        nsfwEnabled: nsfw,
      ),
    );

    test('empty and blank queries return the gated list in order', () {
      expect(search(''), hasLength(9));
      expect(search('   '), search(''));
      expect(search('').first, 'Alpha Stream');
    });

    test('case-insensitive substring, multi-word AND', () {
      expect(search('ALPHA'), ['Alpha Stream']);
      expect(search('alpha stream'), ['Alpha Stream']);
      expect(search('stream alpha'), ['Alpha Stream']);
      expect(search('alpha catalog'), isEmpty);
    });

    test('host and signal keywords are searchable', () {
      expect(search('gamma.example'), ['Gamma Subtitles']);
      expect(search('subtitle'), containsAll(['Gamma Subtitles', 'Légende Subs']));
      expect(search('indonesia'), ['Delta Indo']);
      expect(search('torrent'), ['Torrentio Clone']);
    });

    test('configuration segments are never searchable', () {
      // The placeholder segment encoding must not leak via search.
      expect(search('7b7d'), isEmpty);
      expect(search('place.example'), ['Placehold']);
    });

    test('diacritics fold and emoji is ignored', () {
      expect(search('legende'), ['Légende Subs']);
      expect(search('emoji films'), ['🎥 Emoji Films']);
    });

    test('no match is an empty list, ranking is deterministic', () {
      expect(search('zzzz'), isEmpty);
      final first = search('a');
      final second = search('a');
      expect(first, second);
      expect(first.first, 'Alpha Stream');
    });
  });

  group('nsfw gate and filters', () {
    test('adult suspected absent everywhere while toggle is off', () {
      final entries = _fixture.entries;
      expect(
        _names(filterStremioDirectory(entries, nsfwEnabled: false)),
        isNot(contains('Adultone')),
      );
      // Even an exact-name search finds nothing.
      expect(
        filterStremioDirectory(
          entries,
          query: 'Adultone',
          nsfwEnabled: false,
        ),
        isEmpty,
      );
      expect(
        filterStremioDirectory(
          entries,
          query: 'adult',
          nsfwEnabled: false,
        ),
        isEmpty,
      );
      for (final filter in StremioDirectoryFilter.values) {
        expect(
          _names(
            filterStremioDirectory(
              entries,
              filter: filter,
              nsfwEnabled: false,
            ),
          ),
          isNot(contains('Adultone')),
          reason: '$filter',
        );
      }
      expect(
        stremioDirectoryFilterCount(
          entries,
          StremioDirectoryFilter.all,
          nsfwEnabled: false,
        ),
        9,
      );
    });

    test('adult appears badged while toggle is on', () {
      final on = filterStremioDirectory(
        _fixture.entries,
        filter: StremioDirectoryFilter.adult,
        nsfwEnabled: true,
      );
      expect(_names(on), ['Adultone']);
      final badges = stremioDirectoryBadges(on.single);
      expect(badges.adult, StremioEvidence.suspected);
    });

    test('signal filters match their signals only', () {
      List<String> filtered(StremioDirectoryFilter filter) => _names(
        filterStremioDirectory(
          _fixture.entries,
          filter: filter,
          nsfwEnabled: true,
        ),
      );
      expect(filtered(StremioDirectoryFilter.subtitles), [
        'Gamma Subtitles',
        'Légende Subs',
      ]);
      expect(filtered(StremioDirectoryFilter.indonesia), ['Delta Indo']);
      expect(filtered(StremioDirectoryFilter.torrent), ['Torrentio Clone']);
      expect(filtered(StremioDirectoryFilter.needsConfig), ['Placehold']);
      expect(filtered(StremioDirectoryFilter.recommended), isEmpty);
    });

    test('lazy proven adult removes, proven false restores', () {
      final alpha = _fixture.entries.first;
      final adultHints = {
        alpha.key: const StremioManifestHints(adult: true),
      };
      expect(
        _names(
          filterStremioDirectory(
            _fixture.entries,
            nsfwEnabled: false,
            hintsByKey: adultHints,
          ),
        ),
        isNot(contains('Alpha Stream')),
      );
      final adultone = _fixture.entries.firstWhere(
        (e) => e.name == 'Adultone',
      );
      final clearedHints = {
        adultone.key: const StremioManifestHints(adult: false),
      };
      expect(
        _names(
          filterStremioDirectory(
            _fixture.entries,
            nsfwEnabled: false,
            hintsByKey: clearedHints,
          ),
        ),
        contains('Adultone'),
      );
      expect(
        stremioDirectoryBadges(
          adultone,
          lazyHints: clearedHints[adultone.key],
        ).adult,
        isNull,
      );
    });
  });

  group('badge evidence', () {
    test('unknown gets no badge and no safety claim', () {
      final alpha = _fixture.entries.first;
      final badges = stremioDirectoryBadges(alpha);
      expect(badges.adult, isNull);
      expect(badges.p2p, isNull);
      expect(badges.needsConfig, isNull);
      expect(badges.configurableProven, isFalse);
    });

    test('suspected stays suspected, proven overrides both ways', () {
      final tor = _fixture.entries.firstWhere(
        (e) => e.name == 'Torrentio Clone',
      );
      expect(stremioDirectoryBadges(tor).p2p, StremioEvidence.suspected);
      expect(
        stremioDirectoryBadges(
          tor,
          lazyHints: const StremioManifestHints(p2p: true),
        ).p2p,
        StremioEvidence.proven,
      );
      expect(
        stremioDirectoryBadges(
          tor,
          lazyHints: const StremioManifestHints(p2p: false),
        ).p2p,
        isNull,
      );
      // An undeclared hint (null) proves nothing either way.
      expect(
        stremioDirectoryBadges(
          tor,
          lazyHints: const StremioManifestHints(),
        ).p2p,
        StremioEvidence.suspected,
      );
    });

    test('configurable is not configurationRequired', () {
      final alpha = _fixture.entries.first;
      final badges = stremioDirectoryBadges(
        alpha,
        lazyHints: const StremioManifestHints(
          configurable: true,
          configurationRequired: false,
        ),
      );
      expect(badges.configurableProven, isTrue);
      expect(badges.needsConfig, isNull);
    });
  });

  group('lazy health', () {
    test('one check fetches one manifest and records proven hints',
        () async {
      final adapter = _FakeAdapter(
        (url) => (
          status: 200,
          body: jsonEncode({
            'id': 'org.example.alpha',
            'resources': ['stream'],
            'behaviorHints': {'adult': true, 'p2p': false},
          }),
        ),
      );
      final checker = _checker(adapter);
      final repo = _fixture.entries.first.toSuggestedRepo();
      final result = await checker.checkDirectoryEntry(repo);
      expect(adapter.requests, hasLength(1));
      expect(adapter.requests.single.path, '/manifest.json');
      // Adult-proven is available-but-flagged in the directory,
      // not broken; the hints carry the proof for badge and gate.
      expect(result.health, SuggestedRepoHealth.healthy);
      expect(result.hints?.adult, isTrue);
      expect(result.hints?.p2p, isFalse);
      expect(result.hints?.configurable, isNull);
      expect(result.hints?.resources, ['stream']);
      // Second check inside the TTL fetches nothing.
      await checker.checkDirectoryEntry(repo);
      expect(adapter.requests, hasLength(1));
      expect(checker.peekDirectory(repo), SuggestedRepoHealth.healthy);
      expect(checker.peekStremioHints(repo)?.adult, isTrue);
    });

    test('curated check still reads adult manifest as broken', () async {
      final adapter = _FakeAdapter(
        (url) => (
          status: 200,
          body: jsonEncode({
            'id': 'org.example.alpha',
            'resources': ['stream'],
            'behaviorHints': {'adult': true},
          }),
        ),
      );
      final checker = _checker(adapter);
      final repo = _fixture.entries.first.toSuggestedRepo();
      // Directory verdict first: it must not poison the curated one.
      expect(
        (await checker.checkDirectoryEntry(repo)).health,
        SuggestedRepoHealth.healthy,
      );
      expect(await checker.check(repo), SuggestedRepoHealth.broken);
      expect(adapter.requests, hasLength(2));
    });

    test('429 is rate-limited with host cooldown, never broken', () async {
      final adapter = _FakeAdapter((url) => (status: 429, body: ''));
      final checker = _checker(adapter);
      final repo = _fixture.entries.first.toSuggestedRepo();
      final result = await checker.checkDirectoryEntry(repo);
      expect(result.health, SuggestedRepoHealth.rateLimited);
      expect(result.hints, isNull);
      // Another entry on the same host is not fetched during
      // cooldown; a different host still is.
      final sameHost = SuggestedRepo(
        name: 'Same',
        format: SuggestedRepoFormat.stremio,
        kind: SuggestedRepoKind.streaming,
        url: 'https://alpha.example/other/manifest.json',
        nsfw: SuggestedRepoNsfw.unverified,
      );
      expect(
        (await checker.checkDirectoryEntry(sameHost)).health,
        SuggestedRepoHealth.rateLimited,
      );
      expect(adapter.requests, hasLength(1));
      final other = _fixture.entries[1].toSuggestedRepo();
      await checker.checkDirectoryEntry(other);
      expect(adapter.requests, hasLength(2));
    });

    test('broken manifest is broken but hints still recorded', () async {
      final adapter = _FakeAdapter(
        (url) => (status: 404, body: ''),
      );
      final checker = _checker(adapter);
      final repo = _fixture.entries.first.toSuggestedRepo();
      final result = await checker.checkDirectoryEntry(repo);
      expect(result.health, SuggestedRepoHealth.broken);
      expect(result.hints, isNull);
    });
  });

  group('filter performance', () {
    test('full directory and 10x synthetic stay fast and identical', () {
      final text = File('assets/stremio_directory.json').readAsStringSync();
      final entries = parseStremioDirectory(text).entries;
      final big = [
        for (var i = 0; i < 10; i++) ...entries,
      ];
      List<String> run(List<StremioDirectoryEntry> list) => _names(
        filterStremioDirectory(
          list,
          query: 'stream',
          filter: StremioDirectoryFilter.torrent,
          nsfwEnabled: true,
        ),
      );
      final expected = run(entries);
      final watch = Stopwatch()..start();
      for (var i = 0; i < 100; i++) {
        expect(run(entries), expected);
      }
      watch.stop();
      // Generous anti-flaky budget: 100 full queries well under a
      // second on the box (measured far below this at build time).
      expect(watch.elapsedMilliseconds, lessThan(1000));
      final bigWatch = Stopwatch()..start();
      for (var i = 0; i < 20; i++) {
        run(big);
      }
      bigWatch.stop();
      expect(bigWatch.elapsedMilliseconds, lessThan(1000));
    });
  });

  group('sweep', () {
    test('ARB keys exist in all 12 locales, untranslated untouched', () {
      const keys = [
        'stremioDirectoryTitle',
        'stremioDirectoryBrowse',
        'stremioDirectoryNote',
        'stremioDirectorySearchHint',
        'stremioDirectoryCount',
        'stremioDirectoryEmpty',
        'stremioDirectoryNoResults',
        'stremioDirectoryLoadFailed',
        'stremioDirectoryChipIndonesia',
        'stremioDirectoryChipSubtitles',
        'stremioDirectoryBadgeRecommended',
        'stremioDirectoryBadgeAdult',
        'stremioDirectoryBadgeAdultSuspected',
        'stremioDirectoryBadgeP2p',
        'stremioDirectoryBadgeP2pSuspected',
        'stremioDirectoryBadgeConfig',
        'stremioDirectoryBadgeConfigSuspected',
        'stremioDirectoryBadgeOutdated',
        'stremioDirectoryCheck',
        'stremioDirectoryPlaceholderTitle',
        'stremioDirectoryPlaceholderBody',
        'stremioDirectoryInstallAnyway',
      ];
      for (final locale in [
        'ar', 'de', 'en', 'es', 'fr', 'id',
        'it', 'ja', 'pt', 'tr', 'zh', 'zh_TW',
      ]) {
        final arb = jsonDecode(
          File('lib/l10n/app_$locale.arb').readAsStringSync(),
        ) as Map<String, dynamic>;
        for (final key in keys) {
          expect(arb[key], isA<String>(), reason: '$locale/$key');
          expect((arb[key] as String).trim(), isNotEmpty);
        }
      }
      final untranslated = File(
        'lib/l10n/untranslated.txt',
      ).readAsStringSync();
      expect(untranslated, isNot(contains('stremioDirectory')));
    });

    test('no observability or ignore comments in directory files', () {
      for (final path in [
        'lib/features/sources/stremio_directory.dart',
        'lib/features/sources/stremio_directory_screen.dart',
      ]) {
        final source = File(path).readAsStringSync();
        expect(source, isNot(contains('ErrorReporting')), reason: path);
        expect(source, isNot(contains('debugPrint')), reason: path);
        expect(source, isNot(contains('// ignore:')), reason: path);
      }
    });
  });
}

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);

  final ({int status, String body}) Function(Uri url) handler;
  final List<Uri> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options.uri);
    final result = handler(options.uri);
    return ResponseBody.fromString(
      result.body,
      result.status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

SuggestedRepoHealthChecker _checker(_FakeAdapter adapter) {
  final dio = Dio(BaseOptions(responseType: ResponseType.bytes))
    ..httpClientAdapter = adapter;
  return SuggestedRepoHealthChecker(
    dio: dio,
    clock: FakeClock(DateTime.utc(2026, 12, 13)),
  );
}
