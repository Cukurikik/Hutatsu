import 'dart:convert';
import 'package:hutatsu/core/hive/safe_box.dart';

import 'package:dio/dio.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../async/single_flight.dart';
import '../models/episode.dart';
import '../models/episode_season.dart';
import '../models/provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// One episode's fetched extras. Any field may be null (source lacked it).
typedef EpisodeMeta = ({
  String? title,
  String? overview,
  ImageUrl? image,
  double? rating,
  int? runtime,
  String? airDate,
});

/// Per-episode title / synopsis / still / rating / runtime for the episode list.
/// Best-effort: every method returns an empty map on any error/timeout and
/// never throws. Anime uses AniZip (by MAL id) for titles/synopses, then
/// backfills missing stills from TMDB via AniZip's `themoviedb_id` mapping —
/// AniZip only ships images for early episodes on long shows, which is why
/// range chips past 1–50 used to show the show poster. Movie-source TV series
/// use one TMDB season call. Results are cached in memory for the session AND
/// on disk (Hive) so a re-opened title fills in instantly instead of popping
/// in again.
/// Fail-closed view of the episode-meta box (siklus193).
/// When the box is already open with a foreign value type,
/// reads miss and writes are zero-write, so a damaged or
/// foreign box degrades to a network fetch instead of
/// throwing or touching foreign data. Whitelist is only
/// dynamic/Object?/Object, the types this store can hold.
class _EpisodeBox {
  const _EpisodeBox(this._raw);
  final Box _raw;
  static _EpisodeBox? _open() {
    if (!Hive.isBoxOpen(EpisodeMetadataService.boxName)) return null;
    for (final open in <Box Function()>[
      () => Hive.box<dynamic>(EpisodeMetadataService.boxName),
      () => Hive.box<Object?>(EpisodeMetadataService.boxName),
      () => Hive.box<Object>(EpisodeMetadataService.boxName),
    ]) {
      try {
        return _EpisodeBox(open());
      } on HiveError {
        continue;
      }
    }
    return null;
  }

  static Future<_EpisodeBox?> open() async {
    if (!Hive.isBoxOpen(EpisodeMetadataService.boxName)) {
      await openBoxSafely(EpisodeMetadataService.boxName);
    }
    return _open();
  }
  dynamic get(dynamic key) => _raw.get(key);
  Future<void> put(dynamic key, dynamic value) => _raw.put(key, value);
}

class EpisodeMetadataService {
  EpisodeMetadataService(this._dio);

  final Dio _dio;
  static const String _tmdbBase = 'https://api.themoviedb.org/3';
  static const String _tmdbImg = 'https://image.tmdb.org/t/p/w300';
  static const String boxName = 'episode_meta';

  final Map<int, Map<int, EpisodeMeta>> _animeCache = {};
  final Map<String, Map<int, EpisodeMeta>> _tvCache = {};
  // In-flight requests, so a prefetch (fired at tap time) and the later
  // enrichment call share ONE request instead of hitting the network twice.
  final _animeInflight = SingleFlight<int, Map<int, EpisodeMeta>>();
  final _tvInflight = SingleFlight<String, Map<int, EpisodeMeta>>();

  /// Fetch (or prefetch) anime episode metadata by MAL id. Cached in memory +
  /// on disk; concurrent callers share the in-flight request. Fire-and-forget
  /// safe — never throws.
  Future<Map<int, EpisodeMeta>> animeEpisodeMeta(MalId malId) {
    final memo = _animeCache[malId];
    if (memo != null) return Future.value(memo);
    return _animeInflight.run(malId, () => _fetchAnime(malId));
  }

  Future<Map<int, EpisodeMeta>> _fetchAnime(MalId malId) async {
    final disk = await _readDisk('a:$malId');
    if (disk != null) {
      final parsed = parseAniZip(disk);
      final filled = await _backfillStillsFromTmdb(parsed, TmdbId.fromNullable(parseAniZipTmdbId(disk)));
      return _animeCache[malId] = filled;
    }
    try {
      final res = await _dio
          .get<dynamic>(
            'https://api.ani.zip/mappings?mal_id=$malId',
            options: Options(validateStatus: (s) => s != null && s < 500),
          )
          .timeout(const Duration(seconds: 6));
      final out = parseAniZip(res.data);
      if (out.isNotEmpty) await _writeDisk('a:$malId', res.data);
      final filled = await _backfillStillsFromTmdb(out, TmdbId.fromNullable(parseAniZipTmdbId(res.data)));
      return _animeCache[malId] = filled;
    } catch (_) {
      return const {};
    }
  }

  /// The real season number for [malId], or null when AniZip has no mapping.
  ///
  /// Shares the episode payload's disk cache, so on a title whose episode list
  /// has already been enriched this costs nothing at all.
  Future<int?> animeSeasonNumber(MalId malId) async {
    final memo = _seasonCache[malId];
    if (memo != null) return memo == 0 ? null : memo;
    final disk = await _readDisk('a:$malId');
    if (disk != null) {
      final n = parseAniZipSeason(disk);
      _seasonCache[malId] = n ?? 0;
      return n;
    }
    try {
      final res = await _dio
          .get<dynamic>(
            'https://api.ani.zip/mappings?mal_id=$malId',
            options: Options(validateStatus: (s) => s != null && s < 500),
          )
          .timeout(const Duration(seconds: 6));
      final n = parseAniZipSeason(res.data);
      if (parseAniZip(res.data).isNotEmpty) {
        await _writeDisk('a:$malId', res.data);
      }
      // 0 stands for "asked, and there is no answer" — without it an unmapped
      // title is re-requested on every open.
      _seasonCache[malId] = n ?? 0;
      return n;
    } catch (_) {
      return null;
    }
  }

  /// malId -> season number, 0 meaning "AniZip has no mapping".
  final Map<int, int> _seasonCache = {};

