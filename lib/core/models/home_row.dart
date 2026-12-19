import 'home_section.dart';
import 'media_item.dart';
import 'watch_status.dart';
import '../tracker/tracker.dart';
import '../zmode/zmode_ids.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// One row of the customizable home screen, in the arrangement the user saved
/// (Settings → Interface → Appearance → Home rows). Sealed so phone and TV
/// render by type
/// and can't fall through an unhandled case, while the row's persistence id
/// stays a plain string the editor and prefs layer never need to subtype.
sealed class HomeRow {
  const HomeRow();

  /// Stable persistence id: `'local:continue'`, `'tracker:<status>'`,
  /// `'section:<catalogue row title>'`. Section titles are the catalogue's
  /// own English strings, stable per provider, and scoped by the layout key.
  EntityId get id;
}

/// The local Continue Watching / Continue Reading row, driven by the watch /
/// read history box exactly as before this feature existed. Always emitted —
/// the widget self-gates on sign-in and history (it vanishes on its own).
final class LocalContinueHomeRow extends HomeRow {
  const LocalContinueHomeRow();

  @override
  EntityId get id => EntityId(localContinueRowId);
}

/// A provider-defined browse row (AniList / MAL / TMDB / Simkl / CloudStream
/// section). Wraps the section unchanged.
final class ProviderHomeRow extends HomeRow {
  const ProviderHomeRow(this.section);

  final HomeSection section;

  @override
  EntityId get id => EntityId('section:${section.title}');
}

/// In-progress entries of the connected tracker — "continue on the tracker":
/// watching/reading entries with progress, most recently updated first.
final class TrackerContinueHomeRow extends HomeRow {
  const TrackerContinueHomeRow({
    required this.items,
    required this.trackerName,
  });

  final List<TrackerListItem> items;

  /// Which tracker answered (e.g. "AniList"), for the row's subtitle and for
  /// opening the entry against the right provider.
  final String trackerName;

  @override
  EntityId get id => EntityId(trackerContinueRowId);
}

/// Watching entries that have released episodes the user hasn't seen — new
/// episodes waiting. Only exists for anime/video layouts (episodes are the
/// unit); reading has no equivalent.
final class NewEpisodesHomeRow extends HomeRow {
  const NewEpisodesHomeRow({
    required this.items,
    required this.trackerName,
  });

  final List<TrackerListItem> items;
  final String trackerName;

  @override
  EntityId get id => EntityId(newEpisodesRowId);
}

/// One status bucket of the connected tracker's library (watching, planning,
/// paused, dropped). The ids are status-based; the reading modes relabel them
/// in the UI ("Reading", "Plan to read") without changing what's stored.
final class TrackerListHomeRow extends HomeRow {
  const TrackerListHomeRow({
    required this.status,
    required this.items,
    required this.trackerName,
  });

  final WatchStatus status;
  final List<TrackerListItem> items;
  final String trackerName;

  @override
  EntityId get id => EntityId('tracker:${status.name}');
}

/// The personal genre rail (D3): catalogue items matching the genres
/// picked in onboarding, composed from the sections already loaded —
/// no extra fetch. Only exists when picks exist and something matches;
/// incognito hides it at compose time.
final class PersonalGenreHomeRow extends HomeRow {
  const PersonalGenreHomeRow({required this.genres, required this.items});

  final List<String> genres;
  final List<MediaItem> items;

  @override
  EntityId get id => EntityId(personalGenreRowId);
}

/// The streaming-service rail: a horizontal strip of service logos (Netflix,
/// Prime Video, Crunchyroll …) for the user's country, each opening that
/// service's catalogue.
///
/// Carries no items — the rail fetches its own list, because the services
/// available in a country are not a [HomeSection] and do not page.
final class StreamingServicesHomeRow extends HomeRow {
  const StreamingServicesHomeRow();

  @override
  EntityId get id => EntityId(streamingServicesRowId);
}

// ── Fixed row ids ───────────────────────────────────────────────────────────
// Constants (not getters on the classes) so the composer and editor can build
// the available-id list without instantiating rows.

const RowId localContinueRowId = RowId('local:continue');
const RowId trackerContinueRowId = RowId('tracker:continue');
const RowId newEpisodesRowId = RowId('tracker:new-episodes');

/// Video layouts only — `with_watch_providers` is a TMDB parameter, so the
/// rail has nothing to show on an anime/manga layout.
const RowId streamingServicesRowId = RowId('local:streaming-services');

/// D3 personal genre rail. Structural (not a section), visible by
/// default when it exists — the user picked those genres on purpose.
const RowId personalGenreRowId = RowId('local:personal-genres');

/// Statuses that get a row, in default order. Completed is deliberately not
/// one of them: it's the whole backlog, unbounded and rarely browsed from a
/// home screen.
const List<WatchStatus> trackerListRowStatuses = [
  WatchStatus.watching,
  WatchStatus.planning,
  WatchStatus.paused,
  WatchStatus.dropped,
];

/// Every tracker-driven row id, in default order — continue and new episodes
/// first, then the status buckets. Derived, not retyped, so the two lists
/// can't drift apart.
final List<RowId> trackerRowIds = [
  trackerContinueRowId,
  newEpisodesRowId,
  for (final s in trackerListRowStatuses) RowId('tracker:${s.name}'),
];

/// The tracker rows [kind] can actually fill. Reading has no episode feed —
/// `hasNewEpisode` is false for manga and novel — so a reading layout never
/// gets the new-episodes row, and the editor shouldn't offer a switch that
/// can never light up.
List<RowId> trackerRowIdsFor(ZKind? kind) =>
    kind == ZKind.manga || kind == ZKind.novel
    ? [
        for (final id in trackerRowIds)
          if (id != newEpisodesRowId) id,
      ]
    : trackerRowIds;

/// Whether [id] is one of the tracker rows (they default to hidden and only
/// exist where a tracker can answer).
bool isTrackerRowId(EntityId id) => id.startsWith('tracker:');
