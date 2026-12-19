import 'package:dio/dio.dart';

/// Read-only anime metadata surface over two public, key-less catalogues:
/// Jikan (MyAnimeList data, `api.jikan.moe/v4`) first, Kitsu
/// (`kitsu.app/api/edge`, JSON:API) as the fallback.
///
/// Why this exists: AniList disabled unauthenticated API access and the
/// owner cannot register there, so an id-less anime title could no longer
/// resolve its MAL id anonymously. Jikan needs no key and no OAuth and
/// carries the MAL id directly; Kitsu needs no key for public reads and
/// covers titles Jikan misses. Neither service is a tracker here — nothing
/// is written, no account is touched, and no credential is sent.
///
/// Safety shape, same as the rest of the metadata layer:
///  * a caller-supplied gate is checked before any request and again
///    after it lands — identity unloaded / Kids / incognito (as wired in
///    DI) means no request at all, and a gate that closes mid-flight
///    discards the answer instead of caching it;
///  * adult entries are dropped unless the caller explicitly allows
///    them, and the Jikan request itself asks for `sfw` results then;
///  * every field is sanitised (caps, ranges, https-only covers) — a
///    hostile or broken payload degrades to fewer summaries, never to
///    unbounded strings or a guessed id;
///  * Jikan's public rate limit (3 req/s, 60/min) is respected by
///    caching answers for hours and by a cooldown after a 429 instead
///    of retrying;
///  * nothing is logged — titles and queries stay out of logs.
enum AnimeMetadataSource { jikan, kitsu }

/// One sanitised anime summary from either catalogue.
class AnimeMetadataSummary {
  const AnimeMetadataSummary({
    required this.source,
    required this.externalId,
    required this.title,
    this.malId,
    this.englishTitle,
    this.synopsis,
    this.scorePercent,
    this.episodes,
    this.year,
    this.coverUrl,
    this.genres = const [],
    this.isAdult = false,
  });

  final AnimeMetadataSource source;

  /// The catalogue's own id (MAL id as text for Jikan, Kitsu id for Kitsu).
  final String externalId;

  /// MyAnimeList id when the catalogue carries one (Jikan always does).
  final int? malId;
  final String title;
  final String? englishTitle;
  final String? synopsis;

  /// Community score normalised to 0–100 (Jikan's 0–10 scaled up).
  final double? scorePercent;
  final int? episodes;
  final int? year;

  /// https cover art, or null. Never a credentialed or plain-http URL.
  final String? coverUrl;
  final List<String> genres;
  final bool isAdult;
}

typedef AnimeMetadataGate = bool Function();

class JikanKitsuMetadataClient {
  JikanKitsuMetadataClient(
    this._dio, {
    AnimeMetadataGate? gate,
    DateTime Function()? now,
  }) : _gate = gate,
       _now = now ?? DateTime.now;

  final Dio _dio;
  final AnimeMetadataGate? _gate;
  final DateTime Function() _now;

  static const String jikanBase = 'https://api.jikan.moe/v4';
  static const String kitsuBase = 'https://kitsu.app/api/edge';
  static const Duration _cacheTtl = Duration(hours: 6);
  static const Duration _emptyCacheTtl = Duration(minutes: 10);
  static const Duration _jikanCooldown = Duration(seconds: 60);
  static const int _maxCacheEntries = 64;

  final _cache =
      <String, ({DateTime expires, List<AnimeMetadataSummary> items})>{};
  DateTime? _jikanCooldownUntil;

