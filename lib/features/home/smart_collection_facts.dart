import '../../core/collections/smart_collection.dart';
import '../../core/collections/smart_collection_evaluator.dart';
import '../../core/di/injector.dart';
import '../../core/playback/watch_history.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/reading/read_history.dart';
import 'cubit/my_list_cubit.dart';

/// Assembles evaluator facts for own-list entries (ronde 70).
///
/// History joins use the ACTIVE profile's watch/read history only
/// (both stores are profile-scoped), matched by exact source+id,
/// plus MAL id for watch history (a catalogue-saved title played
/// from a source keeps its MAL identity). Title matching is NOT
/// used: two editions share titles, and a false "already watched"
/// is worse than an honest miss.
///
/// The tracker entry's updatedAt is deliberately not read here:
/// "unwatched" and "stale" are about watching/reading, and that
/// timestamp moves for other reasons. Year stays null — saved
/// items carry no year and one is never invented.
class SmartFactsBuilder {
  SmartFactsBuilder({
    required this.adultAllowed,
    List<HistoryEntry> watchHistory = const [],
    List<ReadEntry> readHistory = const [],
  }) {
    for (final h in watchHistory) {
      _watchByKey.putIfAbsent('${h.sourceId}::${h.showId}', () => h);
      final mal = h.malId;
      if (mal != null) _watchByMal.putIfAbsent(mal, () => h);
    }
    for (final r in readHistory) {
      _readByKey.putIfAbsent('${r.sourceId}::${r.showId}', () => r);
    }
  }

  /// From the registered stores, when present (widget tests may
  /// register none — then history is honestly empty and the kids
  /// gate defaults to allowed, matching a non-kids profile).
  factory SmartFactsBuilder.fromStores() {
    return SmartFactsBuilder(
      adultAllowed: sl.isRegistered<ViewerProfileStore>()
          ? sl<ViewerProfileStore>().adultMetadataAllowed
          : true,
      watchHistory: sl.isRegistered<WatchHistory>()
          ? sl<WatchHistory>().all()
          : const [],
      readHistory: sl.isRegistered<ReadHistory>()
          ? sl<ReadHistory>().all()
          : const [],
    );
  }

  final bool adultAllowed;
  final _watchByKey = <String, HistoryEntry>{};
  final _watchByMal = <int, HistoryEntry>{};
  final _readByKey = <String, ReadEntry>{};

  static String keyOf(MyListEntry e) => '${e.item.sourceId}::${e.item.id}';

  SmartFacts factsOf(MyListEntry entry) {
    final item = entry.item;
    final key = keyOf(entry);
    final watch =
        _watchByKey[key] ??
        (item.malId == null ? null : _watchByMal[item.malId!]);
    final read = _readByKey[key];
    int? lastActivity;
    for (final t in [watch?.updatedAt, read?.updatedMs]) {
      if (t == null || t <= 0) continue;
      if (lastActivity == null || t > lastActivity) lastActivity = t;
    }
    return SmartFacts(
      key: key,
      genres: item.genres,
      watchStatus: entry.status,
      publicationStatus: item.status,
      catalogueScore: item.score,
      userScore: entry.score,
      // No year on a saved item: unknown, never invented.
      year: null,
      sourceId: item.sourceId,
      savedFrom: item.savedFrom,
      type: item.type,
      isAdult: item.isAdult,
      adultAllowed: adultAllowed,
      progress: entry.progress,
      hasHistory: watch != null || read != null,
      lastActivityMs: lastActivity,
      savedAtMs: item.savedAtMs,
    );
  }

  /// Evaluates [collection] over [entries] with this builder.
  SmartEvaluation<MyListEntry> evaluate(
    SmartCollection collection,
    List<MyListEntry> entries, {
    int? nowMs,
  }) {
    return evaluateSmartCollection(
      collection,
      entries,
      factsOf,
      nowMs: nowMs ?? DateTime.now().millisecondsSinceEpoch,
    );
  }
}
