import 'dart:async';
import 'dart:collection';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/di/injector.dart';
import '../../core/mode/content_mode_cubit.dart';
import '../../core/models/media_item.dart';
import '../../core/models/provider_info.dart';
import '../../core/models/watch_status.dart';
import '../../core/collections/smart_collection.dart';
import '../../core/collections/smart_collection_evaluator.dart';
import '../../core/collections/smart_collection_store.dart';
import '../../core/playback/category_store.dart';
import '../../core/playback/my_list.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/theme/app_text.dart';
import '../../core/playback/playback_prefs.dart' show PosterCardLayout;
import '../../core/playback/watch_history.dart';
import '../../core/stremio/stremio_library_badge.dart';
import '../../core/stremio/stremio_ref.dart';
import '../../core/prefs/list_sort.dart';
import '../../core/theme/app_colors.dart';
import '../../core/tracker/tracker_item_url.dart';
import '../../l10n/l10n.dart';
import '../../core/tracker/tracker_hub.dart';
import '../../core/tv/tv_keys.dart';
import '../../core/ui/tv_poster_tile.dart';
import '../../core/tv/tv_shell_tab_scope.dart';
import '../../core/ui/poster_card.dart';
import '../../core/poster_source/custom_poster_prefs.dart';
import 'list_status_sheet.dart';
import '../../core/ui/states.dart';
import '../../core/ui/tracker_entry_sheet.dart';
import '../../core/ui/tracker_badge.dart';
import 'cubit/my_list_cubit.dart';
import 'cubit/tracker_list_cubit.dart';
import 'library_filter.dart';
import 'smart_collection_editor.dart';
import 'smart_collection_facts.dart';
import 'home_screen_tv.dart' show TvBackdropStage;
import 'my_list_tv_panel.dart';
import '../../core/ui/tv_glass_pill.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/collections/stable_sort.dart';

/// Left inset of the tabs and grid, the same as Home's rows.
const double _kEdge = 24;

/// Grid columns for portrait posters: seven across, so a long list goes
/// down a row at a time instead of along one endless row.
const int _kPortraitColumns = 7;

/// Grid columns when the user picked wide posters.
const int _kWideColumns = 3;

/// Space between grid columns.
const double _kGridGap = 14;

/// Grid insets: room for the focused poster's scale and ring on every side.
const EdgeInsets _kGridPadding = EdgeInsets.fromLTRB(_kEdge, 12, 24, 24);

/// TV My List backed by [MyListCubit] (own list) and [TrackerListCubit]
/// (AniList / MAL / Simkl when connected).
///
/// Laid out like Home ([TvBackdropStage]): the focused title's backdrop fills
/// the top of the screen with its logo (or title), type / year / episodes
/// line, rating, list status with progress, and synopsis top-left
/// ([MyListTvStageInfo]). The source pills sit top-right. Just above the
/// posters, the status tabs show ONE list at a time (Watching, Planning,
/// ...), and that list is a seven-across poster grid that scrolls down.
///
/// OK on a poster opens the show page (or Search for a tracker stub that
/// can't be identified); a held OK opens the same status/remove sheet as
/// the phone long-press. The rail↔content focus bridge in [RootShellTv]
/// handles LEFT from the first column → rail.
class MyListScreenTv extends StatefulWidget {
  const MyListScreenTv({super.key, this.initialStatus});

  /// Land on one status chip instead of All — same contract as the phone
  /// screen's [MyListScreen.initialStatus].
  final WatchStatus? initialStatus;

  @override
  State<MyListScreenTv> createState() => _MyListScreenTvState();
}

class _MyListScreenTvState extends State<MyListScreenTv> {
  late WatchStatus? _statusFilter = widget.initialStatus;
  // Until a chip is picked, the first chip (Watching by default) is on screen.
  bool _pickedFilter = false;
  String? _customListFilter;
  String? _categoryFilter;
  String? _smartFilter;

  /// Last own-list entries the grid drew: the exact pool smart
  /// chips evaluate, reused as the editor preview pool.
  List<MyListEntry> _lastEntries = const [];

  /// Memoised smart evaluations (no history re-read per build).
  final SmartEvaluationsCache _smartCache = SmartEvaluationsCache();
  String? _lastRememberedSmartOrder;

  SmartCollectionStore? get _smart => sl.isRegistered<SmartCollectionStore>()
      ? sl<SmartCollectionStore>()
      : null;

  void _onSmartChanged() {
    if (mounted) setState(() {});
  }

  /// Smart collections the TV can show: video mode only, so ones
  /// stamped manga/novel stay on the phone's reading tabs.
  List<SmartCollection> get _smartCollections => [
    for (final c in _smart?.all() ?? const <SmartCollection>[])
      if (c.kind == null || c.kind == 'anime' || _smartFilter == c.id) c,
  ];
  ListSort? _sort = ListSortPrefs.sortBy;
  bool _sortDesc = ListSortPrefs.descending;

  CategoryStore? get _cats =>
      sl.isRegistered<CategoryStore>() ? sl<CategoryStore>() : null;

  /// The title the backdrop shows: the focused poster's, or the first one of
  /// the list on screen.
  final ValueNotifier<MediaItem?> _stageFocus = ValueNotifier(null);

  /// Shown by the backdrop until any poster takes focus.
  MediaItem? _firstShown;

  /// Whether the own list (not a tracker) is on screen.
  bool _ownList = true;

  /// The backdrop item looked up for each list entry, and the entry key
  /// each backdrop item stands for, so the info block can find the latest
  /// entry (status and progress) for the title the backdrop shows.
  final Map<MyListEntry, MediaItem> _stageItemOf = HashMap.identity();
  final Map<MediaItem, String> _keyOfStageItem = HashMap.identity();
  final Map<String, MyListEntry> _entryByKey = {};

  /// Wraps the first poster, so the page can put focus on it when its tab
  /// opens.
  final FocusNode _firstPosterWrap = FocusNode(
    canRequestFocus: false,
    skipTraversal: true,
  );

  /// Grid index of the focused poster, or -1 when focus is elsewhere.
  int _focusedIndex = -1;

  /// Number of posters in the grid now, and how many sit in one row.
  int _gridCount = 0;
  int _gridColumns = _kPortraitColumns;

