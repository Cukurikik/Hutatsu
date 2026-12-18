// Detail cast/character + relations v2 — pure cleaning, dedupe and ordering.
//
// Cast and relations arrive from several shapes (AniList characters/staff,
// TMDB cast, source-supplied actors/recommendations, plain name lists) and
// the rows used to render them exactly as they landed: blank names, the
// same person twice (once name-only, once with a photo), a sequel buried
// under recommendations, raw "SIDE_STORY" badges. This module is the one
// place that normalises them before either the phone Overview or the TV
// rows draw them. It never invents data: merging only fills a missing
// field from a duplicate of the SAME entry, and an unknown relation label
// stays unknown (null), never a guessed reason.
import '../../core/collections/stable_sort.dart';
import '../../core/models/media_extras.dart';
import '../../core/models/person.dart';
import '../../core/types/id_url_types.dart';

String _norm(String? raw) =>
    (raw ?? '').trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

String? _trimmed(String? raw) {
  final t = raw?.trim();
  return t == null || t.isEmpty ? null : t;
}

/// Cast with blank names dropped, names/roles/photos trimmed, and
/// duplicates merged. Two entries are the same cast slot when they carry
/// the same person identity (or, with no identity on either side, the same
/// normalised name) AND their roles do not disagree — the same actor in
/// two different roles is two slots and stays two rows. Merging fills only
/// missing fields (role, photo, person link) from the duplicate; the first
/// entry's position and name win, so billing order is preserved.
List<CastMember> detailCastCleaned(Iterable<CastMember> cast) {
  final out = <CastMember>[];
  for (final raw in cast) {
    final name = raw.name.trim();
    if (name.isEmpty) continue;
    final member = CastMember(
      name: name,
      role: _trimmed(raw.role),
      photo: _trimmed(raw.photo),
      person: raw.person,
    );
    final i = out.indexWhere((e) => _sameCastSlot(e, member));
    if (i < 0) {
      out.add(member);
    } else {
      final e = out[i];
      out[i] = CastMember(
        name: e.name,
        role: e.role ?? member.role,
        photo: e.photo ?? member.photo,
        person: e.person ?? member.person,
      );
    }
  }
  return out;
}

bool _sameCastSlot(CastMember a, CastMember b) {
  final roleA = _norm(a.role);
  final roleB = _norm(b.role);
  if (roleA.isNotEmpty && roleB.isNotEmpty && roleA != roleB) return false;
  final pa = a.person;
  final pb = b.person;
  if (pa != null && pb != null) {
    return pa.source == pb.source && pa.id == pb.id;
  }
  // One side linked, the other name-only: same normalised name is the same
  // slot (the source list and the enriched list describing one person).
  return _norm(a.name) == _norm(b.name);
}

/// Split cast into the people row and the creators (AniList staff) row.
///
/// Staff only become their own row when they are a proper subset: a title
/// whose cast is ALL staff keeps one row under the cast label instead of
/// an empty cast row plus a creators row. Order inside each row is the
/// input order.
({List<CastMember> people, List<CastMember> crew}) detailCastSplit(
  List<CastMember> cast,
) {
  final crew = [
    for (final m in cast)
      if (m.person?.source == PersonSource.anilistStaff) m,
  ];
  if (crew.isEmpty || crew.length == cast.length) {
    return (people: cast, crew: const []);
  }
  return (
    people: [
      for (final m in cast)
        if (m.person?.source != PersonSource.anilistStaff) m,
    ],
    crew: crew,
  );
}

/// A relation label fit to show: "SIDE_STORY" / "side  story" -> "Side
/// story", format acronyms keep their capitals ("TV", "OVA"), blank ->
/// null (no badge, never an invented reason).
String? detailRelationLabel(String? raw) {
  final t = (raw ?? '')
      .trim()
      .replaceAll('_', ' ')
      .replaceAll(RegExp(r'\s+'), ' ');
  if (t.isEmpty) return null;
  const acronyms = {'tv', 'ova', 'ona', 'pv', 'cm'};
  final lower = t.toLowerCase();
  if (acronyms.contains(lower)) return lower.toUpperCase();
  return lower[0].toUpperCase() + lower.substring(1);
}

