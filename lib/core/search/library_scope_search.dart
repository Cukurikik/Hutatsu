import '../models/media_item.dart';

/// AY31: where a search result actually came from. Catalogue rows,
/// the user's own library, offline downloads and installed sources
/// were indistinguishable in result groups, so a catalogue hit could
/// read as "in your library" and vice versa. Every group now carries
/// its provenance; unknown ids fail closed as [unknown], never
/// upgraded to a trusted origin.
enum CatalogProvenance { catalogue, userLibrary, offline, source, unknown }

/// Reserved group ids for the library/offline scope.
const String kLibraryGroupId = 'hutatsu-library';
const String kOfflineGroupId = 'hutatsu-offline';

CatalogProvenance provenanceForSourceId(String sourceId) {
  final id = sourceId.trim();
  if (id.isEmpty) return CatalogProvenance.unknown;
  if (id == kLibraryGroupId) return CatalogProvenance.userLibrary;
  if (id == kOfflineGroupId) return CatalogProvenance.offline;
  if (id.startsWith('catalogue:') || id.startsWith('zm://')) {
    return CatalogProvenance.catalogue;
  }
  return CatalogProvenance.source;
}

/// One hit from the user's own shelves.
class LibraryScopeHit {
  const LibraryScopeHit({
    required this.title,
    required this.provenance,
    this.item,
  });

  final String title;
  final CatalogProvenance provenance;

  /// The library row itself; null for offline titles, which are
  /// download records, not catalogue items.
  final MediaItem? item;
}

/// AY31 scope `library` = the user's library + offline downloads.
///
/// The old `SearchScope.library` searched the metadata catalogue, so
/// "search my library" could never find a title the user already had
/// (or had downloaded) unless the catalogue also returned it. This
/// matcher is purely local — no query leaves the device — and a
/// blank query matches nothing rather than dumping the whole shelf.
List<LibraryScopeHit> searchLibraryScope(
  String query, {
  List<MediaItem> libraryItems = const [],
  List<String> offlineTitles = const [],
  int limit = 24,
}) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty || limit <= 0) return const [];
  final hits = <LibraryScopeHit>[];
  final seenOffline = <String>{};
  for (final item in libraryItems) {
    if (hits.length >= limit) break;
    if (item.title.trim().toLowerCase().contains(q)) {
      hits.add(
        LibraryScopeHit(
          title: item.title,
          provenance: CatalogProvenance.userLibrary,
          item: item,
        ),
      );
    }
  }
  for (final title in offlineTitles) {
    if (hits.length >= limit) break;
    final trimmed = title.trim();
    if (trimmed.isEmpty) continue;
    if (!seenOffline.add(trimmed.toLowerCase())) continue;
    if (trimmed.toLowerCase().contains(q)) {
      hits.add(
        LibraryScopeHit(title: trimmed, provenance: CatalogProvenance.offline),
      );
    }
  }
  return hits;
}