  /// The shell tab shown last time this page looked, to spot it opening.
  int? _shellTab;

  /// Own list was empty last build, to spot a refill.
  bool _ownWasEmpty = false;

  /// Focus was on a poster when the own list emptied, so
  /// a refill owes the user their place back.
  bool _refillRefocus = false;

  /// Focus moved after the emptying settled: a user
  /// choice a refill must not fight.
  bool _refillUserMoved = false;
  bool _refillSettled = false;
  VoidCallback? _refillListener;

  /// Emptying generation, so a settle callback from an
  /// earlier empty phase cannot settle a later one
  /// during rapid empty/fill churn (siklus63).
  int _refillGeneration = 0;

  /// Node focus restored to after the poster unmounted;
  /// the first move after settle is that restoration,
  /// later moves away from it are user choices.
  FocusNode? _refillRestorationNode;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tab = context
        .dependOnInheritedWidgetOfExactType<TvShellTabScope>()
        ?.activeIndex;
    if (tab != _shellTab) {
      _shellTab = tab;
      if (tab == TvShellTab.myList) {
        // Runs after the shell has focused the page's first control (the
        // chips), so opening My List from the dock lands on the first poster.
        // RB4 siklus57: a shell tab switch scheduled after this frame was
        // built (dock double-move) has not run didChangeDependencies yet
        // when post-frame callbacks drain, so recheck the tab on the next
        // frame before stealing focus from the page actually shown.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _shellTab != TvShellTab.myList) return;
          // RB4 siklus58 (jarum review57 #4): a manual focus
          // move (or a route pushed) inside the deferred
          // frame must win -- stealing one frame later is a
          // focus fight, and stealing under a pushed route
          // strands focus below the top route. Capture who
          // holds focus now; if it moves outside this page
          // before the deferred frame, leave it alone.
          // RB4 siklus59 (jarum review58 #4): inside the
          // page counts too -- a poster/filter the user
          // already chose must not be fought back to the
          // first poster. A scope node (total unfocus)
          // is nobody choosing, so the steal still lands.
          final focusAtSchedule = FocusManager.instance.primaryFocus;
          // RB4 siklus60 (jarum review59 #2): the list can
          // still be empty when the deferred frame drains
          // and fill a frame later (async load landing in
          // the opening window); the steal then found no
          // poster and focus stranded on the dock. Retry a
          // bounded number of frames while nobody else has
          // chosen a node -- the same guards cancel the
          // retry the moment the user/shell moves focus,
          // a route covers the page, or the tab flips.
          void attemptSteal(int framesLeft) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted || _shellTab != TvShellTab.myList) return;
              if (ModalRoute.of(context)?.isCurrent == false) {
                // RB4 siklus61 (jarum review60 #2): a route
                // pushed and popped inside the opening
                // window killed the steal outright, leaving
                // focus on the dock. A covered page is not
                // a user choice: retry within the same
                // bound; a route still up when the bound
                // is spent keeps its focus untouched.
                if (framesLeft > 0) {
                  attemptSteal(framesLeft - 1);
                  WidgetsBinding.instance.scheduleFrame();
                }
                return;
              }
              final primary = FocusManager.instance.primaryFocus;
              if (primary != null &&
                  primary is! FocusScopeNode &&
                  !identical(primary, focusAtSchedule)) {
                return;
              }
              final target = _firstPosterWrap.traversalDescendants
                  .where((n) => n.canRequestFocus)
                  .firstOrNull;
              if (target != null) {
                target.requestFocus();
                // A poster built this frame can still be
                // detached from its wrap node (parent null),
                // making requestFocus a no-op; verify the
                // steal landed and retry within the bound.
                if (!identical(
                        FocusManager.instance.primaryFocus, target) &&
                    framesLeft > 0) {
                  attemptSteal(framesLeft - 1);
                  WidgetsBinding.instance.scheduleFrame();
                }
              } else if (framesLeft > 0) {
                attemptSteal(framesLeft - 1);
                WidgetsBinding.instance.scheduleFrame();
              }
            });
          }

          attemptSteal(5);
          WidgetsBinding.instance.scheduleFrame();
        });
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _smart?.revision.addListener(_onSmartChanged);
  }

  @override
  void dispose() {
    if (_refillListener != null) {
      FocusManager.instance.removeListener(_refillListener!);
      _refillListener = null;
    }
    _smart?.revision.removeListener(_onSmartChanged);
    _stageFocus.dispose();
    _firstPosterWrap.dispose();
    super.dispose();
  }

  /// This device's watch history, newest play per show, looked up by
  /// source + show id, by MAL id, and by title. Re-read each time the own
  /// list draws, so a title just watched shows its new progress.
  Map<String, HistoryEntry> _historyByShow = const {};
  Map<int, HistoryEntry> _historyByMal = const {};
  Map<String, HistoryEntry> _historyByTitle = const {};

  /// Re-reads the watch history into the lookups above.
  void _readHistory() {
    if (!sl.isRegistered<WatchHistory>()) return;
    final byShow = <String, HistoryEntry>{};
    final byMal = <int, HistoryEntry>{};
    final byTitle = <String, HistoryEntry>{};
    // Newest first, so the first one seen per key is the latest play.
    for (final h in sl<WatchHistory>().all()) {
      byShow.putIfAbsent('${h.sourceId}:${h.showId}', () => h);
      if (h.malId != null) byMal.putIfAbsent(h.malId!, () => h);
      final title = h.showTitle.trim().toLowerCase();
      if (title.isNotEmpty) byTitle.putIfAbsent(title, () => h);
    }
    _historyByShow = byShow;
    _historyByMal = byMal;
    _historyByTitle = byTitle;
  }

  /// The latest play of an own-list [item] on this device, or null.
  HistoryEntry? _historyFor(MediaItem item) =>
      _historyByShow['${item.sourceId}:${item.id}'] ??
      (item.malId == null ? null : _historyByMal[item.malId!]) ??
      _historyByTitle[item.title.trim().toLowerCase()];

  /// Episodes watched for [entry]: the tracker's count, or for the own list
  /// the count read from this device's watch history.
  int? _progressOf(MyListEntry entry) {
    if (entry.progress != null || !_ownList) return entry.progress;
    final h = _historyFor(entry.item);
    return h == null ? null : episodesWatchedFrom(h);
  }

  /// [entries] without manga and novels, which the TV cannot open.
  static List<MyListEntry> _videoOnly(List<MyListEntry> entries) => [
    for (final e in entries)
      if (e.item.type != ProviderType.manga &&
          e.item.type != ProviderType.novel)
        e,
  ];

  /// [entries] with one card per show. The same show saved from two places
  /// (the catalogue and a source, say) showed twice. Matched by MAL,
  /// AniList or TMDB id, or by the same title and kind when neither copy
  /// names a different MAL id; the copy with a status wins, else the first.
  static List<MyListEntry> _withoutDuplicates(List<MyListEntry> entries) {
    final out = <MyListEntry>[];
    final slotOf = <String, int>{};
    for (final e in entries) {
      final item = e.item;
      final title = item.title.trim().toLowerCase();
      final keys = [
        if (item.malId != null) 'mal:${item.malId}',
        if (item.anilistId != null) 'al:${item.anilistId}',
        if (item.tmdbId != null) 'tmdb:${item.tmdbId}:${item.tmdbIsTv}',
        if (title.isNotEmpty) 'title:${item.type.name}:$title',
      ];
      int? slot;
      for (final k in keys) {
        final at = slotOf[k];
        if (at == null) continue;
        final other = out[at].item.malId;
        // Same title, different MAL ids: two shows (a remake, say).
        if (k.startsWith('title:') &&
            other != null &&
            item.malId != null &&
            other != item.malId) {
          continue;
        }
        slot = at;
        break;
      }
      if (slot == null) {
        slot = out.length;
        out.add(e);
      } else if (out[slot].status == null && e.status != null) {
        out[slot] = e;
      }
      for (final k in keys) {
        slotOf.putIfAbsent(k, () => slot!);
      }
    }
    return out;
  }

  /// Identity of an entry across list reloads.
  static String _key(MyListEntry e) => '${e.item.sourceId}:${e.item.id}';

  /// The item the backdrop looks [entry]'s art up by. Tracker stubs are
  /// looked up by their catalogue id. Cached so the same entry always gives
  /// the same item.
  MediaItem _stageItem(MyListEntry entry) {
    final known = _stageItemOf[entry];
    if (known != null) return known;
    if (_stageItemOf.length > 600) {
      _stageItemOf.clear();
      _keyOfStageItem.clear();
    }
    final item = _ownList
        ? entry.item
        : (playableTrackerItem(entry.item) ?? entry.item);
    _stageItemOf[entry] = item;
    _keyOfStageItem[item] = _key(entry);
    _entryByKey[_key(entry)] = entry;
    return item;
  }

  /// Hands the list on screen to the backdrop after this frame: the latest
  /// entries for the info block, and its first title. When the list itself
  /// changed (another tab or source) and focus is not on a poster, the
  /// backdrop jumps to the new list's first title.
  void _publishShown(List<MyListEntry> shown) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final e in shown) {
        _entryByKey[_key(e)] = e;
      }
      final first = shown.isEmpty ? null : _stageItem(shown.first);
      final firstKey = first == null ? null : _keyOfStageItem[first];
      final shownKey = _firstShown == null
          ? null
          : _keyOfStageItem[_firstShown!];
      if (firstKey == shownKey) return;
      setState(() => _firstShown = first);
      if (first != null && _focusedIndex < 0) _stageFocus.value = first;
    });
  }

  /// RIGHT from the last poster of a row stays put: without this the move
  /// jumped up to the source pills in the top-right corner.
  KeyEventResult _onGridKey(FocusNode _, KeyEvent event) {
    if (event.isUp ||
        event.direction != TraversalDirection.right ||
        _focusedIndex < 0) {
      return KeyEventResult.ignored;
    }
    final lastInRow =
        _focusedIndex % _gridColumns == _gridColumns - 1 ||
        _focusedIndex >= _gridCount - 1;
    return lastInRow ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  Future<void> _openOwnItem(BuildContext context, MediaItem item) async {
    final cubit = context.read<MyListCubit>();
    await Navigator.of(context).pushDetail<void>(DetailRouteArgs(item: item));
    cubit.reload();
  }

  /// TV used to send EVERY tracker entry to a search, even the ones carrying
  /// the catalogue id that opens Detail directly. Same rule as the phone now:
  /// open it if we can identify it, search only when we cannot.
  void _openTrackerItem(BuildContext context, MediaItem stub) {
    final item = playableTrackerItem(stub);
    if (item != null) {
      _openOwnItem(context, item);
      return;
    }
    Navigator.of(context).pushSearch<void>(SearchRouteArgs(initialQuery: stub.title));
  }

  ListSort _sortFor({required bool isMyList}) {
    final chosen = _sort;
    if (chosen != null && optionsFor(isMyList: isMyList).contains(chosen)) {
      return chosen;
    }
    return defaultSortFor(isMyList: isMyList);
  }

  void _cycleSort({required bool isMyList}) {
    final options = optionsFor(isMyList: isMyList);
    final current = _sortFor(isMyList: isMyList);
    final i = options.indexOf(current);
    final next = options[(i + 1) % options.length];
    setState(() => _sort = next);
    ListSortPrefs.save(next, _sortDesc);
  }

  Future<void> _arrangeTabs(List<ListCategory> categories) async {
    final profileId = _cats?.profileId ?? kDefaultProfileId;
    await Navigator.of(context).pushArrangeTabs<void>(ArrangeTabsRouteArgs(categories: categories, smartCollections: _smartCollections, profileId: profileId, reading: sl.isRegistered<ContentModeCubit>() &&
              sl<ContentModeCubit>().state.isReading));
    if (mounted) setState(() {});
  }

  void _toggleSortDir({required bool isMyList}) {
    setState(() => _sortDesc = !_sortDesc);
    ListSortPrefs.save(_sortFor(isMyList: isMyList), _sortDesc);
  }

  /// Opens the smart collection editor with the D-pad (create when
  /// [existing] is null); Back leaves without saving.
  Future<void> _openSmartEditor({SmartCollection? existing}) async {
    final store = _smart;
    if (store == null) return;
    final saved = await Navigator.of(context).push<SmartCollection>(
      MaterialPageRoute(
        builder: (_) => SmartCollectionEditor(
          store: store,
          entries: _lastEntries,
          entriesProvider: () => _lastEntries,
          existing: existing,
          kind: 'anime',
          onOpenItem: (item) => _openOwnItem(context, item),
        ),
      ),
    );
    if (!mounted) return;
    setState(() {
      if (saved != null && store.all().any((c) => c.id == saved.id)) {
        _pickedFilter = true;
        _statusFilter = null;
        _customListFilter = null;
        _categoryFilter = null;
        _smartFilter = saved.id;
      } else if (_smartFilter != null &&
          !store.all().any((c) => c.id == _smartFilter)) {
        _smartFilter = null;
      }
    });
  }

  void _selectFilter(EntityId id) {
    setState(() {
      _statusFilter = null;
      _customListFilter = null;
      _categoryFilter = null;
      _smartFilter = null;
      _pickedFilter = true;
      if (id.startsWith('smart:')) {
        _smartFilter = id.substring(6);
      } else if (id.startsWith('status:')) {
        final name = id.substring(7);
        _statusFilter = WatchStatus.values.firstWhere((s) => s.name == name);
      } else if (id.startsWith('cat:')) {
        _categoryFilter = id.substring(4);
      } else if (id.startsWith('list:')) {
        _customListFilter = id.substring(5);
      }
    });
  }

  /// Records the selected smart chip's member order from the
  /// evaluation this build computed (library changes while the
  /// chip stays open included), post-frame and deduped; the store
  /// merges so another mode's members survive.
  void _scheduleRememberSmartOrder(
    String id,
    SmartEvaluation<MyListEntry> evaluation,
  ) {
    final keys = [for (final e in evaluation.matched) SmartFactsBuilder.keyOf(e)];
    final fingerprint = '$id|${keys.join('|')}';
    if (_lastRememberedSmartOrder == fingerprint) return;
    _lastRememberedSmartOrder = fingerprint;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final store = _smart;
      if (store == null || !mounted) return;
      unawaited(store.rememberMemberOrder(id, keys));
    });
  }

  EntityId get _selectedFilterId {
    if (_smartFilter != null) return EntityId('smart:$_smartFilter');
    if (_categoryFilter != null) return EntityId('cat:$_categoryFilter');
    if (_customListFilter != null) return EntityId('list:$_customListFilter');
    if (_statusFilter != null) return EntityId('status:${_statusFilter!.name}');
    return EntityId('all');
  }

  @override
  Widget build(BuildContext context) {
    final reading =
        sl.isRegistered<ContentModeCubit>() &&
        sl<ContentModeCubit>().state.isReading;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: BlocBuilder<TrackerListCubit, TrackerListState>(
        builder: (context, tlState) {
          if (_ownList != tlState.isMyList) {
            _ownList = tlState.isMyList;
            _stageItemOf.clear();
            _keyOfStageItem.clear();
          }
          final ownEmpty = context.select<MyListCubit, bool>(
            (c) => !c.state.any(
              (e) =>
                  e.item.type != ProviderType.manga &&
                  e.item.type != ProviderType.novel,
            ),
          );
          final (band, rows) = tlState.isMyList
              ? _ownListBody(context)
              : _trackerBody(context, tlState);
          return TvBackdropStage(
            focused: _stageFocus,
            fallback: _firstShown,
            active: true,
            metaOf: (_) => Future.value(null),
            infoBuilder: (item, logoUrl) {
              final key = _keyOfStageItem[item];
              final entry = key == null ? null : _entryByKey[key];
              if (entry == null) return const SizedBox.shrink();
              return MyListTvStageInfo(
                entry: entry,
                logoUrl: logoUrl,
                lookupItem: (_) => item,
                reading: reading,
                lastWatched: _ownList ? _historyFor(entry.item) : null,
              );
            },
            header: Align(
              alignment: Alignment.topRight,
              child: _SourceChips(
                tlState: tlState,
                // With posters the first one takes focus.
                autofocus: tlState.isMyList && ownEmpty,
              ),
            ),
            band: band,
            rows: rows,
          );
        },
      ),
    );
  }

  /// The status tabs and the grid of the own list.
  (Widget?, Widget) _ownListBody(BuildContext context) {
    return (
      null,
      BlocBuilder<MyListCubit, List<MyListEntry>>(
        builder: (context, all) {
          // The TV has no reader: saved manga or novels (from a restored
          // backup, say) are left out.
          final entries = _withoutDuplicates(_videoOnly(all));
          _readHistory();
          if (entries.isEmpty) {
            if (!_ownWasEmpty) {
              _refillRefocus = _focusedIndex >= 0;
              _refillUserMoved = false;
              _refillSettled = false;
              _refillGeneration++;
              // RB4 siklus66: a second empty cycle under a
              // pushed route reset the known restoration
              // node and the covered listener could not
              // re-record it, so the siklus65 first-visible
              // guard never fired and a user move before
              // the drain frame was fought. Keep the known
              // node while it is still mounted; a dead node
              // is re-recorded by the listener as before.
              if (_refillRestorationNode?.context == null) {
                _refillRestorationNode = null;
              }
              if (_refillRefocus) {
                void listener() {
                  if (!_refillSettled || !mounted) return;
                  // A choice inside a pushed route or on
                  // another tab dies with that route/tab
                  // (siklus62 opening precedent); only
                  // moves on this page count.
                  if (_shellTab != null &&
                      _shellTab != TvShellTab.myList) {
                    return;
                  }
                  if (ModalRoute.of(context)?.isCurrent ==
                      false) {
                    return;
                  }
                  final primary =
                      FocusManager.instance.primaryFocus;
                  // Probed siklus63: settle callback runs
                  // while the poster still holds focus,
                  // then restoration moves to the shell
                  // choice. That first move is churn, not
                  // a choice; a later move away from the
                  // restoration node (rail, empty-state
                  // action) is the user choosing.
                  if (_refillRestorationNode == null) {
                    _refillRestorationNode = primary;
                    return;
                  }
                  if (!identical(
                      primary, _refillRestorationNode)) {
                    _refillUserMoved = true;
                  }
                }

                _refillListener = listener;
                FocusManager.instance.addListener(listener);
                // Restoration and empty-state autofocus
                // churn focus during the emptying frame;
                // moves after that one frame are user
                // choices. RB4 siklus63 (jarum review62
                // #2): the old two-frame settle fought a
                // user move landing one frame after
                // emptying (rail or the empty-state
                // action, whose node unmounts on refill
                // so the inside-page guard never saw it).
                final generation = _refillGeneration;
                WidgetsBinding.instance
                    .addPostFrameCallback((_) {
                  if (generation == _refillGeneration) {
                    _refillSettled = true;
                  }
                });
              }
            }
            _ownWasEmpty = true;
            _publishShown(const []);
            return EmptyState(
              icon: Icons.bookmark_outline,
              message: context.l10n.titlesYouAddAppearHere,
              actionLabel: context.l10n.findSomething,
              autofocus: true,
              onAction: () => Navigator.of(
                context,
              ).pushSearch<void>(SearchRouteArgs()),
            );
          }
          if (_ownWasEmpty) {
            _ownWasEmpty = false;
            final refocus = _refillRefocus && !_refillUserMoved;
            _refillRefocus = false;
            if (_refillListener != null) {
              FocusManager.instance
                  .removeListener(_refillListener!);
              _refillListener = null;
            }
            if (refocus) {
              // RB4 siklus62 (jarum review61 #2): emptying
              // the list under a focused poster restores
              // focus to the shell choice, and the refill
              // left it there -- poster autofocus does
              // not reclaim it (probed: primary=dock).
              // Give the place back only when focus was
              // on a poster at emptying and has not since
              // moved since emptying (chips, rail or the
              // empty-state action are user choices);
              // unchanged restoration focus is not a
              // choice. Route/tab guards as the steal.
              // RB4 siklus63 (jarum review62 #2): a
              // refill landing under a pushed route (or
              // on a hidden tab) used to be consumed
              // outright, so popping back stranded focus
              // on the dock. Covered frames wait without
              // spending the bound (siklus64); once
              // visible, land only after the primary node
              // is unchanged for a frame, so a user move
              // right after the pop is not fought.
              // RB4 siklus64 (jarum review63 #2): covered
              // frames must not spend the retry bound --
              // a detail route can cover the refill for
              // seconds (>>5 frames), and the old bound
              // expired underneath it, stranding focus on
              // the dock at pop. While covered, piggyback
              // natural frames only (no scheduleFrame, so
              // an idle covered page does not spin); the
              // pop/tab-return frame resumes the chain.
              // A primary in a non-current route counts
              // as covered (pop transition). First visible
              // frame records the restoration node and
              // waits one stable frame; a move to the
              // underlying route while the covering node
              // is still mounted, or any move after the
              // restoration node is recorded, is a user
              // choice and aborts the refill.
              void attemptRefill(
                int framesLeft,
                FocusNode? coveredPrimary,
                FocusNode? visiblePrimary,
              ) {
                WidgetsBinding.instance
                    .addPostFrameCallback((_) {
                  if (!mounted) return;
                  final primary =
                      FocusManager.instance.primaryFocus;
                  final primaryContext = primary?.context;
                  final primaryRouteCurrent =
                      primaryContext == null ||
                          (ModalRoute.of(primaryContext)
                                  ?.isCurrent ??
                              true);
                  final covered = (_shellTab != null &&
                          _shellTab != TvShellTab.myList) ||
                      ModalRoute.of(context)?.isCurrent ==
                          false ||
                      !primaryRouteCurrent;
                  if (covered) {
                    attemptRefill(
                      framesLeft,
                      primary ?? coveredPrimary,
                      null,
                    );
                    return;
                  }
                  if (primary != null &&
                      primary is! FocusScopeNode) {
                    var insidePage = false;
                    primary.context?.visitAncestorElements((e) {
                      if (e.widget is MyListScreenTv) {
                        insidePage = true;
                      }
                      return !insidePage;
                    });
                    if (insidePage) return;
                  }
                  if (coveredPrimary != null &&
                      visiblePrimary == null) {
                    // RB4 siklus65 (jarum review64 #2b): a
                    // user move after the covering node
                    // unmounts but before this first visible
                    // frame was recorded as the restoration
                    // node and then fought. The empty-phase
                    // restoration node is already known: a
                    // first visible primary that is neither
                    // it nor the covering node is a user
                    // choice, not framework restoration.
                    if (_refillRestorationNode != null &&
                        primary != null &&
                        primary is! FocusScopeNode &&
                        !identical(
                            primary, _refillRestorationNode) &&
                        !identical(primary, coveredPrimary)) {
                      return;
                    }
                    if (!identical(primary, coveredPrimary) &&
                        ((coveredPrimary.context as Element?)?.mounted ?? false) &&
                        primary != null &&
                        primary is! FocusScopeNode) {
                      return;
                    }
                    if (primary == null ||
                        primary is FocusScopeNode) {
                      if (framesLeft > 0) {
                        attemptRefill(framesLeft - 1,
                            coveredPrimary, null);
                        WidgetsBinding.instance.scheduleFrame();
                      }
                      return;
                    }
                    if (framesLeft > 0) {
                      attemptRefill(
                          framesLeft - 1, coveredPrimary, primary);
                      WidgetsBinding.instance.scheduleFrame();
                    }
                    return;
                  }
                  if (visiblePrimary != null &&
                      !identical(primary, visiblePrimary)) {
                    return;
                  }
                  _firstPosterWrap.traversalDescendants
                      .where((n) => n.canRequestFocus)
                      .firstOrNull
                      ?.requestFocus();
                });
              }

              attemptRefill(5, null, null);
            }
          }
          return _filteredGrid(
            context,
            entries: entries,
            isMyList: true,
            autofocusFirst: true,
            onTap: (item) => _openOwnItem(context, item),
            onLongPress: (entry) {
              final cubit = context.read<MyListCubit>();
              showListStatusSheet(
                context,
                item: entry.item,
                malId: entry.item.malId,
                tmdbId: entry.item.tmdbId,
                tmdbIsTv: entry.item.tmdbIsTv,
                imdbId: entry.item.imdbId,
                onChanged: cubit.reload,
              );
            },
          );
        },
      ),
    );
  }

  /// The status tabs and the grid of a tracker's list, or its loading,
  /// error or empty state.
  (Widget?, Widget) _trackerBody(
    BuildContext context,
    TrackerListState tlState,
  ) {
    // AniList and MAL hand back the manga side of the account too; the TV
    // has no reader, so those rows stay off this page like the own list's.
    // Ronde 23: exhaustive switch over the sealed phase. My List never
    // reaches this body, but renders the old idle empty state if it did.
    final trackerEntries = _videoOnly(switch (tlState) {
      TrackerListMyList() || TrackerListLoading() => const <MyListEntry>[],
      TrackerListReady(:final entries) => entries,
      TrackerListError(:final entries) => entries,
    });
    // Loading, error and empty states leave the backdrop on the last title.
    if (tlState is TrackerListLoading ||
        tlState is TrackerListError ||
        trackerEntries.isEmpty) {
      _publishShown(const []);
    }
    switch (tlState) {
      case TrackerListLoading():
        return (
          null,
          Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.only(top: 48),
              child: CircularProgressIndicator(color: AppColors.accent),
            ),
          ),
        );
      case TrackerListError():
        return (
          null,
          EmptyState(
            icon: Icons.cloud_off_rounded,
            message: context.l10n.couldnTLoadTryAgainFromSettings,
            actionLabel: context.l10n.tryAgain,
            autofocus: true,
            onAction: () => context.read<TrackerListCubit>().refresh(),
          ),
        );
      case TrackerListMyList():
        return (
          null,
          EmptyState(
            icon: Icons.bookmark_outline,
            message: context.l10n.noTitlesInThisList,
            actionLabel: context.l10n.findSomething,
            autofocus: true,
            onAction: () => Navigator.of(
              context,
            ).pushSearch<void>(SearchRouteArgs()),
          ),
        );
      case TrackerListReady(:final customListNames):
        if (trackerEntries.isEmpty) {
          return (
            null,
            EmptyState(
              icon: Icons.bookmark_outline,
              message: context.l10n.noTitlesInThisList,
              actionLabel: context.l10n.findSomething,
              autofocus: true,
              onAction: () => Navigator.of(
                context,
              ).pushSearch<void>(SearchRouteArgs()),
            ),
          );
        }
        final tracker = tlState.tracker;
        return (
          null,
          _filteredGrid(
            context,
            entries: trackerEntries,
            isMyList: false,
            customListNames: customListNames,
            autofocusFirst: true,
            onTap: (item) => _openTrackerItem(context, item),
            onLongPress: (entry) {
              showTrackerEntrySheet(
                context,
                tracker: tracker,
                item: entry.item,
                status: entry.status,
                progress: entry.progress,
                score: entry.score,
                tmdbIsTv: entry.tmdbIsTv,
                customLists: entry.customLists,
                isPrivate: entry.isPrivate,
                onFind: () => _openTrackerItem(context, entry.item),
                onChanged: () => context.read<TrackerListCubit>().refresh(),
              );
            },
          ),
        );
    }
  }

  /// The status tabs (one list at a time) over the grid of that list.
  Widget _filteredGrid(
    BuildContext context, {
    required List<MyListEntry> entries,
    required bool isMyList,
    required bool autofocusFirst,
    required void Function(MediaItem) onTap,
    required void Function(MyListEntry) onLongPress,
    List<String> customListNames = const [],
  }) {
    final statuses = presentLibraryStatuses(entries);
    var customLists = <String>[...customListNames];
    if (!isMyList) {
      for (final e in entries) {
        for (final name in e.customLists) {
          if (!customLists.contains(name)) customLists.add(name);
        }
      }
      customLists = stableSorted(
        customLists,
        ((String a, String b) => a.toLowerCase().compareTo(b.toLowerCase()))
            .thenBy((name) => name),
      );
    }
    final categories = isMyList
        ? (_cats?.all() ?? const <ListCategory>[])
        : const <ListCategory>[];
    if (isMyList) _lastEntries = entries;
    final smartStore = _smart;
    final smartSnap = isMyList ? smartStore?.snapshot() : null;
    final smartCollections = <SmartCollection>[
      for (final c in smartSnap?.collections ?? const <SmartCollection>[])
        if (c.kind == null || c.kind == 'anime' || _smartFilter == c.id) c,
    ];
    final smartUnreadable = smartSnap?.unreadable ?? false;
    final smartCorrupt = !smartUnreadable && (smartSnap?.corrupt ?? false);
    final smartEvaluations = smartCollections.isEmpty
        ? const <String, SmartEvaluation<MyListEntry>>{}
        : _smartCache.evaluate(
            cacheKey:
                '${smartStore?.profileId}|${smartStore?.revision.value}|'
                '${sl.isRegistered<ViewerProfileStore>() ? sl<ViewerProfileStore>().contextRevision.value : 0}|'
                '${SmartFactsBuilder.historyRevisionKey}|'
                '${DateTime.now().millisecondsSinceEpoch ~/ Duration.millisecondsPerHour}',
            entriesIdentity: entries,
            collections: smartCollections,
            pool: entries,
          );
    final selectedSmart = _smartFilter;
    if (selectedSmart != null && smartEvaluations[selectedSmart] != null) {
      _scheduleRememberSmartOrder(
        selectedSmart,
        smartEvaluations[selectedSmart]!,
      );
    }

    // All, the statuses and the own categories, in the order the user
    // arranged them (own list); the first one is on screen until a tab is
    // picked.
    final tabIds = [
      'all',
      for (final st in statuses) 'status:${st.name}',
      for (final c in categories) 'cat:${c.id}',
      for (final c in smartCollections) 'smart:${c.id}',
    ];
    final orderedIds = isMyList
        ? orderLibraryTabs(
            tabIds,
            (id) => id,
            profileId: _cats?.profileId ?? kDefaultProfileId,
          )
        : tabIds;
    final selectedId =
        isMyList && !_pickedFilter && widget.initialStatus == null
        ? orderedIds.first
        : _selectedFilterId;
    final statusFilter = selectedId.startsWith('status:')
        ? WatchStatus.values.byName(selectedId.substring(7))
        : null;
    final categoryId = selectedId.startsWith('cat:')
        ? selectedId.substring(4)
        : null;

    // How many titles each status tab holds.
    final counts = <String, int>{
      'all': entries.length,
      for (final e in smartEvaluations.entries)
        'smart:${e.key}': e.value.matched.length,
    };
    for (final e in entries) {
      final st = e.status;
      if (st != null) {
        counts['status:${st.name}'] = (counts['status:${st.name}'] ?? 0) + 1;
      }
    }

    final smartId = selectedId.startsWith('smart:')
        ? selectedId.substring(6)
        : null;
    final smartEvaluation = smartId == null
        ? null
        : smartEvaluations[smartId];
    // A smart chip keeps the evaluator's reconcileOrder; other
    // tabs keep the library sort.
    final shown = smartEvaluation != null
        ? smartEvaluation.matched.toList()
        : sortLibrary(
            filterLibraryEntries(
              entries,
              status: statusFilter,
              customList: _customListFilter,
              inCategory: categoryId == null
                  ? null
                  : (e) =>
                        _cats?.isIn(e.item, CategoryId(categoryId)) ??
                        false,
            ),
            _sortFor(isMyList: isMyList),
            _sortDesc,
          );
    final shuffleCandidates = isMyList
        ? shown
        : shown
              .where((entry) => playableTrackerItem(entry.item) != null)
              .toList();
    _publishShown(shown);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (smartUnreadable || smartCorrupt)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
            child: Text(
              smartUnreadable
                  ? context.l10n.smartUnreadableNote
                  : context.l10n.smartCorruptNote,
              style: AppText.caption,
            ),
          ),
        _FilterChips(
          statuses: statuses,
          counts: counts,
          customLists: isMyList ? const [] : customLists,
          categories: categories,
          smartCollections: smartCollections,
          onNewSmart: isMyList && _smart != null && !smartUnreadable
              ? () => _openSmartEditor()
              : null,
          onEditSmart: (id) => _openSmartEditor(
            existing: smartCollections.where((c) => c.id == id).firstOrNull,
          ),
          selectedId: EntityId(selectedId),
          sortLabel: _sortChipLabel(isMyList: isMyList),
          // The first poster takes focus; with none, the first chip does.
          autofocusAll: shown.isEmpty,
          tabIds: (orderedIds).map(TabId.new).toList(),
          onArrange: isMyList ? () => _arrangeTabs(categories) : null,
          onSelect: _selectFilter,
          onCycleSort: () => _cycleSort(isMyList: isMyList),
          onToggleSortDir: () => _toggleSortDir(isMyList: isMyList),
          onShuffle: shuffleCandidates.isEmpty
              ? null
              : () {
                  final entry = pickRandomLibraryEntry(shuffleCandidates);
                  if (entry != null) onTap(entry.item);
                },
        ),
        Expanded(
          child: shown.isEmpty
              ? EmptyState(
                  icon: Icons.filter_list_off_rounded,
                  message: smartEvaluation == null
                      ? context.l10n.noTitlesInThisList
                      : smartEvaluation.unknownCount > 0
                      ? context.l10n.smartPreviewAllUnknown
                      : context.l10n.smartPreviewEmpty,
                  actionLabel: smartEvaluation == null
                      ? context.l10n.findSomething
                      : null,
                  onAction: smartEvaluation == null
                      ? () => Navigator.of(
                          context,
                        ).pushSearch<void>(SearchRouteArgs())
                      : null,
                )
              : _posterGrid(
                  entries: shown,
                  autofocusFirst: autofocusFirst,
                  onTap: onTap,
                  onLongPress: onLongPress,
                ),
        ),
      ],
    );
  }

  String _sortChipLabel({required bool isMyList}) {
    final by = _sortFor(isMyList: isMyList);
    return '${listSortLabel(by)} · ${listSortDirectionLabel(by, _sortDesc)}';
  }

  /// Seven posters across; going down moves a whole row, so a long list
  /// scrolls down rather than sideways.
  Widget _posterGrid({
    required List<MyListEntry> entries,
    required bool autofocusFirst,
    required void Function(MediaItem) onTap,
    required void Function(MyListEntry) onLongPress,
  }) {
    final wide = posterLayout(context) == PosterCardLayout.wide;
    final columns = wide ? _kWideColumns : _kPortraitColumns;
    final titleHeight = posterTitleInside(context, wide: wide) ? 0.0 : 28.0;
    _gridColumns = columns;
    _gridCount = entries.length;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onGridKey,
      child: LayoutBuilder(
        builder: (context, box) {
          final cellWidth =
              (box.maxWidth -
                  _kGridPadding.horizontal -
                  _kGridGap * (columns - 1)) /
              columns;
          final artHeight = wide ? cellWidth * 9 / 16 : cellWidth * 3 / 2;
          return GridView.builder(
            // Insets keep the focused poster's scale and ring inside the
            // grid instead of under the tabs.
            padding: _kGridPadding,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              childAspectRatio: cellWidth / (artHeight + titleHeight),
              crossAxisSpacing: _kGridGap,
              mainAxisSpacing: 14,
            ),
            itemCount: entries.length,
            itemBuilder: (context, i) => Focus(
              focusNode: i == 0 ? _firstPosterWrap : null,
              canRequestFocus: false,
              skipTraversal: true,
              onFocusChange: (has) => _onPosterFocus(i, entries[i], has),
              child: _posterTile(
                entries[i],
                autofocus: autofocusFirst && i == 0,
                onTap: onTap,
                onLongPress: onLongPress,
              ),
            ),
          );
        },
      ),
    );
  }

  /// Keeps the focused grid index in step with focus and points the
  /// backdrop at the focused poster. Focus moving up to the tabs keeps the
  /// last poster on the backdrop.
  void _onPosterFocus(int index, MyListEntry entry, bool has) {
    if (has) {
      _focusedIndex = index;
      _stageFocus.value = _stageItem(entry);
    } else if (_focusedIndex == index) {
      _focusedIndex = -1;
    }
  }

  /// One poster card of the grid.
  Widget _posterTile(
    MyListEntry entry, {
    required bool autofocus,
    required void Function(MediaItem) onTap,
    required void Function(MyListEntry) onLongPress,
  }) {
    return TvPosterTile(
      autofocus: autofocus,
      title: entry.item.title,
      logoItem: entry.item,
      surface: CustomPosterSurface.library,
      topLeftBadge: behindLabel(entry, context.l10n.comingSoonShort),
      topRightBadge: entry.item.sourceId == stremioSourceId
          ? const StremioLibraryBadge()
          : entry.isPrivate
          ? const PrivateTrackerBadge()
          : null,
      imageUrl: entry.item.cover,
      wideImageUrl: entry.item.banner,
      headers: entry.item.coverHeaders,
      genres: entry.item.genres,
      isAdult: entry.item.isAdult,
      scoreBadge: entry.item.score,
      progressBadge: _progressOf(entry) == null
          ? null
          : '${entry.item.type == ProviderType.manga || entry.item.type == ProviderType.novel ? 'Ch' : 'EP'} ${_progressOf(entry)}',
      onTap: () => onTap(entry.item),
      onLongPress: () => onLongPress(entry),
    );
  }
}

