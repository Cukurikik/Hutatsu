import 'package:dio/dio.dart';
import 'package:hutatsu/core/collections/dedupe.dart';
import 'package:hutatsu/core/network/network_client.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Lightweight title autocomplete for the search field. Per debounced keystroke
/// it fires two fast metadata calls IN PARALLEL — AniList (anime) + TMDB
/// (movies/TV via the keyless proxy) — and interleaves a handful of matching
/// titles. Metadata-only autocomplete, NOT the heavy multi-source provider
/// search. Best-effort: a failing source just contributes nothing; never throws.
class TitleSuggestionService {
  TitleSuggestionService(this._dio);

  final Dio _dio;

  static const ApiUrl _anilistEndpoint = ApiUrl('https://graphql.anilist.co');
  // TMDB v3 — api_key attached by the Dio interceptor (initDependencies).
  static const String _tmdbBase = 'https://api.themoviedb.org/3';

  /// A small in-memory cache so re-typing a prefix doesn't re-hit the network.
  final Map<String, List<String>> _cache = {};

  /// Best-effort live title suggestions for [query] — a mix of anime + movie/TV
  /// titles, up to [limit] distinct entries. Never throws.
  ///
  /// [cancelToken] lets the owner (SearchBloc) abandon a superseded query:
  /// both in-flight calls are cancelled, the cancel is swallowed here (it
  /// never surfaces as an error), the TMDB retry is not attempted, and the
  /// empty result is not cached under the query.
  Future<List<String>> suggest(
    String query, {
    int limit = 8,
    CancelToken? cancelToken,
  }) async {
    final q = query.trim();
    if (q.length < 2) return const [];
    final key = q.toLowerCase();
    final cached = _cache[key];
    if (cached != null) return cached;

    final results = await Future.wait([
      _anilist(q, limit, cancelToken),
      _tmdb(q, limit, cancelToken),
    ]);
    final anime = results[0];
    final film = results[1];

    // Interleave film + anime so BOTH kinds surface (film first — movies were
    // the gap), dedup case-insensitively, cap at [limit].
    final interleaved = <String>[
      for (var i = 0; i < film.length || i < anime.length; i++) ...[
        if (i < film.length && film[i].isNotEmpty) film[i],
        if (i < anime.length && anime[i].isNotEmpty) anime[i],
      ],
    ];
    final out = dedupeBy(
      interleaved,
      (t) => t.toLowerCase(),
    ).take(limit < 0 ? 0 : limit).toList();
    if (cancelToken?.isCancelled != true) _cache[key] = out;
    return out;
  }

  Future<List<String>> _anilist(
    String q,
    int limit,
    CancelToken? cancelToken,
  ) async {
    try {
      final res = await _dio.post<dynamic>(
        _anilistEndpoint,
        data: {
          'query':
              'query(\$search:String,\$n:Int){ Page(perPage:\$n){ media('
              'search:\$search, type:ANIME, sort:SEARCH_MATCH){ '
              'title{ romaji english } } } }',
          'variables': {'search': q, 'n': limit},
        },
        cancelToken: cancelToken,
        options: Options(
          headers: const {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          sendTimeout: const Duration(seconds: 4),
          receiveTimeout: const Duration(seconds: 4),
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      final data = res.data;
      final media = (data is Map && data['data'] is Map)
          ? ((data['data'] as Map)['Page'] is Map
                ? ((data['data'] as Map)['Page'] as Map)['media']
                : null)
          : null;
      if (media is! List) return const [];
      final out = <String>[];
      for (final m in media) {
        if (m is! Map) continue;
        final t = m['title'];
        if (t is! Map) continue;
        // Junk-typed fields degrade per-entry: a cast here threw
        // into the outer catch and took every valid sibling down
        // with it. Only a real String counts; the other title
        // form is the fallback.
        final english = _stringOrNull(t['english']);
        final romaji = _stringOrNull(t['romaji']);
        final title = (english != null && english.isNotEmpty)
            ? english
            : (romaji ?? '');
        if (title.isNotEmpty) out.add(title);
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  Future<List<String>> _tmdb(
    String q,
    int limit,
    CancelToken? cancelToken,
  ) async {
    // TMDB/CloudFront occasionally RST-resets a connection under bursty load;
    // one retry after a short wait clears the transient case.
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final res = await _dio.get<dynamic>(
          '$_tmdbBase/search/multi',
          queryParameters: {'query': q, 'include_adult': 'false'},
          cancelToken: cancelToken,
          options: Options(
            sendTimeout: const Duration(seconds: 4),
            receiveTimeout: const Duration(seconds: 4),
            validateStatus: (s) => s != null && s < 500,
          ),
        );
        final data = res.data;
        final list = (data is Map) ? data['results'] : null;
        if (list is! List) return const [];
        final out = <String>[];
        for (final r in list) {
          if (r is! Map) continue;
          final mt = _stringOrNull(r['media_type']);
          if (mt != 'movie' && mt != 'tv') continue; // skip people
          // Junk title falls back to a valid name (and vice
          // versa); a cast here threw, retried, and emptied the
          // whole list including valid siblings.
          final title = _stringOrNull(r['title']) ??
              _stringOrNull(r['name']); // movie=title, tv=name
          if (title != null && title.isNotEmpty) out.add(title);
          if (out.length >= limit) break;
        }
        return out;
      } catch (e) {
        // A cancelled (superseded) query must not retry.
        if (isNetworkCancel(e) || cancelToken?.isCancelled == true) {
          return const [];
        }
        if (attempt == 0) {
          await Future<void>.delayed(const Duration(milliseconds: 600));
          continue;
        }
      }
    }
    return const [];
  }

  static String? _stringOrNull(Object? value) =>
      value is String ? value : null;
}