  /// AniZip only attaches stills to early episodes on long shows (Shippuden:
  /// 1–32). Later range chips then fall back to the show poster. AniZip's
  /// `mappings.themoviedb_id` points at the same title on TMDB, which has
  /// per-episode stills across every season — fill the gaps from there.
  Future<Map<int, EpisodeMeta>> _backfillStillsFromTmdb(
    Map<int, EpisodeMeta> base,
    TmdbId? tmdbId,
  ) async {
    if (tmdbId == null || base.isEmpty) return base;
    if (base.values.every((m) => m.image != null && m.image!.isNotEmpty)) {
      return base;
    }
    try {
      final res = await _dio
          .get<dynamic>(
            '$_tmdbBase/tv/$tmdbId',
            options: Options(validateStatus: (s) => s != null && s < 500),
          )
          .timeout(const Duration(seconds: 6));
      final seasons = (res.data is Map) ? res.data['seasons'] : null;
      if (seasons is! List || seasons.isEmpty) return base;

      final seasonInfos = <({int number, int count})>[
        for (final s in seasons)
          if (s is Map)
            (
              // A non-num / non-finite / fractional season_number or
              // episode_count fails closed to 0 (siklus309/312) and
              // the bounds below drop the season whole: the cast/toInt used to throw inside
              // the try and cancel the entire backfill, losing every
              // legitimate season's stills over one junk entry.
              number: _seasonInfoInt(s['season_number']),
              count: _seasonInfoInt(s['episode_count']),
            ),
      ].where(
        // Same plausible bounds as the season fetch (1..999, siklus300) and
        // the episode ceiling elsewhere (100000): a junk season_number or
        // episode_count must be dropped whole, or its count still shifts
        // absoluteBase and real stills land on ghost episodes.
        (s) =>
            s.number >= 1 &&
            s.number <= 999 &&
            s.count > 0 &&
            s.count <= 100000,
      ).toList();
      // Payload order is not trusted: absoluteBase assumes ascending
      // seasons, so an unordered payload swaps stills between seasons and
      // a duplicate season_number shifts later seasons onto ghost slots.
      // First occurrence wins, then sort ascending before any fetch/shift.
      final seenSeasons = <int>{};
      seasonInfos.retainWhere((s) => seenSeasons.add(s.number));
      seasonInfos.sort((a, b) => a.number.compareTo(b.number));
      if (seasonInfos.isEmpty) return base;

      // Parallel season fetches — each is disk/memory cached by [tvEpisodeMeta].
      final seasonMaps = await Future.wait([
        for (final s in seasonInfos) tvEpisodeMeta(tmdbId, s.number),
      ]);

      final out = Map<int, EpisodeMeta>.from(base);
      var absoluteBase = 0;
      for (var i = 0; i < seasonInfos.length; i++) {
        final info = seasonInfos[i];
        final seasonMeta = seasonMaps[i];
        if (seasonMeta.isNotEmpty) {
          final nums = seasonMeta.keys.toList()..sort();
          for (final entry in seasonMeta.entries) {
            final abs = absoluteEpisodeNumber(
              seasonEpisodeNumber: entry.key,
              seasonEpisodeCount: info.count,
              absoluteBase: absoluteBase,
              minNumInSeason: nums.first,
              maxNumInSeason: nums.last,
            );
            final still = entry.value.image;
            if (still == null || still.isEmpty) continue;
            final existing = out[abs];
            if (existing == null) {
              out[abs] = (
                title: entry.value.title,
                overview: entry.value.overview,
                image: still,
                rating: entry.value.rating,
                runtime: entry.value.runtime,
                airDate: entry.value.airDate,
              );
            } else if (existing.image == null || existing.image!.isEmpty) {
              out[abs] = (
                title: existing.title,
                overview: existing.overview,
                image: still,
                rating: existing.rating,
                runtime: existing.runtime,
                airDate: existing.airDate,
              );
            }
          }
        }
        absoluteBase += info.count;
      }
      return out;
    } catch (_) {
      return base;
    }
  }

  Future<Map<int, EpisodeMeta>> tvEpisodeMeta(TmdbId tmdbId, int season) {
    // Same plausible-season bound detail/enrich use (0 specials..999): an
    // impossible season from a direct caller (or a junk TMDB season_number)
    // must never be fetched verbatim as /season/-3 or cached as real meta.
    if (season < 0 || season > 999) return Future.value(const {});
    final key = '$tmdbId:$season';
    final memo = _tvCache[key];
    if (memo != null) return Future.value(memo);
    return _tvInflight.run(key, () => _fetchTv(tmdbId, season, key));
  }

  Future<Map<int, EpisodeMeta>> _fetchTv(
    TmdbId tmdbId,
    int season,
    String key,
  ) async {
    final disk = await _readDisk('t:$key');
    if (disk != null) return _tvCache[key] = parseTmdbSeason(disk);
    try {
      final res = await _dio
          .get<dynamic>(
            '$_tmdbBase/tv/$tmdbId/season/$season',
            options: Options(validateStatus: (s) => s != null && s < 500),
          )
          .timeout(const Duration(seconds: 6));
      final out = parseTmdbSeason(res.data);
      if (out.isNotEmpty) await _writeDisk('t:$key', res.data);
      return _tvCache[key] = out;
    } catch (_) {
      return const {};
    }
  }

  /// Return [episodes] with title / synopsis / still / rating / runtime filled
  /// in, best-effort. Anime (mal id) matches by absolute episode number in one
  /// AniZip call; a movie-source TV series (tmdb id + isTv) fetches each season
  /// and matches by number within it. Any miss returns the episodes unchanged.
  Future<List<Episode>> enrich({
    required List<Episode> episodes,
    required ProviderType type,
    MalId? malId,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
  }) async {
    if (episodes.isEmpty) return episodes;
    if (type == ProviderType.anime && malId != null) {
      final meta = await animeEpisodeMeta(malId);
      return mergeMeta(episodes, (e) => meta[_intNumber(e)]);
    }
    if (tmdbId != null && tmdbIsTv) {
      // Same season definition detail groups by (seasonOf): a plausible
      // field season, else the title's S<n> prefix, else season 1. The raw
      // field used to go verbatim, so an impossible season (-3, 100000)
      // was fetched from TMDB as /season/-3 and could never merge, while
      // a junk/missing field on an S2 title merged season 1 meta onto an
      // episode detail shows under season 2.
      int seasonKey(Episode e) => seasonOf(e) ?? 1;
      final seasons = <int>{for (final e in episodes) seasonKey(e)};
      final bySeason = <int, Map<int, EpisodeMeta>>{};
      for (final s in seasons) {
        bySeason[s] = await tvEpisodeMeta(tmdbId, s);
      }
      if (bySeason.values.every((m) => m.isEmpty)) return episodes;
      return mergeMeta(
        episodes,
        (e) => bySeason[seasonKey(e)]?[_intNumber(e)],
      );
    }
    return episodes;
  }

  // ── Disk cache (best-effort; a Hive miss/failure just falls through) ──────
  // Stores the raw API response JSON and re-parses it on read, so there's no
  // separate serialization to keep in sync with EpisodeMeta.

  Future<_EpisodeBox?> _box() async {
    try {
      return await _EpisodeBox.open();
    } catch (_) {
      return null;
    }
  }