/// Focusable source pills beside the title: My List + each connected
/// tracker. Hidden when no trackers are connected.
class _SourceChips extends StatelessWidget {
  /// Creates the source pills for [tlState].
  const _SourceChips({required this.tlState, this.autofocus = false});

  final TrackerListState tlState;

  /// Focus the My List pill on open; only when there is no poster to take
  /// focus instead.
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    if (!sl.isRegistered<TrackerHub>() ||
        !sl.isRegistered<ContentModeCubit>()) {
      return const SizedBox.shrink();
    }
    final hub = sl<TrackerHub>();
    return AnimatedBuilder(
      animation: Listenable.merge(hub.trackers),
      builder: (context, _) {
        final connected = hub
            .connectedForMode(sl<ContentModeCubit>().state)
            .toList();
        if (connected.isEmpty) return const SizedBox.shrink();

        final cubit = context.read<TrackerListCubit>();
        // Clip.none so the horizontal scroll doesn't shave the focus scale.
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 16, 4),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: Row(
              children: [
                TvGlassPill(
                  autofocus: autofocus,
                  height: 28,
                  fontSize: 13,
                  label: context.l10n.myList,
                  selected: tlState.isMyList,
                  onTap: () {
                    cubit.selectMyList();
                    if (sl.isRegistered<MyListStore>()) {
                      unawaited(sl<MyListStore>().pullFromCloud());
                    }
                  },
                ),
                for (final t in connected) ...[
                  const SizedBox(width: 8),
                  TvGlassPill(
                    height: 28,
                    fontSize: 13,
                    label: t.displayName == 'MyAnimeList'
                        ? 'MAL'
                        : t.displayName,
                    selected: tlState.tracker == t,
                    onTap: () => cubit.selectTracker(t),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Status / custom-list / category pills plus sort, arrange and shuffle.
/// One row so D-pad focus stays a single left-right pass above the grid;
/// the status tabs show one list at a time, each with its count.
class _FilterChips extends StatelessWidget {
  /// Creates the filter row.
  const _FilterChips({
    required this.statuses,
    this.counts = const {},
    required this.customLists,
    required this.categories,
    this.smartCollections = const [],
    this.onNewSmart,
    this.onEditSmart,
    required this.selectedId,
    required this.sortLabel,
    required this.autofocusAll,
    required this.onSelect,
    required this.onCycleSort,
    required this.onToggleSortDir,
    required this.tabIds,
    this.onArrange,
    this.onShuffle,
  });

  final List<WatchStatus> statuses;

  /// How many titles each tab holds, by tab id; shown as a badge.
  final Map<String, int> counts;
  final List<String> customLists;
  final List<ListCategory> categories;
  final List<SmartCollection> smartCollections;
  final VoidCallback? onNewSmart;
  final void Function(String id)? onEditSmart;
  final EntityId selectedId;
  final String sortLabel;
  final bool autofocusAll;
  final void Function(EntityId id) onSelect;
  final VoidCallback onCycleSort;
  final VoidCallback onToggleSortDir;
  final VoidCallback? onShuffle;
  /// All, status and category tab ids, in the order they show.
  final List<TabId> tabIds;
  final VoidCallback? onArrange;

  @override
  Widget build(BuildContext context) {
    final reading =
        sl.isRegistered<ContentModeCubit>() &&
        sl<ContentModeCubit>().state.isReading;
    Widget tab(EntityId id, String label, {bool autofocus = false}) =>
        TvGlassPill(
          autofocus: autofocus,
          label: label,
          badge: counts[id],
          selected: selectedId == id,
          onTap: () => onSelect(id),
          // Held OK on a smart chip edits its rules.
          onLongPress: id.startsWith('smart:') && onEditSmart != null
              ? () => onEditSmart!(id.substring(6))
              : null,
        );
    final labels = <String, String>{
      'all': context.l10n.all,
      for (final st in statuses)
        'status:${st.name}': shortLabelFor(st, reading: reading),
      for (final c in categories) 'cat:${c.id}': c.name,
      for (final c in smartCollections) 'smart:${c.id}': c.name,
    };
    final chips = <Widget>[
      for (var i = 0; i < tabIds.length; i++) ...[
        if (i > 0) const SizedBox(width: 8),
        tab(EntityId(tabIds[i]), labels[tabIds[i]]!, autofocus: i == 0 && autofocusAll),
      ],
      for (final name in customLists) ...[
        const SizedBox(width: 8),
        tab(EntityId('list:$name'), name),
      ],
      if (onNewSmart != null) ...[
        const SizedBox(width: 8),
        TvGlassPill(
          icon: Icons.auto_awesome_rounded,
          label: context.l10n.newSmartCollection,
          onTap: onNewSmart!,
        ),
      ],
      const SizedBox(width: 16),
      TvGlassPill(
        icon: Icons.sort_rounded,
        label: sortLabel,
        onTap: onCycleSort,
        onLongPress: onToggleSortDir,
      ),
      if (onArrange != null) ...[
        const SizedBox(width: 8),
        TvGlassPill(
          icon: Icons.swap_horiz_rounded,
          label: 'Arrange tabs',
          onTap: onArrange!,
        ),
      ],
      if (onShuffle != null) ...[
        const SizedBox(width: 8),
        TvGlassPill(
          icon: Icons.shuffle_rounded,
          label: context.l10n.shuffle,
          onTap: onShuffle!,
        ),
      ],
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(_kEdge, 0, 16, 0),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: Row(children: chips),
      ),
    );
  }
}
