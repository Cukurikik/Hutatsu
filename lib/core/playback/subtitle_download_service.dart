import 'dart:io';

import 'package:archive/archive.dart';
import 'package:dio/dio.dart';
import 'package:hutatsu/core/network/network_client.dart';
import 'package:hutatsu/core/network/public_https_url.dart';
import 'package:path_provider/path_provider.dart';

import '../locator/service_locator.dart';
import '../metadata/tmdb.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

final _unsafeTokenChars = RegExp(r'[^A-Za-z0-9_-]');

/// Online subtitle lookup for the auto-download feature, in two tiers:
///
///  1. **Stremio OpenSubtitles v3 addon** (https://opensubtitles-v3.strem.io) —
///     keyless, great for English/European languages. Tried first.
///  2. **SubDL** (https://api.subdl.com) — used as a fallback for languages the
///     Stremio addon omits (Hindi, Tamil, Telugu, Bengali, Urdu, Malayalam…).
///     Needs a free API key baked into [subDlApiKey]; when that's empty the
///     SubDL tier is skipped entirely and only the keyless Stremio tier runs.
///
/// Returns records with a direct SRT/VTT [url] and the source [lang] string.
/// Never throws — returns `[]` on no-match or any network/parse error.
class SubtitleDownloadService {
  SubtitleDownloadService({Dio? dio})
    : _dio =
          dio ??
          NetworkClientProfile.subtitleDownload.create();

  final Dio _dio;

  static const String _stremioBase = 'https://opensubtitles-v3.strem.io';

  static const int _maxZipBytes = 10 * 1024 * 1024;
  static const int _maxSubtitleBytes = 4 * 1024 * 1024;

  // ── SubDL ──────────────────────────────────────────────────────────────────
  // Free API key from subdl.com. Injected at build time (NOT committed — the
  // repo is public) via `--dart-define-from-file=secrets.json` (gitignored) or
  // `--dart-define=SUBDL_API_KEY=...`. Empty when unset → SubDL tier disabled
  // (keyless Stremio only). SubDL's free tier has no download cap (~2000
  // searches/day shared across installs).
  static const String subDlApiKey =
      String.fromEnvironment('SUBDL_API_KEY', defaultValue: '');
  static const String _subDlApi = 'https://api.subdl.com/api/v1';
  static const String _subDlCdn = 'https://dl.subdl.com';

  /// Finds subtitles for a title in the given language.
  ///
  /// [iso2] is the ISO-639-2 code (e.g. `'hin'`) used by the Stremio tier;
  /// [iso1] is the ISO-639-1 code (e.g. `'hi'`) used (uppercased) by SubDL.
  ///
  /// Resolution order for the id: [imdbId] → TMDB external_ids for [tmdbId] →
  /// TMDB title search for [title]. For series pass `isTv = true` with [season]
  /// and [episode]. Never throws — returns `[]` on any error.
  Future<List<({String lang, WebUrl url})>> find({
    ImdbId? imdbId,
    TmdbId? tmdbId,
    bool isTv = false,
    int? season,
    int? episode,
    String? title,
    int? year,
    required String iso2,
    String iso1 = '',
  }) async {
    // Identity fail-closed (AY29): a series request without both
    // season and episode must never fall back to the movie lookup
    // with the series id — that returns another title's subtitles.
    if (isTv && (season == null || episode == null)) return const [];
    if ((season != null && season < 0) || (episode != null && episode < 0)) {
      return const [];
    }
    final resolvedImdb = await _resolveImdbId(
      imdbId: imdbId,
      tmdbId: tmdbId,
      isTv: isTv,
      title: title,
      year: year,
    );

    // 1. Keyless Stremio tier (needs an IMDb id).
    if (resolvedImdb != null && resolvedImdb.isNotEmpty) {
      final stremio = await _findStremio(resolvedImdb, isTv, season, episode, iso2);
      if (stremio.isNotEmpty) return stremio;
    }

    // 2. SubDL fallback (covers languages Stremio omits). Only when keyed.
    if (subDlApiKey.isNotEmpty && iso1.trim().isNotEmpty) {
      return _findSubDl(
        imdbId: ImdbId.fromNullable(resolvedImdb),
        tmdbId: tmdbId,
        isTv: isTv,
        season: season,
        episode: episode,
        title: title,
        iso1Upper: iso1.trim().toUpperCase(),
      );
    }
    return const [];
  }

