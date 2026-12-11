import 'package:hutatsu/core/types/id_url_types.dart';
/// What a metadata title is, which decides both the catalogue that serves it
/// (AniList vs TMDB) and which sources may play it.
enum ZKind { anime, movie, tv, manga, novel }

/// The identity of a metadata title, independent of any source.
/// [id] is `mal:<n>` or `al:<n>` for AniList titles, `tmdb:<n>` for TMDB.
class ZCanonical {
  const ZCanonical(this.kind, this.id);
  final ZKind kind;
  final EntityId id;

  /// Storage key for the match store.
  String get key => '${kind.name}:$id';

  @override
  bool operator ==(Object other) =>
      other is ZCanonical && other.kind == kind && other.id == id;
  @override
  int get hashCode => Object.hash(kind, id);
  @override
  String toString() => key;
}

/// Metadata titles carry `zm://` urls so the router can tell them from source
/// urls without a lookup: `zm://<kind>/<id>` and `zm://<kind>/<id>/ep/<n>`.
class ZmodeIds {
  const ZmodeIds._();

  /// The pseudo source id every metadata [MediaItem] carries.
  static const SourceId sourceId = SourceId('zm');
  static const String _scheme = 'zm://';

  static bool isZ(WebUrl url) => url.startsWith(_scheme);

  static ShowUrl showUrl(ZCanonical c) => ShowUrl('$_scheme${c.kind.name}/${c.id}');

  static EpisodeUrl episodeUrl(ZCanonical c, int n) => EpisodeUrl('${showUrl(c)}/ep/$n');

  static ZCanonical? parseShow(WebUrl url) {
    if (!isZ(url)) return null;
    final parts = url.substring(_scheme.length).split('/');
    if (parts.length < 2) return null;
    final kind = ZKind.values.where((k) => k.name == parts[0]).firstOrNull;
    if (kind == null || parts[1].isEmpty) return null;
    return ZCanonical(kind, EntityId(parts[1]));
  }

  static ({ZCanonical show, int episode})? parseEpisode(WebUrl url) {
    final show = parseShow(url);
    if (show == null) return null;
    final parts = url.substring(_scheme.length).split('/');
    if (parts.length != 4 || parts[2] != 'ep') return null;
    final n = int.tryParse(parts[3]);
    if (n == null) return null;
    return (show: show, episode: n);
  }
}
