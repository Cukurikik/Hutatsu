/// Assembles the "Because You…" row from data already on the device
/// (ronde 71). Candidates are only the catalogue sections Home has
/// already loaded (including the remembered-home cache paint) —
/// this file makes no request of any kind. Seeds and exclusions
/// come from the ACTIVE profile alone: its My List + local status
/// mirror, the tracker library Home already cached, its activity
/// ledger, and its watch/read history. Nothing personal is cached
/// persistently; the only memo is one in-memory result keyed by
/// profile + every input revision, so a profile switch, a Kids
/// profile, an adult-metadata change, incognito, or the per-profile
/// opt-out can never be served another state's picks.
library;

import 'package:hive/hive.dart';

import '../../../core/di/injector.dart';
import '../../../core/models/home_row.dart';
import '../../../core/models/home_section.dart';
import '../../../core/models/media_item.dart';
import '../../../core/models/provider_info.dart';
import '../../../core/models/watch_status.dart';
import '../../../core/playback/list_status_store.dart';
import '../../../core/playback/my_list.dart';
import '../../../core/playback/playback_prefs.dart';
import '../../../core/playback/watch_history.dart';
import '../../../core/privacy/incognito_mode.dart';
import '../../../core/profiles/viewer_profile.dart';
import '../../../core/reading/read_history.dart';
import '../../../core/stats/activity_ledger.dart';
import '../../../core/tracker/tracker.dart';
import '../../../core/zmode/zmode_ids.dart';
import '../because_you_prefs.dart';
import 'because_you_scorer.dart';

ProviderType _typeFor(ZKind kind) => switch (kind) {
  ZKind.anime => ProviderType.anime,
  ZKind.manga => ProviderType.manga,
  ZKind.novel => ProviderType.novel,
  ZKind.movie || ZKind.tv => ProviderType.movie,
};

bool _readingKind(ZKind kind) => kind == ZKind.manga || kind == ZKind.novel;

String _seedKey(MediaItem item) {
  final external = becauseYouExternalKeys(item);
  if (external.isNotEmpty) return (external.toList()..sort()).first;
  return '${item.sourceId}::${item.id}';
}

BecauseYouSeed? _librarySeed(
  MediaItem item,
  WatchStatus? status, {
  required ZKind kind,
  int? progress,
}) {
  if (item.type != _typeFor(kind)) return null;
  final completed = status == WatchStatus.completed;
  final watching = status == WatchStatus.watching;
  if (!completed && !watching) return null;
  // A tracker "watching" entry with no progress is a plan wearing
  // the wrong label; it must not seed taste. The own list carries
  // no progress, so null there means "not reported", not zero.
  if (watching && progress != null && progress <= 0) return null;
  return BecauseYouSeed(
    key: _seedKey(item),
    title: item.title,
    genres: item.genres,
    completed: completed,
    weight: completed
        ? becauseYouCompletedWeight
        : becauseYouWatchingWeight,
    reading: _readingKind(kind),
    isAdult: item.isAdult,
  );
}

String? _memoKey;
List<BecauseYouPick> _memoPicks = const [];

/// The picks for [sections] under [kind], or empty when the row
/// must be absent. [trackerLibrary] is the library Home already
/// holds for this kind (null when none was fetched — the row then
/// seeds from the own list and ledger alone, and a later load with
/// the library re-merges with full exclusions).
List<BecauseYouPick> becauseYouPicks({
  required List<HomeSection> sections,
  required ZKind kind,
  List<TrackerListItem>? trackerLibrary,
}) {
  // Incognito hides the row outright: past taste is not paraded
  // while recording is paused, and nothing here writes anything.
  if (IncognitoMode.on) return const [];

  final profiles = sl.isRegistered<ViewerProfileStore>()
      ? sl<ViewerProfileStore>()
      : null;
  final profileId = profiles?.dataProfileId ?? kDefaultProfileId;
  if (!BecauseYouPrefs.enabledFor(profileId)) return const [];

  // Fail-closed adult gate, the same shape the metadata repository
  // enforces: the global adult-metadata switch AND a non-Kids
  // profile. Either missing/off means adult seeds and candidates
  // are dropped by the scorer, independently.
  final adultMetadata =
      sl.isRegistered<PlaybackPrefs>() &&
      Hive.isBoxOpen(PlaybackPrefs.boxName) &&
      sl<PlaybackPrefs>().adultMetadata;
  final adultAllowed =
      adultMetadata && (profiles?.adultMetadataAllowed ?? false);

  final myList = sl.isRegistered<MyListStore>() ? sl<MyListStore>() : null;
  final statusStore = sl.isRegistered<ListStatusStore>()
      ? sl<ListStatusStore>()
      : null;
  final memoKey = [
    profileId,
    kind.name,
    adultAllowed,
    identityHashCode(sections),
    identityHashCode(trackerLibrary),
    myList?.revision.value ?? -1,
    statusStore?.revision.value ?? -1,
    WatchHistory.revision.value,
    ReadHistory.revision.value,
    Hive.isBoxOpen(ActivityLedger.boxName)
        ? Hive.box<Map>(ActivityLedger.boxName).length
        : -1,
  ].join('|');
  if (memoKey == _memoKey) return _memoPicks;

  final seeds = <BecauseYouSeed>[];
  final exclusions = BecauseYouExclusions();

  if (myList != null && Hive.isBoxOpen(MyListStore.boxName)) {
    final statusOpen = Hive.isBoxOpen(ListStatusStore.boxName);
    for (final item in myList.all()) {
      exclusions.addItem(item);
      final seed = _librarySeed(
        item,
        statusOpen && statusStore != null
            ? statusStore.statusOf(item)
            : null,
        kind: kind,
      );
      if (seed != null) seeds.add(seed);
    }
  }

  if (trackerLibrary != null) {
    for (final entry in trackerLibrary) {
      exclusions.addItem(entry.item);
      final seed = _librarySeed(
        entry.item,
        entry.status,
        kind: kind,
        progress: entry.progress,
      );
      if (seed != null) seeds.add(seed);
    }
  }

  if (sl.isRegistered<ActivityLedger>()) {
    final ledger = sl<ActivityLedger>().entriesFor(profileId);
    final format = _typeFor(kind).name;
    for (final entry in ledger.entries) {
      exclusions.addExact(entry.sourceId, entry.showId);
      if (!entry.completed || entry.format != format) continue;
      seeds.add(
        BecauseYouSeed(
          key: '${entry.sourceId}::${entry.showId}',
          title: entry.title,
          genres: entry.genres,
          completed: true,
          weight: becauseYouLedgerWeight,
          reading: _readingKind(kind),
        ),
      );
    }
  }

  if (sl.isRegistered<WatchHistory>() &&
      Hive.isBoxOpen(WatchHistory.boxName)) {
    for (final entry in sl<WatchHistory>().all()) {
      exclusions.addExact(entry.sourceId, entry.showId);
      final mal = entry.malId;
      if (mal != null) exclusions.externalKeys.add('mal:$mal');
    }
  }
  if (sl.isRegistered<ReadHistory>() && Hive.isBoxOpen(ReadHistory.boxName)) {
    for (final entry in sl<ReadHistory>().all()) {
      exclusions.addExact(entry.sourceId, entry.showId);
    }
  }

  final type = _typeFor(kind);
  final picks = scoreBecauseYou(
    candidates: [
      for (final section in sections)
        for (final item in section.items)
          if (item.type == type) item,
    ],
    seeds: seeds,
    exclusions: exclusions,
    adultAllowed: adultAllowed,
  );
  _memoKey = memoKey;
  _memoPicks = picks;
  return picks;
}
