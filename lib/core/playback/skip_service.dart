import 'package:dio/dio.dart';

import '../metadata/tmdb.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// One opening/ending interval to skip.
class SkipInterval {
  const SkipInterval({
    required this.start,
    required this.end,
    required this.type,
  });
  final Duration start;
  final Duration end;
  final String type; // 'op' (opening) | 'ed' (ending) | 'recap'
}

/// The only skip types any source may name: AniSkip returns op/ed/recap
/// (plus the mixed variants) and IntroDB is mapped onto op/recap/ed.
/// Anything else is a raw remote string we do not understand, and must
/// fail closed instead of falling through to the opening side.
const Set<String> knownSkipTypes = {'op', 'mixed-op', 'ed', 'mixed-ed', 'recap'};

/// Normalised form of a raw remote skip type (case/padding-insensitive).
String normalizeSkipType(String type) => type.trim().toLowerCase();

/// Whether [type] names a skip side we understand (after normalisation).
bool isKnownSkipType(String type) =>
    knownSkipTypes.contains(normalizeSkipType(type));

/// Whether [type] names an ending. AniSkip also returns `mixed-ed`;
/// matching the known set exactly keeps `mixed-op` (and any unknown
/// string that merely ends in "ed") off the ending side.
bool isEndingSkip(String type) {
  final t = normalizeSkipType(type);
  return t == 'ed' || t == 'mixed-ed';
}

/// Whether [type] names a recap — the "previously on..." replay some episodes
/// open with. It has its own toggle: without its own branch it would fall
/// through to the opening toggle and get skipped by anyone who turned on
/// auto-skip opening.
bool isRecapSkip(String type) => normalizeSkipType(type) == 'recap';

/// Which of the three toggles governs [type]. Unknown types are governed
/// by none of them, so they never auto-skip.
bool _skipEnabled(String type, bool op, bool ed, bool recap) {
  final t = normalizeSkipType(type);
  if (t == 'recap') return recap;
  if (t == 'ed' || t == 'mixed-ed') return ed;
  if (t == 'op' || t == 'mixed-op') return op;
  return false;
}

/// Button text for an interval — a recap reads wrong as "Skip Opening",
/// and an unknown type reads wrong as any of the three, so it stays a
/// plain "Skip".
String skipLabel(String type) {
  final t = normalizeSkipType(type);
  if (t == 'recap') return 'Skip Recap';
  if (t == 'ed' || t == 'mixed-ed') return 'Skip Ending';
  if (t == 'op' || t == 'mixed-op') return 'Skip Opening';
  return 'Skip';
}

/// The interval a manual skip pill should offer at [pos], or null.
///
/// When differently-labelled intervals overlap at [pos], the one that
/// started latest wins, so the pill names the segment most recently
/// entered regardless of producer order.
///
/// Unknown types fail closed here too: a pill for a segment we cannot
/// name would read as a bare "Skip" and could shadow a known interval
/// behind it. [hideBeforeEnd] lets a caller drop the pill a beat before
/// the interval ends so it does not flicker at the edge; callers that
/// keep the pill to the exact end pass zero.
SkipInterval? manualSkipAt(
  List<SkipInterval> intervals,
  Duration pos, {
  Duration hideBeforeEnd = Duration.zero,
}) {
  return _latestStarting(
    intervals,
    (iv) =>
        isKnownSkipType(iv.type) &&
        pos >= iv.start &&
        pos < iv.end - hideBeforeEnd,
  );
}

/// The eligible interval with the latest start, or null when none is
/// eligible. Producer order differs by source (IntroDB lists the opening
/// before the recap, AniSkip returns its own result order), so first-match
/// made an overlap of differently-labelled segments — a recap running into
/// the opening, or one segment contained in a longer one — resolve by
/// source order instead of by the segment the playhead most recently
/// entered. Ties on start keep list order exactly.
SkipInterval? _latestStarting(
  List<SkipInterval> intervals,
  bool Function(SkipInterval) eligible,
) {
  SkipInterval? best;
  for (final iv in intervals) {
    if (!eligible(iv)) continue;
    if (best == null || iv.start > best.start) best = iv;
  }
  return best;
}

/// The interval to auto-skip at [pos], or null when nothing should fire.
///
/// Overlapping eligible intervals resolve to the latest start, as in
/// [manualSkipAt]; eligibility (toggle, fired, tail guard) is judged
/// before that selection, so an ineligible later segment never shadows
/// an eligible earlier one.
///
/// [fired] holds the interval starts (in ms) already skipped for this episode;
/// each one fires at most once, so seeking back into an opening you actually
/// wanted to watch doesn't bounce you straight out of it again. Callers add the
/// returned interval's start to [fired] and clear the set on episode change.
///
/// The last second is left alone: skipping there saves nothing and risks a seek
/// landing past the interval's own end.
SkipInterval? autoSkipAt(
  List<SkipInterval> intervals,
  Duration pos, {
  required bool op,
  required bool ed,
  required bool recap,
  required Set<int> fired,
}) {
  return _latestStarting(
    intervals,
    (iv) =>
        _skipEnabled(iv.type, op, ed, recap) &&
        !fired.contains(iv.start.inMilliseconds) &&
        pos >= iv.start &&
        pos < iv.end - const Duration(seconds: 1),
  );
}

