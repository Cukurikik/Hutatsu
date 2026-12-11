import 'package:flutter/foundation.dart';
import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/mode/content_mode_cubit.dart';
import '../../../core/mode/content_mode.dart';
import '../../../core/di/injector.dart';
import '../../../core/anilist/anilist_service.dart';
import '../../../core/tracker/tracker.dart';
import 'my_list_cubit.dart';

/// State of the My List source-switcher, as a sealed phase hierarchy
/// (ronde 23). The old single class paired a [TrackerListSource] with a
/// status enum, so e.g. My List could carry a tracker status and a
/// tracker could sit in `idle` with entries. Now the source is part of
/// the phase: [TrackerListMyList] holds no data (the grid is driven by
/// the existing [MyListCubit] instead), and each tracker phase carries
/// only what that phase has.
sealed class TrackerListState {
  const TrackerListState();

  bool get isMyList => this is TrackerListMyList;

  /// The active tracker, or null when My List is selected.
  Tracker? get tracker => switch (this) {
    TrackerListMyList() => null,
    TrackerListLoading(:final tracker) => tracker,
    TrackerListReady(:final tracker) => tracker,
    TrackerListError(:final tracker) => tracker,
  };
}

/// The app's own saved list is showing.
final class TrackerListMyList extends TrackerListState {
  const TrackerListMyList();
}

/// A tracker's library fetch is in flight. [customListNames] can already
/// be present: the names arrive on their own request and a kind switch
/// folds them in whatever the phase.
final class TrackerListLoading extends TrackerListState {
  const TrackerListLoading({
    required this.tracker,
    this.customListNames = const [],
  });

  @override
  final Tracker tracker;

  /// The tracker's OWN custom lists, straight from the account rather
  /// than inferred from entries. Taken from the source so a list that's
  /// been created but has nothing in it still gets a tab — deriving from
  /// entries alone made a new list invisible until something was filed
  /// into it. AniList only; empty for MAL and Simkl, which have no such
  /// concept.
  final List<String> customListNames;
}

/// A tracker's library is on screen.
final class TrackerListReady extends TrackerListState {
  const TrackerListReady({
    required this.tracker,
    required this.entries,
    this.customListNames = const [],
  });

  @override
  final Tracker tracker;
  final List<MyListEntry> entries;
  final List<String> customListNames;
}

/// A tracker fetch failed. [entries] keeps whatever was already on
/// screen (a failed pull-to-refresh does not blank the grid), as the old
/// status copyWith retained them.
final class TrackerListError extends TrackerListState {
  const TrackerListError({
    required this.tracker,
    this.entries = const [],
    this.customListNames = const [],
  });

  @override
  final Tracker tracker;
  final List<MyListEntry> entries;
  final List<String> customListNames;
}

/// Drives the My List screen's source switcher. Holds the selected source and,
/// for a tracker, fetches its library once and caches it for the session (a
/// re-select doesn't refetch). [refresh] re-calls `tracker.fetchList()` for
/// pull-to-refresh. Selecting My List just flips back to the existing
/// [MyListCubit]-driven grid — no data is held here for it.
class TrackerListCubit extends Cubit<TrackerListState> {
  TrackerListCubit({this.pinnedKind})
    : super(const TrackerListMyList());

  /// The kind this screen was opened FOR, when it was opened for one.
  ///
  /// The hub opens "AniList → Manga" directly, so the app's current mode is
  /// not the right answer there — it would fetch the anime lists while the
  /// screen shows manga.
  final ContentMode? pinnedKind;

  /// Per-session cache of a tracker's mapped entries, keyed by tracker. Lets
  /// switching between sources re-show a list instantly without refetching.
  final Map<Tracker, List<MyListEntry>> _cache = {};

  /// Switch back to the app's own My List (rendered by [MyListCubit]).
  void selectMyList() {
    if (state.isMyList) return;
    emit(const TrackerListMyList());
  }

  /// Switch to [tracker]'s library. Uses the session cache when present;
  /// otherwise kicks off a fetch.
  void selectTracker(Tracker tracker, {ContentMode? kind}) {
    if (kind != null) _viewKind = kind;
    final cached = _cache[tracker];
    if (cached != null) {
      emit(
        TrackerListReady(
          tracker: tracker,
          entries: cached,
          // Carry the names over. Emitting a bare state dropped them, so the
          // custom-list tabs disappeared every time you switched back to this
          // tracker and only returned after a full reload.
          customListNames: _nameCache[(tracker, _kind)] ?? const [],
        ),
      );
      // Show the cached copy immediately, then quietly re-read. Without this
      // the session cache never expires: a title filed into a custom list on
      // the AniList website (or from another device) kept reading as 0 here
      // until the user happened to pull-to-refresh.
      unawaited(_fetch(tracker));
      return;
    }
    emit(TrackerListLoading(tracker: tracker));
    unawaited(_fetch(tracker));
  }

  ContentMode? _viewKind;

  /// Change the library's category without changing the app's catalogue mode.
  void selectKind(ContentMode kind) {
    if (isClosed || _viewKind == kind) return;
    _viewKind = kind;
    final tracker = state.tracker;
    if (tracker is! AniListService) return;
    emit(_withCustomListNames(_nameCache[(tracker, _kind)] ?? const []));
    unawaited(_loadCustomListNames(tracker));
  }

