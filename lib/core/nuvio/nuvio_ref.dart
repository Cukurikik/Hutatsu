import 'package:equatable/equatable.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Source ids for Nuvio scrapers: `nuvio:<repoTag>/<scraperId>`.
/// The tag is a short hash of the normalised manifest URL, so two
/// repositories carrying the same scraper id stay distinct sources
/// and the same repository added in another spelling stays one.
const String nuvioSourcePrefix = 'nuvio:';

bool isNuvioSourceId(String id) => id.startsWith(nuvioSourcePrefix);

/// Stable short tag for a repository key (FNV-1a 64, hex). Not a
/// security boundary — it only has to keep repositories apart.
String nuvioRepoTag(String repoKey) {
  var hash = 0xcbf29ce484222325;
  for (final unit in repoKey.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
  }
  return hash.toRadixString(16).padLeft(16, '0');
}

SourceId nuvioSourceId(String repoTag, String scraperId) =>
    SourceId('$nuvioSourcePrefix$repoTag/$scraperId');

/// Splits a `nuvio:` source id back into its parts, or null.
({String repoTag, String scraperId})? parseNuvioSourceId(String id) {
  if (!isNuvioSourceId(id)) return null;
  final rest = id.substring(nuvioSourcePrefix.length);
  final slash = rest.indexOf('/');
  if (slash <= 0 || slash == rest.length - 1) return null;
  return (repoTag: rest.substring(0, slash), scraperId: rest.substring(slash + 1));
}

/// A TMDB title reference that can live in a show/episode URL, the
/// same trick `StremioRef` uses: the catalogue is TMDB, so the URL
/// only has to carry the TMDB identity plus, for an episode, the
/// season and the episode number *within* that season — exactly
/// the arguments `getStreams` is called with. It carries no
/// repository URL and no credentials.
class NuvioRef extends Equatable {
  const NuvioRef({
    required this.tmdbId,
    required this.mediaType,
    this.season,
    this.episode,
  });

  final int tmdbId;

  /// `movie` or `tv` — the manifest/`getStreams` spelling.
  final String mediaType;
  final int? season;

  /// Episode number within [season], never an absolute numbering.
  final int? episode;

  bool get isTv => mediaType == 'tv';

  String encode() {
    final query = {
      'v': '1',
      't': mediaType,
      'm': '$tmdbId',
      if (season != null) 's': '$season',
      if (episode != null) 'e': '$episode',
    };
    return 'nuvio://ref?${Uri(queryParameters: query).query}';
  }

  NuvioRef withEpisode({required int season, required int episode}) =>
      NuvioRef(
        tmdbId: tmdbId,
        mediaType: mediaType,
        season: season,
        episode: episode,
      );

  static NuvioRef parse(WebUrl url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'nuvio' || uri.host != 'ref') {
      throw const FormatException('not a Nuvio reference');
    }
    final params = uri.queryParameters;
    final mediaType = params['t'];
    final tmdbId = int.tryParse(params['m'] ?? '');
    if (params['v'] != '1' ||
        (mediaType != 'movie' && mediaType != 'tv') ||
        tmdbId == null ||
        tmdbId <= 0) {
      throw const FormatException('incomplete Nuvio reference');
    }
    return NuvioRef(
      tmdbId: tmdbId,
      mediaType: mediaType!,
      season: int.tryParse(params['s'] ?? ''),
      episode: int.tryParse(params['e'] ?? ''),
    );
  }

  static bool isRef(WebUrl url) {
    final uri = Uri.tryParse(url);
    return uri != null && uri.scheme == 'nuvio' && uri.host == 'ref';
  }

  @override
  List<Object?> get props => [tmdbId, mediaType, season, episode];
}