/// Skip timings from AniSkip for anime and IntroDB for movies and series.
class SkipService {
  SkipService(this._dio);
  final Dio _dio;

  static const String _anilist = 'https://graphql.anilist.co';
  static const String _query =
      'query(\$search:String){ Media(search:\$search, type:ANIME){ idMal } }';

  // Cache MAL id per title so we don't re-hit AniList every episode.
  final Map<String, int?> _malCache = {};
  final Map<(bool, int), String> _imdbCache = {};
  static final _imdbPattern = RegExp(r'^tt[0-9]+$');

  Future<List<SkipInterval>> introDbTimes({
    required ImdbId? imdbId,
    required TmdbId? tmdbId,
    required bool isTv,
    required int? season,
    required double? episode,
    required Duration duration,
  }) async {
    if (duration <= Duration.zero) return const [];
    if (isTv &&
        (season == null ||
            season < 1 ||
            episode == null ||
            !episode.isFinite ||
            episode < 1 ||
            episode != episode.truncateToDouble())) {
      return const [];
    }
    try {
      var id = imdbId;
      if (id == null || !_imdbPattern.hasMatch(id)) {
        if (tmdbId == null || tmdbId <= 0) return const [];
        final key = (isTv, tmdbId);
        id = ImdbId.fromNullable(_imdbCache[key]);
        if (id == null) {
          final kind = isTv ? 'tv' : 'movie';
          final response = await _dio.get<Map<String, dynamic>>(
            '${Tmdb.base}/$kind/$tmdbId/external_ids',
          );
          final value = response.data?['imdb_id'];
          if (value is! String || !_imdbPattern.hasMatch(value)) {
            return const [];
          }
          id = ImdbId(_imdbCache[key] = value);
        }
      }
      final response = await _dio.get<Map<String, dynamic>>(
        'https://api.introdb.app/segments',
        queryParameters: {
          'imdb_id': id,
          if (isTv) ...{
            'season': season,
            'episode': episode!.toInt(),
          } else
            'is_movie': true,
        },
      );
      final data = response.data;
      if (data == null) return const [];
      final result = <SkipInterval>[];
      for (final entry in const {
        'intro': 'op',
        'recap': 'recap',
        'outro': 'ed',
      }.entries) {
        if (!isTv && entry.key != 'outro') continue;
        final segment = data[entry.key];
        if (data['no_${entry.key}'] == true || segment is! Map) continue;
        final start = segment['start_ms'];
        final end = segment['end_ms'];
        if (start is! int ||
            end is! int ||
            start < 0 ||
            end <= start ||
            end > duration.inMilliseconds) {
          continue;
        }
        result.add(
          SkipInterval(
            start: Duration(milliseconds: start),
            end: Duration(milliseconds: end),
            type: entry.value,
          ),
        );
      }
      return result;
    } catch (_) {
      return const [];
    }
  }

