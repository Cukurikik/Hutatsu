import 'dart:convert';

import 'package:equatable/equatable.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Source ids for Seanime extensions: `seanime:<repoTag>/<id>`.
/// The tag is a short hash of the normalised marketplace URL, so
/// the same extension id from two marketplaces stays two sources
/// (duplicates across marketplaces are real in the field).
const String seanimeSourcePrefix = 'seanime:';

bool isSeanimeSourceId(String id) => id.startsWith(seanimeSourcePrefix);

/// Stable short tag for a repository key (FNV-1a 64, hex). Not a
/// security boundary — it only has to keep repositories apart.
String seanimeRepoTag(String repoKey) {
  var hash = 0xcbf29ce484222325;
  for (final unit in repoKey.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
  }
  return hash.toRadixString(16).padLeft(16, '0');
}

SourceId seanimeSourceId(String repoTag, String extensionId) =>
    SourceId('$seanimeSourcePrefix$repoTag/$extensionId');

({String repoTag, String extensionId})? parseSeanimeSourceId(String id) {
  if (!isSeanimeSourceId(id)) return null;
  final rest = id.substring(seanimeSourcePrefix.length);
  final slash = rest.indexOf('/');
  if (slash <= 0 || slash == rest.length - 1) return null;
  return (
    repoTag: rest.substring(0, slash),
    extensionId: rest.substring(slash + 1),
  );
}

enum SeanimeRefKind { title, episode, chapter }

/// A title/episode/chapter reference that can live in a media URL:
/// the provider's own opaque id (never parsed — online-stream
/// episode ids are often `$`-joined composites), the display
/// title, and for episodes the whole EpisodeDetails object,
/// because `findEpisodeServer` takes that object back. Carries
/// no repository URL and no credentials.
class SeanimeRef extends Equatable {
  const SeanimeRef({
    required this.kind,
    required this.id,
    this.title = '',
    this.subOrDub = '',
    this.episode,
  });

  final SeanimeRefKind kind;

  /// The provider's opaque id for this title/episode/chapter.
  final String id;
  final String title;

  /// `sub`, `dub`, or `both` for online-stream titles.
  final String subOrDub;

  /// The EpisodeDetails object as the provider returned it
  /// (episode refs only), handed back verbatim.
  final Map<String, dynamic>? episode;

  String encode() {
    final query = <String, String>{
      'v': '1',
      'k': kind.name,
      'id': id,
      if (title.isNotEmpty) 't': title,
      if (subOrDub.isNotEmpty) 'd': subOrDub,
      if (episode != null) 'e': base64Url.encode(utf8.encode(jsonEncode(episode))),
    };
    return 'seanime://ref?${Uri(queryParameters: query).query}';
  }

  static SeanimeRef parse(WebUrl url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'seanime' || uri.host != 'ref') {
      throw const FormatException('not a Seanime reference');
    }
    final params = uri.queryParameters;
    final kind = SeanimeRefKind.values.asNameMap()[params['k']];
    final id = params['id'] ?? '';
    if (params['v'] != '1' || kind == null || id.isEmpty) {
      throw const FormatException('incomplete Seanime reference');
    }
    Map<String, dynamic>? episode;
    final rawEpisode = params['e'];
    if (rawEpisode != null && rawEpisode.isNotEmpty) {
      try {
        final decoded = jsonDecode(utf8.decode(base64Url.decode(rawEpisode)));
        if (decoded is Map) episode = Map<String, dynamic>.from(decoded);
      } catch (_) {
        episode = null;
      }
    }
    return SeanimeRef(
      kind: kind,
      id: id,
      title: params['t'] ?? '',
      subOrDub: params['d'] ?? '',
      episode: episode,
    );
  }

  static bool isRef(WebUrl url) {
    final uri = Uri.tryParse(url);
    return uri != null && uri.scheme == 'seanime' && uri.host == 'ref';
  }

  @override
  List<Object?> get props => [kind, id, title, subOrDub, episode];
}