  /// Re-fetch the active tracker's list (pull-to-refresh). No-op for My List.
  Future<void> refresh() async {
    final tracker = state.tracker;
    if (tracker == null) return;
    await _fetch(tracker);
  }

  /// Cached per tracker AND kind: AniList keeps a separate set of custom
  /// lists for anime and for manga, so one cache per tracker handed back the
  /// anime names while you were looking at manga. The names change only when
  /// the user edits them, and the un-cached version re-queried AniList on
  /// every load — five times in half a minute, by the log.
  final Map<(Tracker, MediaKind), List<String>> _nameCache = {};

  /// The AniList side matching the mode on screen. Reading it here rather
  /// than taking it as a parameter keeps the call sites unchanged, and the
  /// mode cannot change without the screen rebuilding anyway.
  MediaKind get _kind {
    final mode =
        _viewKind ??
        pinnedKind ??
        (sl.isRegistered<ContentModeCubit>()
            ? sl<ContentModeCubit>().state
            : ContentMode.anime);
    // AniList has no novel lists — novels live on the manga side there, the
    // same as everywhere else in its API.
    return mode.isReading ? MediaKind.manga : MediaKind.anime;
  }

  /// Fetches the tracker's own custom list names and folds them into state.
  /// Never throws into the caller: the tabs are a bonus, the library is not.
  /// Exposed for tests: the names are fetched as a side effect of loading a
  /// library, and the kind they are fetched for is the thing worth pinning.
  @visibleForTesting
  Future<void> loadCustomListNamesForTest(Tracker t) => _loadCustomListNames(t);

  /// The current phase with its custom-list names replaced. The names
  /// arrive separately from the library, so they fold into whichever
  /// tracker phase is showing; My List has no names to fold.
  TrackerListState _withCustomListNames(List<String> names) => switch (state) {
    TrackerListMyList() => state,
    TrackerListLoading(:final tracker) => TrackerListLoading(
      tracker: tracker,
      customListNames: names,
    ),
    TrackerListReady(:final tracker, :final entries) => TrackerListReady(
      tracker: tracker,
      entries: entries,
      customListNames: names,
    ),
    TrackerListError(:final tracker, :final entries) => TrackerListError(
      tracker: tracker,
      entries: entries,
      customListNames: names,
    ),
  };

  Future<void> _loadCustomListNames(Tracker tracker) async {
    if (tracker is! AniListService) return;
    // Which side of AniList to read. It has no novel lists — novels live on
    // the manga side there, the same as everywhere else in its API.
    final kind = _kind;
    final cached = _nameCache[(tracker, kind)];
    if (cached != null) {
      if (!isClosed && state.tracker == tracker) {
        emit(_withCustomListNames(cached));
      }
      return;
    }
    try {
      final names = await tracker.customListNames(kind: kind);
      _nameCache[(tracker, kind)] = names;
      if (isClosed || state.tracker != tracker || kind != _kind) return;
      emit(_withCustomListNames(names));
    } catch (_) {
      // Leave the tabs off rather than disturbing a library that loaded fine.
    }
  }

  /// Drop the cached names so the next load re-reads them — used after the
  /// user creates a list, which is the only thing that changes them.
  void invalidateCustomListNames() => _nameCache.clear();

  Future<void> _fetch(Tracker tracker) async {
    try {
      final raw = await tracker.fetchList();
      if (isClosed) return;
      final entries = [
        for (final t in raw)
          MyListEntry(
            t.item,
            t.status,
            progress: t.progress,
            score: t.score,
            tmdbIsTv: t.tmdbIsTv,
            updatedAt: t.updatedAt,
            customLists: t.customLists,
            isPrivate: t.isPrivate,
            totalEpisodes: t.totalEpisodes,
            nextAiringEpisode: t.nextAiringEpisode,
            isUnreleased: t.isUnreleased,
          ),
      ];
      _cache[tracker] = entries;
      if (isClosed) return;
      // Ignore a result that lands after the user switched away.
      if (state.tracker != tracker) return;
      emit(
        TrackerListReady(
          tracker: tracker,
          entries: entries,
          customListNames: switch (state) {
            TrackerListMyList() => const [],
            TrackerListLoading(:final customListNames) => customListNames,
            TrackerListReady(:final customListNames) => customListNames,
            TrackerListError(:final customListNames) => customListNames,
          },
        ),
      );
      // The account's own list names arrive SEPARATELY, after the library is
      // already on screen. Awaiting them inline made the whole tab wait on a
      // second request it doesn't need — it looked unresponsive, and the
      // entries had been ready the whole time.
      unawaited(_loadCustomListNames(tracker));
    } catch (_) {
      if (isClosed || state.tracker != tracker) return;
      emit(switch (state) {
        TrackerListMyList() => state,
        TrackerListLoading(:final customListNames) => TrackerListError(
          tracker: tracker,
          customListNames: customListNames,
        ),
        TrackerListReady(:final entries, :final customListNames) =>
          TrackerListError(
            tracker: tracker,
            entries: entries,
            customListNames: customListNames,
          ),
        TrackerListError() => state,
      });
    }
  }
}