  Future<Object?> _readDisk(String key) async {
    try {
      final raw = (await _box())?.get(key);
      final s = raw is String ? raw : null;
      return s == null ? null : jsonDecode(s);
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeDisk(String key, Object? data) async {
    try {
      await (await _box())?.put(key, jsonEncode(data));
    } catch (_) {/* cache is optional */}
  }

  /// AniZip: `{ episodes: { "1": { title{en}, overview|summary, image, rating,
  /// runtime|length, airDate }, ... } }`. Long shows often omit `overview`
  /// after the early episodes and only ship `summary` (Shippuden: 1–32 have
  /// overview; 33–500 are summary-only) — read both so later range chips
  /// still get descriptions. Stills are similarly sparse; [parseAniZipTmdbId]
  /// + TMDB season fetches fill those in [_backfillStillsFromTmdb].
  static Map<int, EpisodeMeta> parseAniZip(Object? data) {
    final out = <int, EpisodeMeta>{};
    if (data is Map && data['episodes'] is Map) {
      (data['episodes'] as Map).forEach((k, v) {
        // Plain digits only (siklus314), same rule parseAniZipTmdbId
        // applies to string ids: int.tryParse also accepts '0x1',
        // ' 2' and '+3', and a junk '0x1' entry claimed episode 1
        // first-wins, dropping the real '1' behind it.
        final n = RegExp(r'^[0-9]+$').hasMatch('$k')
            ? int.tryParse('$k')
            : null;
        // Same episode ceiling as elsewhere (100000): a junk key must be
        // dropped whole, or ghost episodes poison the backfill min/max and
        // a duplicate key variant ('01') overwrites a real still. First
        // occurrence wins.
        if (n == null || n < 1 || n > 100000 || out.containsKey(n)) return;
        if (v is! Map) return;
        final meta = _meta(
          title: _aniZipTitle(v['title']),
          overview: _fallbackText(v['overview'], v['summary']),
          image: v['image'],
          rating: v['rating'],
          runtime: _fallbackRuntime(v['runtime'], v['length']),
          airDate: _fallbackAirDate(v['airDate'], v['airdate']),
        );
        if (meta != null) out[n] = meta;
      });
    }
    return out;
  }

  /// `mappings.themoviedb_id` from an AniZip mappings payload, or null.
  static TmdbId? parseAniZipTmdbId(Object? data) {
    if (data is! Map) return null;
    final mappings = data['mappings'];
    if (mappings is! Map) return null;
    final id = mappings['themoviedb_id'];
    // Same positive-id ceiling as elsewhere (100000000): a fractional id
    // truncates onto a different show, a non-positive/huge id fetches junk,
    // and NaN/infinity throw on toInt. Fail-closed, never throw; a string
    // id must be plain digits (no sign/space/hex variants).
    if (id is num) {
      if (!id.isFinite || id != id.roundToDouble()) return null;
      final n = id.toInt();
      return (n >= 1 && n <= 100000000) ? TmdbId(n) : null;
    }
    if (id is String && RegExp(r'^[0-9]+$').hasMatch(id)) {
      final n = int.tryParse(id);
      return (n != null && n >= 1 && n <= 100000000) ? TmdbId(n) : null;
    }
    return null;
  }

  /// The TVDB/TMDB season this title belongs to, from an AniZip payload.
  ///
  /// AniList has no season number — it files every cour as its own title, so
  /// chain position says "5 seasons" for a show that has three. AniZip stamps
  /// each episode with the season it really belongs to, and both halves of a
  /// split cour carry the SAME number, which is what collapses them.
  ///
  /// Season 0 is specials; it is never the answer. Returns the lowest real
  /// season present, since an entry whose episodes span 0 and 2 is season 2.
  static int? parseAniZipSeason(Object? data) {
    if (data is! Map || data['episodes'] is! Map) return null;
    int? lowest;
    (data['episodes'] as Map).forEach((_, v) {
      if (v is! Map) return;
      // Same plausible season bound as elsewhere (1..999): a junk,
      // fractional, non-finite or non-numeric seasonNumber dropped whole
      // (fail-closed, never throw), or it becomes the title's season.
      final raw = v['seasonNumber'];
      if (raw is! num || !raw.isFinite || raw != raw.roundToDouble()) return;
      final n = raw.toInt();
      if (n < 1 || n > 999) return;
      if (lowest == null || n < lowest!) lowest = n;
    });
    return lowest;
  }

  /// Map a TMDB season's episode_number onto the absolute episode index AniZip
  /// / our list use.
  ///
  /// Some titles (Shippuden) number continuously across seasons (S2 starts at
  /// 33); others (Attack on Titan) restart at 1 each season. Detect continuous
  /// numbering when the season's min is > 1 or its max exceeds that season's
  /// episode count; otherwise offset by [absoluteBase].
  static int absoluteEpisodeNumber({
    required int seasonEpisodeNumber,
    required int seasonEpisodeCount,
    required int absoluteBase,
    required int minNumInSeason,
    required int maxNumInSeason,
  }) {
    final usesAbsolute =
        minNumInSeason > 1 || maxNumInSeason > seasonEpisodeCount;
    return usesAbsolute
        ? seasonEpisodeNumber
        : absoluteBase + seasonEpisodeNumber;
  }

  /// TMDB season: `{ episodes: [ { episode_number, name, overview, still_path,
  /// vote_average, runtime, air_date } ] }`.
  static Map<int, EpisodeMeta> parseTmdbSeason(Object? data) {
    final out = <int, EpisodeMeta>{};
    if (data is Map && data['episodes'] is List) {
      for (final e in data['episodes'] as List) {
        if (e is! Map) continue;
        final raw = e['episode_number'];
        // Same episode ceiling as elsewhere (100000): a junk, fractional,
        // non-finite or duplicate episode_number must be dropped whole, or it poisons the
        // min/max continuous-numbering detection in _backfillStillsFromTmdb
        // and overwrites a real still. First occurrence wins.
        if (raw is! num || !raw.isFinite || raw != raw.roundToDouble()) continue;
        final n = raw.toInt();
        if (n < 1 || n > 100000 || out.containsKey(n)) continue;
        // A non-string still_path junk must fail closed per field
        // (siklus308): the cast threw and killed the whole season parse,
        // losing every sibling still over one junk entry.
        final rawStill = e['still_path'];
        // still_path is a plain TMDB path ('/abc.jpg') concatenated
        // onto _tmdbImg (siklus315): a junk value ('not a path', an
        // absolute URL, a bare filename) concatenated into a bogus
        // w300<junk> image that still passed as a still. Fail closed
        // per field; a legitimate '/abc.jpg' is unchanged. A plain
        // path also carries no query/fragment, empty segment or
        // dot segment (siklus321): '//evil.example/a.jpg',
        // '/a.jpg?x=1', '/a.jpg#frag', '/../a.jpg', '/./a.jpg',
        // '/a//b.jpg' and '/' alone concatenated verbatim into
        // w300<junk> stills, created meta records on their own and
        // satisfied the still-presence check. A legitimate nested
        // '/a/b.jpg', '@' name and percent-encoded name are unchanged.
        // A percent-encoded dot segment is the same dot segment
        // (siklus322): '/%2e%2e/a.jpg', '/%2e/a.jpg', '/.%2e/a.jpg'
        // and '/%2e./a.jpg' passed the raw segment check verbatim,
        // created meta records on their own and satisfied the
        // still-presence check. Only a segment that is exactly '.'
        // or '..' once '%2e'/'%2E' is read as '.' is junk: a
        // legitimate '/a%2ejpg', '/caf%C3%A9.jpg', '/.../a.jpg' and
        // '/%2e%2e%2e/a.jpg' are unchanged. A percent-encoded slash
        // hides extra segments from that check and a malformed
        // percent sequence is not a plain path either (siklus323):
        // '/%2e%2e%2fa.jpg', '/..%2fa.jpg', '/a%2f..%2fb.jpg',
        // '/%2Fevil.example%2fa.jpg', '/%zz.jpg', '/a%.jpg',
        // '/a%2.jpg' and '/%2g.jpg' passed verbatim, created meta
        // records on their own and satisfied the still-presence
        // check. Only a segment carrying '%2f'/'%2F' or a '%'
        // without two hex digits after it is junk: a legitimate
        // '/caf%C3%A9.jpg', '/a%2ejpg' and '/a%25b.jpg' are
        // unchanged. A percent-encoded backslash or ?/# delimiter
        // is the same hidden separator/delimiter (siklus324):
        // '/%5cevil.example%5ca.jpg', '/..%5ca.jpg',
        // '/a%5C..%5Cb.jpg', '/a%3fx=1.jpg', '/a%3Fx.jpg',
        // '/a%23frag.jpg' and '/a%23.jpg' passed verbatim, created
        // meta records on their own and satisfied the
        // still-presence check. Only a segment carrying
        // '%5c'/'%3f'/'%23' (either case) is junk: a legitimate
        // '/a%5Bb%5D.jpg', '/caf%C3%A9.jpg' and '/a%25b.jpg' are
        // unchanged. A percent-encoded junk character is the same
        // junk the raw form already rejects (siklus325): the raw
        // whitespace/control/'{}|^`<>"' set passed encoded as
        // '/a%7cb.jpg', '/a%5eb.jpg', '/a%60b.jpg',
        // '/a%7bb%7d.jpg', '/a%3cb%3e.jpg', '/a%22b.jpg',
        // '/a%00b.jpg', '/a%09b.jpg', '/a%1fb.jpg',
        // '/a%7fb.jpg', '/a%20b.jpg' and '/%20.jpg' verbatim,
        // created meta records on their own and satisfied the
        // still-presence check. Only a segment carrying an encoded
        // control/'%20'/'%22'/'%3c'/'%3e'/'%5e'/'%60'/'%7b'/
        // '%7c'/'%7d'/'%7f' (either case) is junk: a legitimate
        // '/a%26b.jpg', '/a%27b.jpg', '/a%28b%29.jpg',
        // '/a%2bb.jpg', '/a%3db.jpg' and '/a%40b.jpg' are
        // unchanged.
        final still = (rawStill is String &&
                rawStill.startsWith('/') &&
                !rawStill.contains(_junkImageChars) &&
                !_rawPathOrFragmentHasBrackets(rawStill) &&
                !rawStill.contains('?') &&
                !rawStill.contains('#') &&
                rawStill.substring(1).split('/').every((seg) {
                  final dotSeg = seg.replaceAll(RegExp('%2e', caseSensitive: false), '.');
                  return seg.isNotEmpty &&
                      dotSeg != '.' &&
                      dotSeg != '..' &&
                      !seg.contains(RegExp(r'%(2f|5c|3f|23|0[0-9a-f]|1[0-9a-f]|20|22|3c|3e|5e|60|7b|7c|7d|7f)', caseSensitive: false)) &&
                      !seg.contains(RegExp(r'%(?![0-9a-fA-F]{2})'));
                }))
            ? rawStill
            : null;
        final meta = _meta(
          title: e['name'],
          overview: e['overview'],
          image: (still != null && still.isNotEmpty) ? '$_tmdbImg$still' : null,
          rating: e['vote_average'],
          runtime: e['runtime'],
          airDate: e['air_date'],
        );
        if (meta != null) out[n] = meta;
      }
    }
    return out;
  }

  /// AniZip stores title as a language map (`{en, x-jat, ...}`) or plain string.
  static String? _aniZipTitle(Object? title) {
    if (title is Map) {
      // A non-string language entry fails closed per field (siklus308):
      // the cast threw and killed the whole AniZip parse, and junk in
      // 'en' also blocked a valid 'x-jat'/'ja' fallback behind it.
      for (final lang in const ['en', 'x-jat', 'ja']) {
        final v = title[lang];
        // A blank/invisible language entry is absent, not a title
        // (siklus311/326): an
        // empty 'en' used to block a valid 'x-jat'/'ja' behind it and
        // the episode merged no title at all.
        if (v is String && _hasVisibleText(v)) return v;
      }
      return null;
    }
    return title is String ? title : null;
  }

  /// [primary] when it is a non-blank string, else [fallback]
  /// (siklus311/313): AniZip ships '' for a missing overview/airDate on
  /// some entries, and a junk non-string primary (overview 42, airDate
  /// as a number) likewise hid the valid summary/airdate behind it.
  /// A legitimate primary wins exactly.
  static Object? _fallbackText(Object? primary, Object? fallback) =>
      (primary is String && _hasVisibleText(primary)) ? primary : fallback;

  /// [primary] when it parses to a plausible runtime, else [fallback]
  /// (siklus311/313): a blank, junk (true, 'abc') or impossible (9999,
  /// past the siklus310 day cap) runtime hid the valid length behind
  /// it. A legitimate primary wins exactly, fractional truncation
  /// included (siklus307).
  /// A plain-digits runtime string as an int, else null (siklus314):
  /// int.tryParse also accepts hex ('0x18' = 24), surrounding space
  /// and a leading '+', so a junk runtime string won over the valid
  /// length behind it. Legitimate sources ship '24' or a num.
  static int? _plainRuntime(Object? v) =>
      (v is String && RegExp(r'^[0-9]+$').hasMatch(v))
          ? int.tryParse(v)
          : null;

  /// A plain decimal rating string as a double, else null
  /// (siklus314): double.tryParse also accepts exponent ('8.5e0'),
  /// surrounding space and a leading '+'. AniZip ships '8.02'.
  static double? _plainRating(Object? v) =>
      (v is String && RegExp(r'^[0-9]+(\.[0-9]+)?$').hasMatch(v))
          ? double.tryParse(v)
          : null;

  static Object? _fallbackRuntime(Object? primary, Object? fallback) {
    final rt = primary is num
        ? (primary.isFinite ? primary.toInt() : null)
        : _plainRuntime(primary);
    return (rt != null && rt > 0 && rt <= 1440) ? primary : fallback;
  }

  static String? _str(Object? v) =>
      (v is String && _hasVisibleText(v)) ? v.trim() : null;

  /// Whether [text] carries any visible content (siklus326-331): a
  /// title or overview made only of Unicode format characters
  /// (zero-width space/joiner, bidi marks/controls, word joiner, BOM),
  /// only of combining marks / variation selectors with no base
  /// character, only of empty glyphs that are neither (braille
  /// blank, hangul fillers, object replacement character), or only of
  /// unassigned / private-use code points (Cn/Co, including
  /// noncharacters such as U+FFFE/U+FFFF), or only of unpaired
  /// surrogates (Cs, e.g. a lone U+D800; a valid pair is a real
  /// astral character and never matches Cs), or only of control
  /// characters (Cc, e.g. NUL, BEL, ESC or DEL; the whitespace
  /// controls are already trimmed, the rest are not) is not blank
  /// to trim, so it landed verbatim, hid the valid x-jat title and
  /// summary fallbacks behind it and even created a meta record on
  /// its own. Those characters are stripped only for this emptiness
  /// judgement: visible text carrying them (a ZWJ inside a title, an
  /// accented letter, a Devanagari syllable, dotted braille, a
  /// private-use code point, unpaired surrogate or control beside
  /// letters, a newline inside an overview) is
  /// returned exactly as before.
  static bool _hasVisibleText(String text) => text
      .replaceAll(
          RegExp(r'[\p{Cc}\p{Cf}\p{M}\p{Cn}\p{Co}\p{Cs}\u{2800}\u{115F}\u{1160}\u{3164}'
              r'\u{FFA0}\u{FFFC}]',
              unicode: true),
          '')
      .trim()
      .isNotEmpty;

  /// A plain yyyy-mm-dd calendar date, else null (siklus316): both
  /// sources ship that exact format, and a junk non-blank airDate
  /// ('not-a-date', an impossible '2020-13-45'/'2020-02-30', a
  /// '29/09/2023' reshuffle) used to land verbatim, fill the
  /// episode date in mergeMeta and block a valid airdate fallback
  /// behind it; a junk date alone even created a meta record.
  /// DateTime.tryParse alone is not the rule: it normalises
  /// overflow (2020-13-45 becomes 2021-02-14), so the components
  /// must round-trip exactly. Fail closed per field; a legitimate
  /// date (edge spaces trimmed, as before) is unchanged.
  static String? _airDate(Object? v) {
    final text = _str(v);
    if (text == null) return null;
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text);
    if (m == null) return null;
    final y = int.parse(m.group(1)!);
    final mo = int.parse(m.group(2)!);
    final d = int.parse(m.group(3)!);
    final dt = DateTime.utc(y, mo, d);
    return (dt.year == y && dt.month == mo && dt.day == d) ? text : null;
  }

  /// [primary] when it is a legitimate air date, else [fallback]
  /// (siklus316): a junk non-blank airDate hid the valid airdate
  /// behind it, same shape siklus311/313 fixed for blank/non-string.
  static Object? _fallbackAirDate(Object? primary, Object? fallback) =>
      _airDate(primary) != null ? primary : fallback;

  /// Characters that can never appear raw in a legitimate image URL
  /// or still path: whitespace/control including the C1 range
  /// U+0080-U+009F (siklus315/317/338) plus the raw
  /// URI-invalid set backslash, braces, pipe, caret, backtick, angle
  /// brackets and double quote (siklus318), plus the raw format /
  /// bidi controls IDNA disallows in a label (siklus339): soft
  /// hyphen, zero-width space, the bidi embeddings/overrides and
  /// isolates and word joiner. Uri.tryParse tolerates
  /// them all, so 'https://cdn.example.com/a\b.jpg' and a TMDB
  /// still_path '/a{b}.jpg' landed verbatim as stills, created meta
  /// records on their own and blocked the TMDB backfill behind them.
  /// Percent-encoded forms (%5C) and non-ASCII names are legitimate
  /// and unchanged.
  static final RegExp _junkImageChars =
      RegExp(r'[\s\x00-\x1f\x7f-\x9f\\{}|^`<>"\u00ad\u200b\u202a-\u202e\u2060\u2066-\u2069]');

  /// Whether the raw path or fragment component of [text] (a full
  /// http(s) URL when [isUrl], else a plain TMDB still path) carries a
  /// raw square bracket (siklus319). Brackets are gen-delims reserved
  /// for the host IP-literal: Uri.tryParse tolerates and normalises a
  /// raw '[b]' in the path to %5Bb%5D, so 'https://cdn.example.com/
  /// a[b].jpg' and a still_path '/a[b].jpg' landed verbatim, created
  /// meta on their own and blocked the TMDB backfill behind them.
  /// Only the path/fragment components are judged: a legitimate IPv6
  /// host ('https://[2001:db8::1]/a.jpg'), a query array key
  /// ('?x[]=1') and percent-encoded brackets (%5B%5D) stay unchanged,
  /// so a whole-URL bracket rejection would break real URLs.
  static bool _rawPathOrFragmentHasBrackets(String text,
      {bool isUrl = false}) {
    var rest = text;
    if (isUrl) {
      final schemeEnd = text.indexOf('://');
      if (schemeEnd < 0) return false;
      final authority = text.substring(schemeEnd + 3);
      final cut = authority.indexOf(RegExp(r'[/?#]'));
      if (cut < 0) return false;
      rest = authority.substring(cut);
    }
    final hash = rest.indexOf('#');
    final beforeFragment = hash < 0 ? rest : rest.substring(0, hash);
    final fragment = hash < 0 ? '' : rest.substring(hash + 1);
    final query = beforeFragment.indexOf('?');
    final path =
        query < 0 ? beforeFragment : beforeFragment.substring(0, query);
    return path.contains('[') ||
        path.contains(']') ||
        fragment.contains('[') ||
        fragment.contains(']');
  }

  /// Whether [text] carries a junk percent-escape anywhere in the
  /// URL (siklus340): an escape that is not "%" HEXDIG HEXDIG
  /// ('a%zzb.jpg', 'a%2.jpg', '?x=%zz'), an encoded C0/DEL control
  /// ('a%00b.jpg', 'a%0Ab.jpg', 'a%7Fb.jpg') or a UTF-8 escape
  /// decoding to a C1 control or a format/bidi control
  /// ('a%C2%80b.jpg', 'a%C2%ADb.jpg', 'a%E2%80%AEb.jpg',
  /// 'a%EF%BB%BFb.jpg'), including an overlong UTF-8 escape
  /// landing back on an ASCII control ('a%C0%80b.jpg',
  /// 'a%E0%80%80b.jpg'). The raw forms already fail closed above
  /// and the encoded host forms in labelCharsOk (siklus338/339),
  /// and the TMDB still_path sibling rejects the same escapes
  /// (siklus323/325), but Uri.tryParse tolerated them verbatim in
  /// the path/query/fragment, so a still that can never be a real
  /// image landed, created a meta record on its own and blocked
  /// the TMDB backfill behind it. A legitimate escape is
  /// unchanged: encoded space/reserved ('a%20b.jpg', 'a%22b.jpg',
  /// 'a%5Cb.jpg', siklus318), a UTF-8 name ('caf%C3%A9.jpg'),
  /// encoded NBSP, ZWNJ/ZWJ (CONTEXTJ), a literal percent
  /// ('a%25b.jpg', 'a%25C2%ADb.jpg') and a non-UTF-8 legacy byte
  /// ('a%E9b.jpg') all pass; only an invalid escape, an encoded
  /// C0/DEL control, or a valid UTF-8 escape landing on
  /// U+0080-U+009F / soft hyphen / zero-width space / a bidi
  /// embedding, override or isolate / word joiner / BOM fails
  /// closed.
  static bool _hasJunkPercentEscape(String text) {
    int? escapeByteAt(int i) {
      if (i + 2 >= text.length || text.codeUnitAt(i) != 0x25) return null;
      return int.tryParse(text.substring(i + 1, i + 3), radix: 16);
    }

    for (var i = 0; i < text.length; i++) {
      if (text.codeUnitAt(i) != 0x25) continue;
      final lead = escapeByteAt(i);
      if (lead == null) return true;
      if (lead < 0x20 || lead == 0x7f) return true;
      if (lead < 0xc0) {
        i += 2;
        continue;
      }
      final extra = lead <= 0xdf
          ? 1
          : lead <= 0xef
              ? 2
              : lead <= 0xf4
                  ? 3
                  : 0;
      if (extra == 0) {
        i += 2;
        continue;
      }
      var cp = lead & (extra == 1 ? 0x1f : extra == 2 ? 0x0f : 0x07);
      var valid = true;
      for (var k = 1; k <= extra; k++) {
        final cont = escapeByteAt(i + 3 * k);
        if (cont == null || cont < 0x80 || cont > 0xbf) {
          valid = false;
          break;
        }
        cp = (cp << 6) | (cont & 0x3f);
      }
      if (!valid) {
        i += 2;
        continue;
      }
      // A shape-valid but semantically invalid UTF-8 escape is junk
      // too (siklus342): a surrogate ('a%ED%A0%80b.jpg'), an
      // over-range code point ('a%F4%90%80%80b.jpg') or an overlong
      // form ('a%E0%9F%BFb.jpg', 'a%F0%8F%BF%BFb.jpg') is never
      // emitted by a legitimate UTF-8 encoder, and the host label
      // check (siklus336) already rejects the same forms, yet they
      // landed verbatim in the path/query/fragment, created a meta
      // record on their own and blocked the TMDB backfill behind
      // it. A well-formed escape ('caf%C3%A9.jpg', the U+0900 and
      // U+10000 boundaries), a legacy non-UTF-8 byte ('a%E9b.jpg',
      // 'a%FFb.jpg'), encoded ZWNJ/ZWJ (CONTEXTJ) and a literal
      // percent ('a%25ED%25A0%2580b.jpg') are unchanged.
      if (cp < 0x80 ||
          (extra == 2 && cp < 0x800) ||
          (extra == 3 && cp < 0x10000) ||
          (cp >= 0xd800 && cp <= 0xdfff) ||
          cp > 0x10ffff ||
          (cp >= 0x80 && cp <= 0x9f) ||
          cp == 0x00ad ||
          cp == 0x200b ||
          (cp >= 0x202a && cp <= 0x202e) ||
          cp == 0x2060 ||
          (cp >= 0x2066 && cp <= 0x2069) ||
          cp == 0xfeff) {
        return true;
      }
      i += 3 * extra + 2;
    }
    return false;
  }

  /// An http(s) image URL with a host, else null (siklus315), same
  /// rule title_logo_service._imageUrl applies to logo art: a junk
  /// non-blank AniZip image ('not a url', a javascript:/data: URI,
  /// a protocol-relative or relative path, 'https://' with no host)
  /// used to land as the episode still, which also satisfied the
  /// backfill's every-image-present check and blocked real TMDB
  /// stills behind it. Internal whitespace/control is junk too
  /// (siklus317), same rejection the TMDB still_path sibling above
  /// applies: Uri.tryParse tolerates a raw space/tab/newline/control
  /// in the path or host, so 'https://cdn.example.com/a b.jpg' landed
  /// verbatim, created a meta record on its own and blocked the TMDB
  /// backfill behind it. Edge spaces are already trimmed by _str, so
  /// only internal ones can reach here. Fail closed per field; a
  /// legitimate http(s) still (percent-encoded space included) is
  /// unchanged.
  static String? _imageUrl(Object? v) {
    final text = _str(v);
    if (text == null) return null;
    if (text.contains(_junkImageChars)) return null;
    if (_hasJunkPercentEscape(text)) return null;
    if (_rawPathOrFragmentHasBrackets(text, isUrl: true)) return null;
    final uri = Uri.tryParse(text);
    // Userinfo and an impossible port are junk too (siklus320):
    // Uri.tryParse tolerates 'https://user:pass@cdn.example.com/a.jpg',
    // the host-spoof 'https://cdn.example.com@evil.example/a.jpg' and
    // ports 0/65536+ verbatim, so a credentialed or spoofed still
    // landed, created a meta record on its own and blocked the TMDB
    // backfill behind it. A legitimate '@' in the path ('a@2x.jpg')
    // and a real port (1..65535) are unchanged.
    // An empty host label is junk too (siklus332): Uri.tryParse
    // tolerates 'https://.example.com/a.jpg',
    // 'https://example..com/a.jpg' and 'https://.com/a.jpg'
    // verbatim, so a still that can never resolve landed, created
    // a meta record on its own and blocked the TMDB backfill
    // behind it. One trailing dot is a legitimate FQDN root
    // ('example.com.') and localhost/IP/punycode hosts are
    // unchanged; only a remaining empty label fails closed.
    final host = uri?.host ?? '';
    final hostLabels =
        (host.endsWith('.') ? host.substring(0, host.length - 1) : host)
            .split('.');
    // A non-LDH label or impossible IPv4 host is junk too
    // (siklus333): Uri.tryParse tolerates '-cdn.example.com',
    // 'cdn-.example.com', 'cdn_x.example.com', '999.999.999.999',
    // '1.2.3.4.5' and leading-zero '0177.0.0.1' verbatim, so a
    // still that can never resolve as written landed, created a
    // meta record on its own and blocked the TMDB backfill behind
    // it. Interior hyphens ('cdn-1'), numeric subdomains
    // ('123.example.com'), a real dotted quad, localhost, IPv6,
    // punycode and unicode IDN hosts are unchanged; only a label
    // starting/ending with '-', an underscore label, or an
    // all-numeric host that is not a plain dotted quad
    // (4 labels, 0-255, no leading zero) fails closed.
    bool isNumericLabel(String label) =>
        label.isNotEmpty &&
        label.codeUnits.every((c) => c >= 0x30 && c <= 0x39);
    final allNumeric = hostLabels.every(isNumericLabel);
    final validQuad = allNumeric &&
        hostLabels.length == 4 &&
        hostLabels.every((label) =>
            label.length <= 3 &&
            (label == '0' || !label.startsWith('0')) &&
            int.parse(label) <= 255);
    // An oversized, hex-IP or %-reserved host is junk too
    // (siklus334): Uri.tryParse tolerates a 64-char label, a
    // 254-char host, '0x7f.0.0.1'/'0x7f000001' and a host label
    // carrying an encoded reserved char ('cdn%2fexample.com',
    // '%5c', '%3a', '%20', '%00') verbatim, so a still that can
    // never resolve as written landed, created a meta record on
    // its own and blocked the TMDB backfill behind it. A 63-char
    // label, a 253-char host (plus its FQDN trailing dot), an
    // encoded LDH/dot host Uri already decoded ('%63dn',
    // 'cdn%2eexample'), a UTF-8 IDN host ('m%C3%BCnchen'), a
    // hex-looking subdomain ('0x7f.example.com') and a mixed
    // TLD ('example.123abc') are unchanged; only a label over
    // 63, a stripped host over 253, an all numeric-or-0x host
    // with a hex label, or a %XX escape decoding to ASCII
    // fails closed.
    bool isHexLabel(String label) =>
        label.length > 2 &&
        label.startsWith('0x') &&
        label
            .substring(2)
            .codeUnits
            .every((c) =>
                (c >= 0x30 && c <= 0x39) || (c >= 0x61 && c <= 0x66));
    final hexIp = hostLabels.any(isHexLabel) &&
        hostLabels.every((label) => isNumericLabel(label) || isHexLabel(label));
    bool hasAsciiEscape(String label) {
      for (var i = 0; i + 2 < label.length; i++) {
        if (label[i] != '%') continue;
        final byte = int.tryParse(label.substring(i + 1, i + 3), radix: 16);
        if (byte != null && byte < 0x80) return true;
      }
      return false;
    }

    // A non-LDH label char is junk too (siklus335): Uri.tryParse
    // tolerates a sub-delim/tilde label ('cdn!.example.com',
    // 'cdn~', 'cdn$', 'cdn+', 'cdn,', 'cdn;', 'cdn=', 'cdn&',
    // "cdn'", 'cdn(', 'cdn)', 'cdn*') verbatim, so a still that
    // can never resolve as written landed, created a meta record
    // on its own and blocked the TMDB backfill behind it. An
    // invalid %-escape ('%zz') and '^`{|}' already fail closed
    // above (Uri re-encodes them to an ASCII escape), and an
    // underscore label already failed siklus333; this subsumes
    // it. LDH labels, a raw or %-encoded UTF-8 IDN host,
    // uppercase, localhost, a single label and an IPv6 literal
    // (its ':' host is exempt from the label-char check) are
    // unchanged; only a label char outside LDH / non-ASCII /
    // a %XX escape at or above 0x80 fails closed.
    // An invalid UTF-8 %-escape sequence is junk too (siklus336):
    // Uri.tryParse tolerates 'cdn%FF', a lone continuation
    // 'cdn%80', a truncated 'cdn%C3'/'cdn%E2%82', overlong
    // 'cdn%C0%80'/'cdn%E0%80%80', surrogate 'cdn%ED%A0%80' and
    // beyond-range 'cdn%F4%90%80%80'/'cdn%F5%80%80%80' host
    // labels verbatim, so a still whose host can never be a
    // real IDN label landed, created a meta record on its own
    // and blocked the TMDB backfill behind it. A well-formed
    // UTF-8 escape ('m%C3%BCnchen', '%E2%82%AC', '%F0%9F%98%80'),
    // a raw IDN host, punycode, localhost, a single label and
    // an IPv6 literal are unchanged; only a %-escape byte run
    // that is not strict UTF-8 (lead C2-DF/E0-EF/F0-F4 with its
    // continuations, no overlong/surrogate/over-range) fails
    // closed.
    // A %-encoded C1 control host label is junk too (siklus338):
    // Uri.tryParse tolerates 'cdn%C2%80', 'cdn%C2%85' and
    // 'cdn%C2%9F' verbatim, so the same U+0080-U+009F controls
    // siklus337 rejects inside a punycode label (and the raw
    // form now rejects above) landed percent-encoded, created a
    // meta record on its own and blocked the TMDB backfill
    // behind it. An encoded code point at or above U+00A0
    // ('m%C2%A0nchen', 'm%C3%BCnchen'), a raw IDN host,
    // punycode, localhost, a single label and an IPv6 literal
    // are unchanged; only a C2 escape whose continuation lands
    // in 80-9F fails closed. A one-char TLD ('example.x') is
    // still not claimed: a local resolver may answer it.
    // A %-encoded format/bidi host label is junk too
    // (siklus339): Uri.tryParse tolerates 'cdn%C2%AD' (soft
    // hyphen), 'cdn%E2%80%8B' (zero-width space),
    // 'cdn%E2%80%AE' (bidi override), 'cdn%E2%81%A6' (bidi
    // isolate), 'cdn%E2%81%A0' (word joiner) and
    // 'cdn%EF%BB%BF' (BOM) verbatim, so the same code points
    // the raw form now rejects above landed percent-encoded,
    // created a meta record on their own and blocked the TMDB
    // backfill behind it. ZWNJ/ZWJ (CONTEXTJ in IDNA, raw or
    // encoded), an encoded NBSP, a UTF-8 IDN host, punycode,
    // localhost, a single label and an IPv6 literal are
    // unchanged; only an escape decoding to soft hyphen,
    // zero-width space, a bidi embedding/override/isolate,
    // word joiner or BOM fails closed.
    // A noncharacter host label is junk too (siklus344):
    // U+FDD0-U+FDEF and the plane-final U+xFFFE/U+xFFFF are
    // DISALLOWED in IDNA (RFC 5892), so a label carrying one
    // raw, %-encoded or punycode-decoded below can never be a
    // real IDN/A-label, yet landed verbatim, created a meta
    // record on its own and blocked the TMDB backfill behind
    // it. The legitimate neighbour U+FDF2 (raw, encoded and
    // punycode), a UTF-8 IDN host, a real A-label and an
    // encoded noncharacter in the path are unchanged; only a
    // noncharacter inside the host label fails closed.
    bool isNoncharacter(int cp) =>
        (cp >= 0xfdd0 && cp <= 0xfdef) || (cp & 0xffff) >= 0xfffe;

    // A Private Use host label is junk too (siklus345):
    // U+E000-U+F8FF, U+F0000-U+FFFFD and U+100000-U+10FFFD are
    // DISALLOWED in IDNA (RFC 5892), so a label carrying one
    // raw, %-encoded or punycode-decoded below can never be a
    // real IDN/A-label, yet landed verbatim, created a meta
    // record on its own and blocked the TMDB backfill behind
    // it. The legitimate neighbour U+F900 (raw, encoded and
    // punycode), a UTF-8 IDN host, a real A-label and an
    // encoded Private Use code point in the path are
    // unchanged; only a Private Use code point inside the
    // host label fails closed.
    bool isPrivateUse(int cp) =>
        (cp >= 0xe000 && cp <= 0xf8ff) ||
        (cp >= 0xf0000 && cp <= 0xffffd) ||
        (cp >= 0x100000 && cp <= 0x10fffd);

    // A mark-initial host label is junk too (siklus346): an
    // IDNA label must not begin with a combining mark
    // (RFC 5891 4.2.3.2), and the whole Combining Diacritical
    // Marks block U+0300-U+036F is Mn, so a label starting
    // with one raw, %-encoded or punycode-decoded below can
    // never be a real IDN/A-label, yet landed verbatim,
    // created a meta record on its own and blocked the TMDB
    // backfill behind it. A mark after a letter mid-label
    // (raw, encoded and punycode), a UTF-8 IDN host, a real
    // A-label and an encoded mark in the path are unchanged;
    // only a label-initial mark fails closed.
    bool isCombiningMark(int cp) => cp >= 0x0300 && cp <= 0x036f;

    bool labelCharsOk(String label) {
      if (label.runes.any((cp) => isNoncharacter(cp) || isPrivateUse(cp))) {
        return false;
      }
      if (label.isNotEmpty && isCombiningMark(label.runes.first)) {
        return false;
      }
      int? escapeByteAt(int i) {
        if (i + 2 >= label.length || label.codeUnitAt(i) != 0x25) {
          return null;
        }
        return int.tryParse(label.substring(i + 1, i + 3), radix: 16);
      }

      // A context-invalid ZWNJ/ZWJ host label is junk too
      // (siklus343): CONTEXTJ (RFC 5892) only allows ZWNJ after a
      // joining context and ZWJ after a virama, so a label starting
      // with U+200C/U+200D or carrying one right after '-' (raw,
      // %-encoded or punycode-decoded below) can never be a real
      // IDN/A-label, yet landed verbatim, created a meta record on
      // its own and blocked the TMDB backfill behind it. A mid-label
      // ZWNJ/ZWJ after a letter (Persian joining, virama+ZWJ, the
      // encoded path form) and a real A-label are unchanged; only
      // the label-initial / after-hyphen positions fail closed.
      for (var i = 0; i < label.length; i++) {
        final c = label.codeUnitAt(i);
        if ((c == 0x200c || c == 0x200d) &&
            (i == 0 || label.codeUnitAt(i - 1) == 0x2d)) {
          return false;
        }
        if ((c >= 0x61 && c <= 0x7a) ||
            (c >= 0x30 && c <= 0x39) ||
            c == 0x2d ||
            c >= 0x80) {
          continue;
        }
        if (c == 0x25) {
          final lead = escapeByteAt(i);
          if (lead == null || lead < 0x80) return false;
          final int extra;
          final int lo;
          final int hi;
          if (lead >= 0xc2 && lead <= 0xdf) {
            extra = 1;
            lo = 0x80;
            hi = 0xbf;
          } else if (lead == 0xe0) {
            extra = 2;
            lo = 0xa0;
            hi = 0xbf;
          } else if (lead == 0xed) {
            extra = 2;
            lo = 0x80;
            hi = 0x9f;
          } else if (lead >= 0xe1 && lead <= 0xef) {
            extra = 2;
            lo = 0x80;
            hi = 0xbf;
          } else if (lead == 0xf0) {
            extra = 3;
            lo = 0x90;
            hi = 0xbf;
          } else if (lead == 0xf4) {
            extra = 3;
            lo = 0x80;
            hi = 0x8f;
          } else if (lead >= 0xf1 && lead <= 0xf3) {
            extra = 3;
            lo = 0x80;
            hi = 0xbf;
          } else {
            return false;
          }
          for (var k = 1; k <= extra; k++) {
            final cont = escapeByteAt(i + 3 * k);
            if (cont == null ||
                cont < (k == 1 ? lo : 0x80) ||
                cont > (k == 1 ? hi : 0xbf)) {
              return false;
            }
          }
          if (lead == 0xc2 && (escapeByteAt(i + 3) ?? 0xa0) <= 0x9f) {
            return false;
          }
          var cp = lead & (extra == 1 ? 0x1f : extra == 2 ? 0x0f : 0x07);
          for (var k = 1; k <= extra; k++) {
            cp = (cp << 6) | (escapeByteAt(i + 3 * k)! & 0x3f);
          }
          if ((isCombiningMark(cp) && i == 0) ||
              ((cp == 0x200c || cp == 0x200d) &&
                  (i == 0 || label.codeUnitAt(i - 1) == 0x2d)) ||
              cp == 0x00ad ||
              cp == 0x200b ||
              (cp >= 0x202a && cp <= 0x202e) ||
              cp == 0x2060 ||
              (cp >= 0x2066 && cp <= 0x2069) ||
              cp == 0xfeff ||
              isNoncharacter(cp) ||
              isPrivateUse(cp)) {
            return false;
          }
          i += 3 * extra + 2;
          continue;
        }
        return false;
      }
      return true;
    }

    // A broken punycode label is junk too (siklus337):
    // Uri.tryParse tolerates 'xn--a', 'xn--aa', 'xn--zzzzzzzz',
    // 'xn--b', 'xn--a-b', 'xn---a' and 'example.xn--a' verbatim,
    // so a still whose A-label IDNA decoding fails outright (or
    // lands on a C1 control) can never resolve, yet landed,
    // created a meta record on its own and blocked the TMDB
    // backfill behind it. A real A-label ('xn--mnchen-3ya',
    // 'xn--bcher-kva', 'xn--n3h', 'xn--wgv', TLD 'xn--p1ai',
    // uppercase included: Uri lowercases the host), a raw IDN
    // host, localhost, a dotted quad and an IPv6 literal are
    // unchanged; only an 'xn--' label that is not pure LDH or
    // whose RFC 3492 punycode does not decode completely to
    // code points at or above U+00A0, outside the surrogates
    // and U+10FFFF, with a non-ASCII result fails closed. A
    // one-char TLD ('example.x') is not claimed: a local
    // resolver may still answer it.
    bool punycodeOk(String label) {
      if (!label.startsWith('xn--')) return true;
      bool ldh(int c) =>
          (c >= 0x61 && c <= 0x7a) || (c >= 0x30 && c <= 0x39) || c == 0x2d;
      if (!label.codeUnits.every(ldh)) return false;
      final rest = label.substring(4);
      final delim = rest.lastIndexOf('-');
      final basic = delim < 0 ? '' : rest.substring(0, delim);
      final encoded = delim < 0 ? rest : rest.substring(delim + 1);
      if (encoded.isEmpty) return false;
      final output = basic.codeUnits.toList();
      var n = 128;
      var i = 0;
      var bias = 72;
      var idx = 0;
      int adapt(int delta, int numPoints, bool first) {
        delta = first ? delta ~/ 700 : delta ~/ 2;
        delta += delta ~/ numPoints;
        var k = 0;
        while (delta > 455) {
          delta ~/= 35;
          k += 36;
        }
        return k + 36 * delta ~/ (delta + 38);
      }

      while (idx < encoded.length) {
        final oldI = i;
        var w = 1;
        for (var k = 36;; k += 36) {
          if (idx >= encoded.length) return false;
          final c = encoded.codeUnitAt(idx++);
          final digit = c >= 0x61 && c <= 0x7a
              ? c - 0x61
              : c >= 0x30 && c <= 0x39
                  ? c - 0x30 + 26
                  : -1;
          if (digit < 0) return false;
          i += digit * w;
          if (i > 0x110000 * 64) return false;
          final t = k <= bias ? 1 : (k >= bias + 26 ? 26 : k - bias);
          if (digit < t) break;
          w *= 36 - t;
          if (w > 1 << 40) return false;
        }
        final outLen = output.length + 1;
        bias = adapt(i - oldI, outLen, oldI == 0);
        n += i ~/ outLen;
        i %= outLen;
        if (n < 0xa0 || n > 0x10ffff || (n >= 0xd800 && n <= 0xdfff)) {
          return false;
        }
        output.insert(i, n);
        i++;
      }
      for (var j = 0; j < output.length; j++) {
        if (isNoncharacter(output[j]) || isPrivateUse(output[j])) {
          return false;
        }
        if (j == 0 && isCombiningMark(output[j])) {
          return false;
        }
        if ((output[j] == 0x200c || output[j] == 0x200d) &&
            (j == 0 || output[j - 1] == 0x2d)) {
          return false;
        }
      }
      return output.any((c) => c >= 0x80);
    }

    final strippedHost =
        host.endsWith('.') ? host.substring(0, host.length - 1) : host;
    final hostOk = strippedHost.length <= 253 &&
        !hexIp &&
        hostLabels.every((label) =>
            label.isNotEmpty &&
            label.length <= 63 &&
            !label.startsWith('-') &&
            !label.endsWith('-') &&
            (host.contains(':') || labelCharsOk(label)) &&
            punycodeOk(label) &&
            !hasAsciiEscape(label)) &&
        (!allNumeric || validQuad);
    // An empty userinfo is junk too (siklus341): Uri.tryParse
    // tolerates 'https://@cdn.example.com/a.jpg' (and the http,
    // port, IPv6, localhost and dotted-quad forms) verbatim with
    // an empty userInfo, so the siklus320 userInfo check above
    // never saw it and a degenerate authority no real CDN emits
    // landed, created a meta record on its own and blocked the
    // TMDB backfill behind it. Only a raw '@' inside the
    // authority fails closed; a legitimate '@' in the path
    // ('a@2x.jpg'), query or fragment, an encoded '%40', a real
    // port and an FQDN trailing dot are unchanged. A non-empty
    // userinfo already fails closed above, so this is exactly
    // the empty-userinfo remainder.
    final schemeEnd = text.indexOf('://');
    final authority = schemeEnd < 0 ? '' : text.substring(schemeEnd + 3);
    final authorityCut = authority.indexOf(RegExp(r'[/?#]'));
    final authorityOnly =
        authorityCut < 0 ? authority : authority.substring(0, authorityCut);
    final hasAuthorityAt = authorityOnly.contains('@');
    return (uri != null &&
            uri.host.isNotEmpty &&
            hostOk &&
            !hasAuthorityAt &&
            uri.userInfo.isEmpty &&
            (!uri.hasPort || (uri.port >= 1 && uri.port <= 65535)) &&
            (uri.scheme == 'https' || uri.scheme == 'http'))
        ? text
        : null;
  }

  /// Build a record; return null when every field is empty (nothing to merge).
  static EpisodeMeta? _meta({
    Object? title,
    Object? overview,
    Object? image,
    Object? rating,
    Object? runtime,
    Object? airDate,
  }) {
    final t = _str(title);
    final o = _str(overview);
    final img = _imageUrl(image);
    // AniZip rating is a string ("8.02"); TMDB vote_average is a num.
    // Non-finite junk fails closed per field (siklus307): an infinite
    // rating (num or the string 'Infinity') passes a bare r > 0 check and
    // poisons the UI, and a non-finite runtime throws on toInt, killing
    // the whole season parse over one junk entry. Other fields survive.
    final r = rating is num ? rating.toDouble() : _plainRating(rating);
    final rt = runtime is num
        ? (runtime.isFinite ? runtime.toInt() : null)
        : _plainRuntime(runtime);
    final d = _airDate(airDate);
    // Finite but impossible values fail closed too (siklus310): both
    // sources rate on a 0-10 scale and ship runtime in minutes, so a
    // rating of 999 or a runtime of 100000000 is junk, not data. A full
    // day caps runtime; every legitimate episode sits far below it.
    final rating0 =
        (r != null && r.isFinite && r > 0 && r <= 10) ? r : null;
    final runtime0 = (rt != null && rt > 0 && rt <= 1440) ? rt : null;
    if (t == null &&
        o == null &&
        img == null &&
        rating0 == null &&
        runtime0 == null &&
        d == null) {
      return null;
    }
    return (
      title: t,
      overview: o,
      image: ImageUrl.fromNullable(img),
      rating: rating0,
      runtime: runtime0,
      airDate: d,
    );
  }

  /// A TMDB season-info field as an int, 0 when junk (siklus309): a
  /// string/bool/map cast or an infinite toInt must never throw. A
  /// fractional value is junk too (siklus312): 1.9 truncated onto
  /// season 1 and 2.9 onto a count of 2, landing stills on the wrong
  /// episodes and shifting absoluteBase for every later season.
  static int _seasonInfoInt(Object? v) =>
      (v is num && v.isFinite && v == v.roundToDouble()) ? v.toInt() : 0;

  /// The episode's integer number when it has one (skips half-episode 12.5s).
  /// A non-finite number merges nothing (siklus309): infinity equals its
  /// own roundToDouble, so the bare check reached toInt and threw,
  /// killing the whole enrich over one junk episode.
  static int? _intNumber(Episode e) =>
      (e.number != null &&
              e.number!.isFinite &&
              e.number! == e.number!.roundToDouble())
          ? e.number!.toInt()
          : null;
}

/// Return a copy of [eps] where each episode carries the extras from [lookup]
/// (null → unchanged). The still and air date are filled ONLY when the source
/// left them empty, so a source's own per-episode data always wins. Titles land
/// in [Episode.metaTitle]; the UI decides whether to prefer it.
List<Episode> mergeMeta(
  List<Episode> eps,
  EpisodeMeta? Function(Episode) lookup,
) {
  var changed = false;
  final out = [
    for (final e in eps)
      () {
        final m = lookup(e);
        if (m == null) return e;
        changed = true;
        final noThumb = e.thumbnail == null || e.thumbnail!.isEmpty;
        final noDate = e.date == null || e.date!.isEmpty;
        return e.copyWith(
          description: m.overview,
          metaTitle: m.title,
          thumbnail: noThumb ? m.image : null,
          date: noDate ? m.airDate : null,
          rating: m.rating,
          runtimeMinutes: m.runtime,
        );
      }(),
  ];
  return changed ? out : eps;
}
