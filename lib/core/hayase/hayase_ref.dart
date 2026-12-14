import 'dart:convert';

import 'package:equatable/equatable.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Source ids for Hayase extensions: `hayase:<repoTag>/<id>`.
/// The tag is a short hash of the normalised index URL, so the
/// same extension id from two indexes stays two sources.
const String hayaseSourcePrefix = 'hayase:';

bool isHayaseSourceId(String id) => id.startsWith(hayaseSourcePrefix);

/// Stable short tag for a repository key (FNV-1a 64, hex). Not a
/// security boundary — it only has to keep repositories apart.
String hayaseRepoTag(String repoKey) {
  var hash = 0xcbf29ce484222325;
  for (final unit in repoKey.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
  }
  return hash.toRadixString(16).padLeft(16, '0');
}

SourceId hayaseSourceId(String repoTag, String extensionId) =>
    SourceId('$hayaseSourcePrefix$repoTag/$extensionId');

({String repoTag, String extensionId})? parseHayaseSourceId(String id) {
  if (!isHayaseSourceId(id)) return null;
  final rest = id.substring(hayaseSourcePrefix.length);
  final slash = rest.indexOf('/');
  if (slash <= 0 || slash == rest.length - 1) return null;
  return (
    repoTag: rest.substring(0, slash),
    extensionId: rest.substring(slash + 1),
  );
}

/// A title/episode reference that can live in a media URL. Hayase
/// extensions answer per-episode release queries for a title the
/// host already knows from AniList, so the ref carries exactly
/// that identity: AniList id, the titles an extension may match
/// on, episode count, format, and (for episode refs) the episode
/// number. It carries no repository URL and no credentials.
class HayaseRef extends Equatable {
  const HayaseRef({
    required this.anilistId,
    required this.titles,
    this.episodeCount,
    this.format = '',
    this.isAdult = false,
    this.cover,
    this.episode,
  });

  final int anilistId;
  final List<String> titles;
  final int? episodeCount;

  /// AniList format (`TV`, `MOVIE`, …), upper-case as reported.
  final String format;
  final bool isAdult;
  final String? cover;

  /// Episode number for episode refs; null for title refs.
  final int? episode;

  bool get isMovie => format == 'MOVIE';

  String get displayTitle => titles.isEmpty ? '' : titles.first;

  HayaseRef withEpisode(int number) => HayaseRef(
    anilistId: anilistId,
    titles: titles,
    episodeCount: episodeCount,
    format: format,
    isAdult: isAdult,
    cover: cover,
    episode: number,
  );

  String encode() {
    final query = <String, String>{
      'v': '1',
      'id': '$anilistId',
      't': base64Url.encode(utf8.encode(jsonEncode(titles))),
      if (episodeCount != null) 'n': '$episodeCount',
      if (format.isNotEmpty) 'f': format,
      if (isAdult) 'a': '1',
      if (cover != null && cover!.isNotEmpty) 'c': cover!,
      if (episode != null) 'e': '$episode',
    };
    return 'hayase://ref?${Uri(queryParameters: query).query}';
  }

  static HayaseRef parse(WebUrl url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'hayase' || uri.host != 'ref') {
      throw const FormatException('not a Hayase reference');
    }
    final params = uri.queryParameters;
    final id = int.tryParse(params['id'] ?? '');
    if (params['v'] != '1' || id == null || id <= 0) {
      throw const FormatException('incomplete Hayase reference');
    }
    var titles = const <String>[];
    final rawTitles = params['t'];
    if (rawTitles != null && rawTitles.isNotEmpty) {
      try {
        final decoded = jsonDecode(utf8.decode(base64Url.decode(rawTitles)));
        if (decoded is List) {
          titles = [
            for (final t in decoded)
              if (t is String && t.trim().isNotEmpty)
                t.trim().length > 300 ? t.trim().substring(0, 300) : t.trim(),
          ].take(12).toList();
        }
      } catch (_) {
        titles = const [];
      }
    }
    final count = int.tryParse(params['n'] ?? '');
    final episode = int.tryParse(params['e'] ?? '');
    return HayaseRef(
      anilistId: id,
      titles: titles,
      episodeCount: count != null && count > 0 ? count : null,
      format: (params['f'] ?? '').toUpperCase(),
      isAdult: params['a'] == '1',
      cover: params['c'],
      episode: episode != null && episode > 0 ? episode : null,
    );
  }

  static bool isRef(WebUrl url) {
    final uri = Uri.tryParse(url);
    return uri != null && uri.scheme == 'hayase' && uri.host == 'ref';
  }

  @override
  List<Object?> get props => [
    anilistId,
    titles,
    episodeCount,
    format,
    isAdult,
    cover,
    episode,
  ];
}