/// How strongly a relation belongs at the front of the row: the franchise
/// facts first (sequel/prequel/...), recommendations last — a sequel is a
/// fact about the title, a recommendation is someone else's opinion.
int _relationRank(String? label) => switch (_norm(label)) {
  'sequel' => 0,
  'prequel' => 1,
  // AniList PARENT / MAL "Parent story"; AniList SOURCE is the manga or
  // novel a show was adapted from — the most common franchise fact of all.
  'parent' || 'parent story' => 2,
  'source' => 3,
  'side story' => 4,
  'spin off' || 'spin-off' => 5,
  'adaptation' => 6,
  'alternative' || 'alternative version' || 'alternative setting' => 7,
  'summary' || 'full story' => 8,
  'compilation' => 9,
  'contains' => 10,
  'character' => 11,
  'other' => 12,
  'recommended' || 'recommendation' => 13,
  _ => 14,
};

/// Relations with blank titles dropped, labels normalised, duplicates
/// merged and the row ordered by [_relationRank] (stable: equal ranks keep
/// the source order, so AniList's recommendation rating order survives).
///
/// Duplicates are entries that share a strong id in the same namespace
/// (AniList id, MAL id within the same reading/watching catalogue, TMDB id
/// within the same movie/TV catalogue), or — with no conflicting ids — the
/// same normalised title in the same catalogue. Merging fills missing
/// romaji/cover/ids and keeps the stronger relation label (a sequel that
/// is also recommended reads "Sequel", not "Recommended").
List<MediaRelation> detailRelationsCleaned(
  Iterable<MediaRelation> relations,
) {
  final out = <MediaRelation>[];
  for (final raw in relations) {
    final title = raw.title.trim();
    if (title.isEmpty) continue;
    final rel = MediaRelation(
      title: title,
      romaji: _trimmed(raw.romaji),
      cover: _trimmed(raw.cover) == null
          ? null
          : ImageUrl(_trimmed(raw.cover)!),
      relation: detailRelationLabel(raw.relation),
      malId: raw.malId,
      anilistId: raw.anilistId,
      tmdbId: raw.tmdbId,
      tmdbIsTv: raw.tmdbIsTv,
      isReading: raw.isReading,
    );
    final i = out.indexWhere((e) => _sameRelation(e, rel));
    if (i < 0) {
      out.add(rel);
    } else {
      final e = out[i];
      out[i] = MediaRelation(
        title: e.title,
        romaji: e.romaji ?? rel.romaji,
        cover: e.cover ?? rel.cover,
        // A missing label never beats a real one; between two real
        // labels the stronger (lower rank) wins.
        relation: e.relation == null
            ? rel.relation
            : rel.relation == null ||
                  _relationRank(e.relation) <= _relationRank(rel.relation)
            ? e.relation
            : rel.relation,
        malId: e.malId ?? rel.malId,
        anilistId: e.anilistId ?? rel.anilistId,
        tmdbId: e.tmdbId ?? rel.tmdbId,
        tmdbIsTv: e.tmdbId != null ? e.tmdbIsTv : rel.tmdbIsTv,
        isReading: e.isReading,
      );
    }
  }
  return stableSorted(
    out,
    (a, b) => _relationRank(a.relation).compareTo(_relationRank(b.relation)),
  );
}

bool _sameRelation(MediaRelation a, MediaRelation b) {
  if (a.anilistId != null && b.anilistId != null) {
    return a.anilistId == b.anilistId;
  }
  if (a.malId != null && b.malId != null && a.isReading == b.isReading) {
    return a.malId == b.malId;
  }
  if (a.tmdbId != null && b.tmdbId != null && a.tmdbIsTv == b.tmdbIsTv) {
    return a.tmdbId == b.tmdbId;
  }
  // No shared strong id: fall back to the title, but never merge across
  // the reading/watching catalogues or over conflicting ids.
  if (a.isReading != b.isReading) return false;
  // A film and a series sharing a title (Dune / Dune) are different works.
  if (a.tmdbIsTv != b.tmdbIsTv) return false;
  if (a.anilistId != null && b.anilistId != null) return false;
  if (a.malId != null && b.malId != null) return false;
  if (a.tmdbId != null && b.tmdbId != null) return false;
  return _norm(a.title) == _norm(b.title);
}