  /// Stremio OpenSubtitles v3 addon lookup. Filters by ISO-639-2 [iso2].
  Future<List<({String lang, WebUrl url})>> _findStremio(
    String imdb,
    bool isTv,
    int? season,
    int? episode,
    String iso2,
  ) async {
    try {
      // The id is interpolated into the provider path, so only a
      // clean IMDb id may reach it (no path/query injection).
      if (!RegExp(r'^tt[0-9]+$').hasMatch(imdb)) return const [];
      final String resourcePath;
      if (isTv) {
        if (season == null || episode == null) return const [];
        resourcePath =
            '$_stremioBase/subtitles/series/$imdb:$season:$episode.json';
      } else {
        resourcePath = '$_stremioBase/subtitles/movie/$imdb.json';
      }
      final res = await _dio.get<Map<String, dynamic>>(resourcePath);
      final subtitlesList = res.data?['subtitles'];
      if (subtitlesList is! List) return const [];
      final filter = iso2.trim().toLowerCase();
      final out = <({String lang, WebUrl url})>[];
      for (final item in subtitlesList) {
        if (item is! Map) continue;
        final lang = (item['lang'] as String?)?.trim() ?? '';
        final url = (item['url'] as String?)?.trim() ?? '';
        if (url.isEmpty) continue;
        // Provider-chosen URL: public http(s) only, never
        // loopback/LAN/metadata/file (AY29 anti-SSRF).
        final uri = Uri.tryParse(url);
        if (uri == null || !isPublicHttpUrl(uri)) continue;
        if (lang.toLowerCase() == filter) out.add((lang: lang, url: WebUrl(url)));
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  /// SubDL lookup, filtered to [iso1Upper] (uppercase ISO-639-1, e.g. `'HI'`).
  /// Uses `unpack=1` so the response carries direct `.srt` file URLs (no ZIP
  /// extraction needed). Identifier preference: imdb_id → tmdb_id → film_name.
  Future<List<({String lang, WebUrl url})>> _findSubDl({
    ImdbId? imdbId,
    TmdbId? tmdbId,
    bool isTv = false,
    int? season,
    int? episode,
    String? title,
    required String iso1Upper,
  }) async {
    if (subDlApiKey.isEmpty) return const [];
    try {
      final params = <String, dynamic>{
        'api_key': subDlApiKey,
        'languages': iso1Upper,
        'type': isTv ? 'tv' : 'movie',
        'unpack': 1,
        'subs_per_page': 30,
      };
      final imdb = imdbId?.trim() ?? '';
      if (imdb.isNotEmpty) {
        params['imdb_id'] = imdb;
      } else if (tmdbId != null) {
        params['tmdb_id'] = tmdbId;
      } else if ((title?.trim() ?? '').isNotEmpty) {
        params['film_name'] = title!.trim();
      } else {
        return const [];
      }
      if (isTv && season != null) params['season_number'] = season;
      if (isTv && episode != null) params['episode_number'] = episode;

      final res = await _dio.get<Map<String, dynamic>>(
        '$_subDlApi/subtitles',
        queryParameters: params,
      );
      final subs = res.data?['subtitles'];
      if (subs is! List) return const [];

      // SubDL serves each subtitle as a ZIP (the `url` field). Download +
      // extract the first candidate whose archive yields a usable subtitle
      // file, write it to a temp file, and return that local path (mpv loads
      // .srt/.ssa/.ass/.vtt). `url` already carries the api_key.
      for (final item in subs) {
        if (item is! Map) continue;
        final lang =
            (item['language'] as String?)?.trim() ??
            (item['lang'] as String?)?.trim() ??
            iso1Upper;
        final rel = (item['url'] as String?)?.trim() ?? '';
        if (rel.isEmpty) continue;
        final zipUrl = _subDlUrl(rel);
        if (zipUrl.isEmpty) continue;
        final path = await _downloadAndExtractSub(DownloadUrl(zipUrl));
        if (path != null) return [(lang: lang, url: WebUrl(path))];
      }
      return const [];
    } catch (_) {
      return const [];
    }
  }

  /// Absolute SubDL download URL ([u] is relative to the SubDL CDN).
  /// Absolute URLs from the provider are accepted only as public
  /// https; relative paths resolve against the SubDL CDN. Anything
  /// else (private host, plain http to a stranger, file:) yields an
  /// empty URL the caller skips.
  SubtitleUrl _subDlUrl(String u) {
    if (u.startsWith('http://') || u.startsWith('https://')) {
      final uri = Uri.tryParse(u);
      if (uri == null || !isPublicHttpsUrl(uri)) return SubtitleUrl('');
      return SubtitleUrl(u);
    }
    if (u.contains('://')) return SubtitleUrl('');
    return SubtitleUrl('$_subDlCdn${u.startsWith('/') ? '' : '/'}$u');
  }

  /// Downloads a SubDL subtitle ZIP and extracts the first subtitle file to a
  /// temp file, returning its path (or null on any failure).
  Future<String?> _downloadAndExtractSub(DownloadUrl zipUrl) async {
    try {
      final res = await _dio.get<List<int>>(
        zipUrl,
        options: Options(responseType: ResponseType.bytes),
      );
      final bytes = res.data;
      if (bytes == null || bytes.isEmpty) return null;
      // Cap the archive and the extracted subtitle (AY29): a
      // provider-chosen ZIP must not exhaust memory/disk.
      if (bytes.length > _maxZipBytes) return null;
      final archive = ZipDecoder().decodeBytes(bytes);
      for (final file in archive) {
        if (!file.isFile) continue;
        final name = file.name.toLowerCase();
        final dot = name.lastIndexOf('.');
        final ext = dot >= 0 ? name.substring(dot) : '';
        if (ext == '.srt' ||
            ext == '.ssa' ||
            ext == '.ass' ||
            ext == '.vtt' ||
            ext == '.sub') {
          final segs = Uri.tryParse(zipUrl)?.pathSegments ?? const <String>[];
          final token = (segs.isNotEmpty ? segs.last : 'sub')
              .replaceAll(_unsafeTokenChars, '');
          final content = file.content as List<int>;
          if (content.length > _maxSubtitleBytes) return null;
          final dir = await getTemporaryDirectory();
          final out = File('${dir.path}/hutatsu-subdl-$token$ext');
          await out.writeAsBytes(content);
          return out.path;
        }
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Resolves the IMDb id from [imdbId] (preferred) or via a TMDB external_ids
  /// lookup for [tmdbId]. When both are absent but [title] is non-empty,
  /// searches TMDB by title to obtain a tmdbId first, then continues with the
  /// external_ids lookup. Returns `null` when no usable id can be resolved.
  Future<String?> _resolveImdbId({
    ImdbId? imdbId,
    TmdbId? tmdbId,
    bool isTv = false,
    String? title,
    int? year,
  }) async {
    final trimmed = imdbId?.trim() ?? '';
    if (trimmed.isNotEmpty) return trimmed;

    // When no tmdbId is provided but we have a title, search TMDB to get one.
    TmdbId? resolvedTmdbId = tmdbId;
    if (resolvedTmdbId == null) {
      final t = title?.trim() ?? '';
      if (t.isEmpty) return null;
      resolvedTmdbId = TmdbId.fromNullable(await _searchTmdbId(t, isTv: isTv, year: year));
      if (resolvedTmdbId == null) return null;
    }

    try {
      // Reuse the shared Dio instance whose interceptor injects the TMDB
      // api_key query parameter for all requests to api.themoviedb.org.
      final tmdbDio = sl<Dio>();
      final path = isTv
          ? '${Tmdb.base}/tv/$resolvedTmdbId/external_ids'
          : '${Tmdb.base}/movie/$resolvedTmdbId/external_ids';
      final res = await tmdbDio.get<Map<String, dynamic>>(path);
      final id = res.data?['imdb_id'] as String?;
      return (id?.trim().isNotEmpty ?? false) ? id!.trim() : null;
    } catch (_) {
      return null;
    }
  }

  /// Searches TMDB for [title] and returns the first result's id, or null.
  /// Only called when no imdbId/tmdbId is available — never on the fast path.
  Future<int?> _searchTmdbId(String title, {bool isTv = false, int? year}) async {
    try {
      final tmdbDio = sl<Dio>();
      final kind = isTv ? 'tv' : 'movie';
      final params = <String, dynamic>{'query': title};
      if (year != null) {
        params[isTv ? 'first_air_date_year' : 'year'] = year;
      }
      final res = await tmdbDio.get<Map<String, dynamic>>(
        '${Tmdb.base}/search/$kind',
        queryParameters: params,
      );
      final results = res.data?['results'];
      if (results is! List || results.isEmpty) return null;
      // Identity (AY29): never take the first hit blindly — the
      // candidate's title must match the query (normalized) and,
      // when a year is known, its release year must match too.
      String norm(Object? v) =>
          (v as String? ?? '').toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
      final wanted = norm(title);
      for (final item in results) {
        if (item is! Map) continue;
        final names = [
          norm(item['title']),
          norm(item['name']),
          norm(item['original_title']),
          norm(item['original_name']),
        ];
        if (!names.contains(wanted)) continue;
        if (year != null) {
          final date =
              (item['release_date'] as String?) ??
              (item['first_air_date'] as String?) ??
              '';
          if (!date.startsWith('$year')) continue;
        }
        return (item['id'] as num?)?.toInt();
      }
      return null;
    } catch (_) {
      return null;
    }
  }
}