  bool get _gateOpen {
    try {
      return _gate?.call() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Search anime by [title]. Jikan first; Kitsu only when Jikan answers
  /// with nothing usable or fails. Empty on any failure — metadata is
  /// best-effort and must never break Detail.
  Future<List<AnimeMetadataSummary>> searchAnime(
    String title, {
    bool allowAdult = false,
    int limit = 8,
  }) async {
    final query = _cap(title.trim(), 120);
    if (query.isEmpty || !_gateOpen) return const [];
    final cappedLimit = limit.clamp(1, 25);
    final key = '${_norm(query)}|$allowAdult|$cappedLimit';
    final hit = _cache[key];
    if (hit != null && _now().isBefore(hit.expires)) return hit.items;

    var items = const <AnimeMetadataSummary>[];
    final cooldown = _jikanCooldownUntil;
    if (cooldown == null || !_now().isBefore(cooldown)) {
      items = await _searchJikan(query, allowAdult, cappedLimit);
    }
    if (items.isEmpty && _gateOpen) {
      items = await _searchKitsu(query, allowAdult, cappedLimit);
    }
    if (!_gateOpen) return const [];

    if (_cache.length >= _maxCacheEntries) _cache.clear();
    _cache[key] = (
      expires: _now().add(items.isEmpty ? _emptyCacheTtl : _cacheTtl),
      items: items,
    );
    return items;
  }

  /// The MAL id for [title] only on a confident match: an exact
  /// normalised title (or English title) and, when [year] is known, a
  /// release year within ±1. With no year, exactly one exact match must
  /// exist. Anything else is null — a wrong id poisons the scrobbler,
  /// the filler lookup and the tracker binding, so no guessing.
  Future<int?> confidentMalId(String title, {int? year}) async {
    final items = await searchAnime(title);
    return pickConfidentMalId(title, year, items);
  }

  static int? pickConfidentMalId(
    String title,
    int? year,
    List<AnimeMetadataSummary> items,
  ) {
    final q = _norm(title);
    if (q.isEmpty) return null;
    final exact = <AnimeMetadataSummary>[];
    for (final item in items) {
      if (item.malId == null || item.isAdult) continue;
      if (_norm(item.title) == q ||
          (item.englishTitle != null && _norm(item.englishTitle!) == q)) {
        exact.add(item);
      }
    }
    if (year != null) {
      for (final item in exact) {
        final y = item.year;
        if (y != null && (y - year).abs() <= 1) return item.malId;
      }
      return null;
    }
    final ids = exact.map((e) => e.malId).toSet();
    return ids.length == 1 ? ids.single : null;
  }

  Future<List<AnimeMetadataSummary>> _searchJikan(
    String query,
    bool allowAdult,
    int limit,
  ) async {
    try {
      final res = await _dio.get<dynamic>(
        '$jikanBase/anime',
        queryParameters: {
          'q': query,
          'limit': limit,
          if (!allowAdult) 'sfw': true,
        },
        options: Options(
          receiveTimeout: const Duration(seconds: 8),
          headers: const {'Accept': 'application/json'},
        ),
      );
      return parseJikanSearch(res.data, limit: limit)
          .where((e) => allowAdult || !e.isAdult)
          .toList(growable: false);
    } on DioException catch (e) {
      if (e.response?.statusCode == 429) {
        _jikanCooldownUntil = _now().add(_jikanCooldown);
      }
      return const [];
    } catch (_) {
      return const [];
    }
  }

  Future<List<AnimeMetadataSummary>> _searchKitsu(
    String query,
    bool allowAdult,
    int limit,
  ) async {
    try {
      final res = await _dio.get<dynamic>(
        '$kitsuBase/anime',
        queryParameters: {'filter[text]': query, 'page[limit]': limit},
        options: Options(
          receiveTimeout: const Duration(seconds: 8),
          headers: const {'Accept': 'application/vnd.api+json'},
        ),
      );
      return parseKitsuSearch(res.data, limit: limit)
          .where((e) => allowAdult || !e.isAdult)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  /// Pure parser for a Jikan v4 search body (`{data: [...]}`).
  static List<AnimeMetadataSummary> parseJikanSearch(
    dynamic body, {
    int limit = 25,
  }) {
    final data = body is Map ? body['data'] : null;
    if (data is! List) return const [];
    final out = <AnimeMetadataSummary>[];
    final seen = <int>{};
    for (final raw in data) {
      if (out.length >= limit) break;
      if (raw is! Map) continue;
      final malId = _positiveInt(raw['mal_id']);
      final title = _text(raw['title'], 200);
      if (malId == null || title == null || !seen.add(malId)) continue;
      final genres = _names([
        ..._list(raw['genres']),
        ..._list(raw['themes']),
        ..._list(raw['demographics']),
      ]);
      final rating = _text(raw['rating'], 40) ?? '';
      final score = _num(raw['score']);
      out.add(
        AnimeMetadataSummary(
          source: AnimeMetadataSource.jikan,
          externalId: '$malId',
          malId: malId,
          title: title,
          englishTitle: _text(raw['title_english'], 200),
          synopsis: _text(raw['synopsis'], 2000),
          scorePercent: (score != null && score >= 0 && score <= 10)
              ? score * 10
              : null,
          episodes: _boundedInt(raw['episodes'], 1, 100000),
          year:
              _year(raw['year']) ??
              _yearFromDate(_map(raw['aired'])?['from']),
          coverUrl: _httpsUrl(
            _map(_map(raw['images'])?['jpg'])?['large_image_url'] ??
                _map(_map(raw['images'])?['jpg'])?['image_url'],
          ),
          genres: genres,
          isAdult:
              rating.startsWith('Rx') ||
              genres.any(
                (g) => g.toLowerCase() == 'hentai' ||
                    g.toLowerCase() == 'erotica',
              ),
        ),
      );
    }
    return out;
  }

  /// Pure parser for a Kitsu JSON:API search body
  /// (`{data: [{id, type, attributes: {...}}]}`).
  static List<AnimeMetadataSummary> parseKitsuSearch(
    dynamic body, {
    int limit = 25,
  }) {
    final data = body is Map ? body['data'] : null;
    if (data is! List) return const [];
    final out = <AnimeMetadataSummary>[];
    final seen = <String>{};
    for (final raw in data) {
      if (out.length >= limit) break;
      if (raw is! Map || raw['type'] != 'anime') continue;
      final id = _text(raw['id']?.toString(), 40);
      final attrs = _map(raw['attributes']);
      if (id == null || attrs == null || !seen.add(id)) continue;
      final titles = _map(attrs['titles']);
      final title =
          _text(attrs['canonicalTitle'], 200) ??
          _text(titles?['en_jp'], 200) ??
          _text(titles?['en'], 200);
      if (title == null) continue;
      final rating = double.tryParse('${attrs['averageRating'] ?? ''}');
      final poster = _map(attrs['posterImage']);
      out.add(
        AnimeMetadataSummary(
          source: AnimeMetadataSource.kitsu,
          externalId: id,
          title: title,
          englishTitle: _text(titles?['en'], 200),
          synopsis: _text(attrs['synopsis'], 2000),
          scorePercent:
              (rating != null &&
                  rating.isFinite &&
                  rating >= 0 &&
                  rating <= 100)
              ? rating
              : null,
          episodes: _boundedInt(attrs['episodeCount'], 1, 100000),
          year: _yearFromDate(attrs['startDate']),
          coverUrl: _httpsUrl(
            poster?['large'] ?? poster?['original'] ?? poster?['medium'],
          ),
          isAdult: attrs['nsfw'] == true || attrs['ageRating'] == 'R18',
        ),
      );
    }
    return out;
  }

  static String _norm(String s) =>
      s.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');

  static String _cap(String s, int max) =>
      s.length <= max ? s : s.substring(0, max);

  static Map<dynamic, dynamic>? _map(dynamic v) => v is Map ? v : null;

  static List<dynamic> _list(dynamic v) => v is List ? v : const [];

  static String? _text(dynamic v, int max) {
    if (v is! String) return null;
    final t = v.trim();
    return t.isEmpty ? null : _cap(t, max);
  }

  static double? _num(dynamic v) =>
      v is num && v.isFinite ? v.toDouble() : null;

  static int? _positiveInt(dynamic v) {
    final n = _num(v);
    if (n == null || n != n.roundToDouble() || n <= 0 || n > 100000000) {
      return null;
    }
    return n.toInt();
  }

  static int? _boundedInt(dynamic v, int min, int max) {
    final n = _positiveInt(v);
    return (n != null && n >= min && n <= max) ? n : null;
  }

  static int? _year(dynamic v) {
    final n = _positiveInt(v);
    return (n != null && n >= 1900 && n <= 2100) ? n : null;
  }

  static int? _yearFromDate(dynamic v) {
    if (v is! String || v.length < 4) return null;
    return _year(int.tryParse(v.substring(0, 4)));
  }

  static String? _httpsUrl(dynamic v) {
    if (v is! String) return null;
    final uri = Uri.tryParse(v.trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return null;
    }
    return uri.toString();
  }

  static List<String> _names(List<dynamic> raw) {
    final out = <String>[];
    final seen = <String>{};
    for (final entry in raw) {
      final name = _text(_map(entry)?['name'], 60);
      if (name != null && seen.add(name.toLowerCase())) out.add(name);
      if (out.length >= 12) break;
    }
    return out;
  }
}
