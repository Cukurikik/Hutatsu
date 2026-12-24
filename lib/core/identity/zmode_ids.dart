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
    if (kind == null) return null;
    // Builders only ever emit `al:<n>` / `mal:<n>` / `tmdb:<n>` with a
    // positive number. Anything else — no prefix, a non-numeric, empty,
    // zero or overflowing suffix — is a corrupt deep-link/history/backup
    // value, not a title: downstream catalogues int.parse the suffix and
    // would throw on it instead of failing closed here.
    final id = RegExp(r'^(al|mal|tmdb):(\d+)$').firstMatch(parts[1]);
    final n = id == null ? null : int.tryParse(id.group(2)!);
    if (n == null || n <= 0) return null;
    // Kind and prefix are one identity: movie/tv are TMDB titles,
    // anime/manga/novel are AniList/MAL titles, and every builder
    // emits only that pairing. A crossed pair (movie/al:, anime/tmdb:)
    // is corrupt — the catalogue routed to by kind would read the
    // number as a different title instead of failing closed here.
    final tmdbKind = kind == ZKind.movie || kind == ZKind.tv;
    if (tmdbKind != (id!.group(1) == 'tmdb')) return null;
    return ZCanonical(kind, EntityId(parts[1]));
  }

  static ({ZCanonical show, int episode})? parseEpisode(WebUrl url) {
    final show = parseShow(url);
    if (show == null) return null;
    final parts = url.substring(_scheme.length).split('/');
    if (parts.length != 4 || parts[2] != 'ep') return null;
    final n = int.tryParse(parts[3]);
    // Episodes/chapters are built 1-based (chapter 0 stays legal);
    // a negative number is a corrupt url, not an episode to resolve.
    if (n == null || n < 0) return null;
    return (show: show, episode: n);
  }
}