  Future<int?> _malId(String title) async {
    if (_malCache.containsKey(title)) return _malCache[title];
    int? mal;
    // Only a definitive answer may enter the cache: this service is
    // a singleton, so caching the null from a mistyped envelope or a
    // failed request would disable skip times for the title for the
    // rest of the app session, with no retry on the next episode.
    // A readable envelope whose Media is missing or whose idMal is
    // not a valid identity is definitive (the title has no MAL id)
    // and stays cached, as _imdbCache caches only its successes.
    var definitive = false;
    try {
      final res = await _dio.post<dynamic>(
        _anilist,
        data: {
          'query': _query,
          'variables': {'search': title},
        },
        options: Options(
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      // validateStatus above lets 4xx through so a 404 not-found can
      // be read as definitive, but every other 4xx is transient
      // (429 rate limit, 403 edge block), and a 3xx Dio did not
      // follow (304, an edge redirect) is no answer at all: its
      // envelope, readable or
      // not, is not an answer about this title, so it must neither
      // be used nor enter the cache. The next episode retries, the
      // same discipline a failed request already gets. A null
      // status means no HTTP verdict was recorded (local transport)
      // and keeps the shape-only reading below exact.
      final status = res.statusCode;
      if (status != null && status >= 300 && status != 404) return null;
      final data = res.data;
      // A 200 envelope can still be a failed answer: GraphQL
      // reports server-side failure in a non-empty errors list
      // beside a null Media. That is not a verdict about this
      // title either, so it gets the transient discipline above:
      // neither used nor cached, and the next episode retries.
      // A mistyped errors value (a bare string or map from a
      // broken edge) is the same failed envelope wearing another
      // shape, so it gets the same discipline; only an empty,
      // null or absent errors list keeps the definitive reading
      // below exact.
      if (data is Map) {
        final errors = data['errors'];
        if (errors != null && !(errors is List && errors.isEmpty)) {
          return null;
        }
      }
      if (data is Map) {
        final envelope = data['data'];
        final media = envelope is Map ? envelope['Media'] : null;
        if (envelope is Map && (media == null || media is Map)) {
          definitive = true;
        }
        if (media is Map) {
          // idMal is an identity, not a measurement: a fractional
          // value truncated with toInt() would name a different
          // anime and fetch its skip times, and zero/negative ids
          // name nothing. Only a positive int (or an integral
          // double, as JSON numbers may arrive) is an identity;
          // anything else fails closed, as _strictId does for the
          // catalogue.
          final raw = media['idMal'];
          final n = switch (raw) {
            int v => v,
            double v when v.isFinite && v == v.truncateToDouble() =>
              v.toInt(),
            _ => null,
          };
          mal = (n != null && n > 0) ? n : null;
        }
      }
    } catch (_) {}
    if (definitive) _malCache[title] = mal;
    return mal;
  }

  /// OP/ED/recap intervals for [episode] of the anime named [title]. [duration] is the
  /// episode length (improves accuracy; 0 is tolerated). Empty when not anime
  /// or not in the AniSkip DB.
  Future<List<SkipInterval>> skipTimes({
    required String title,
    required int episode,
    required Duration duration,
  }) async {
    // A blank title names no anime: searching AniList with it can
    // return an arbitrary Media whose idMal would fetch another
    // title skip times for this episode (and cache that identity
    // under the blank key). Fail closed before any request, the
    // same identity discipline _malId applies to idMal itself; a
    // real title is searched exact, padding and all.
    if (title.trim().isEmpty) return const [];
    final mal = await _malId(title);
    if (mal == null) return const [];
    try {
      final res = await _dio.getUri<dynamic>(
        Uri.parse(
          'https://api.aniskip.com/v2/skip-times/$mal/$episode'
          '?types=op&types=ed&types=recap&episodeLength=${duration.inSeconds}',
        ),
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      // validateStatus above lets 4xx through, but a failed HTTP
      // verdict is not an answer about this episode: a 429 rate
      // limit, a 403 edge block, a 404 not-found or a 3xx Dio did
      // not follow (304, an edge redirect) wearing a
      // found envelope must not become skip intervals the player
      // would auto-fire. The next episode retries, the same
      // discipline _malId applies to its AniList leg. A null
      // status means no HTTP verdict was recorded (local
      // transport) and keeps the shape-only reading below exact.
      final status = res.statusCode;
      if (status != null && status >= 300) return const [];
      final map = res.data is Map ? res.data as Map : null;
      if (map == null || map['found'] != true) return const [];
      final results = map['results'];
      if (results is! List) return const [];
      final out = <SkipInterval>[];
      for (final r in results) {
        if (r is! Map) continue;
        final iv = r['interval'];
        if (iv is! Map) continue;
        // A mistyped time (string/bool/list from a raw remote row)
        // must drop that row alone: casting it would throw into the
        // outer catch and lose every valid row with it, the same
        // per-row discipline introDbTimes applies to its segments.
        final rawStart = iv['startTime'];
        final rawEnd = iv['endTime'];
        if (rawStart is! num || rawEnd is! num) continue;
        final start = rawStart.toDouble();
        final end = rawEnd.toDouble();
        if (end <= start) continue;
        // Bound the row the way introDbTimes bounds its segments: a
        // negative start would offer/auto-fire a skip from position
        // zero, an end past the episode would seek beyond the media,
        // and a non-finite value would throw in round() below and
        // lose every valid row to the outer catch. A zero duration
        // means unknown length and stays tolerated, as documented.
        if (!start.isFinite || !end.isFinite) continue;
        final startMs = (start * 1000).round();
        final endMs = (end * 1000).round();
        if (startMs < 0 || endMs <= startMs) continue;
        if (duration > Duration.zero &&
            endMs > duration.inMilliseconds) {
          continue;
        }
        // skipType is a raw remote string: normalise it and drop rows
        // whose type is unknown or missing instead of inventing an
        // opening the source never claimed.
        final type = normalizeSkipType(r['skipType']?.toString() ?? '');
        if (!knownSkipTypes.contains(type)) continue;
        out.add(
          SkipInterval(
            start: Duration(milliseconds: startMs),
            end: Duration(milliseconds: endMs),
            type: type,
          ),
        );
      }
      return out;
    } catch (_) {
      return const [];
    }
  }
}
