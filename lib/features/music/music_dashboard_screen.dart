import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/app_mode.dart';
import '../../core/di/injector.dart';
import '../../core/echo/builtin_librivox.dart';
import '../../core/echo/builtin_radio.dart';
import '../../core/echo/echo_audio_download.dart';
import '../../core/echo/echo_catalog.dart';
import '../../core/echo/echo_manager.dart';
import '../../core/echo/echo_player.dart';
import '../../core/echo/echo_track.dart';
import '../../core/echo/music_library_store.dart';
import '../../core/logging/error_reporting.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_focusable.dart';
import '../../core/ui/dock_visibility.dart';
import '../../l10n/l10n.dart';
import '../sources/echo_catalog_screen.dart';
import '../sources/echo_mini_bar.dart';
import '../sources/echo_sources_screen.dart';
import 'music_detail_screens.dart';
import 'music_shelf_controller.dart';

export 'music_detail_screens.dart';

/// EA2 dashboard Audio/Musik: a main-navigation destination beside
/// Anime / Movie-TV / Manga / Novel, not hidden inside Echo sources.
///
/// Everything shown comes from the Echo sources that already exist:
/// the source rail lists the enabled music extensions, the home
/// shelves are the selected extension's real home feed, search runs
/// through the enabled extensions, and album/artist/playlist detail
/// opens the existing catalog detail. Favourites, history, user
/// playlists and downloads read [MusicLibraryStore] (metadata only;
/// replay re-resolves through the extension). No source enabled =
/// an honest empty state with the way to add one, never fake shelves.
///
/// The home feed loads when this dashboard first becomes the visible
/// destination (phone: first tab visit mounts it; TV: [isActive]
/// flips) — opening the app alone loads no extension code.
class MusicDashboardScreen extends StatefulWidget {
  const MusicDashboardScreen({
    super.key,
    this.isActive = true,
    this.radioLoader,
    this.radioPageLoader,
    this.radioSearchLoader,
    this.radioSearchPageLoader,
    this.librivoxLoader,
    this.librivoxPageLoader,
    this.librivoxSearchLoader,
    this.librivoxSearchPageLoader,
    this.librivoxSectionsLoader,
    this.audioDownloadStore,
  });

  /// Built-in radio loader seam (tests/screenshot harness);
  /// production fetches Radio Browser directly.
  final Future<List<EchoTrack>> Function()? radioLoader;

  /// Next top-voted radio page by raw offset (tests);
  /// production fetches Radio Browser with `offset`.
  final Future<List<EchoTrack>> Function(int offset)? radioPageLoader;

  /// Built-in radio search seam (tests); production searches
  /// Radio Browser by name.
  final Future<List<EchoTrack>> Function(String query)? radioSearchLoader;

  /// Next radio search page by raw offset (tests); production
  /// searches Radio Browser with `offset`.
  final Future<List<EchoTrack>> Function(String query, int offset)?
  radioSearchPageLoader;

  /// Built-in LibriVox loader seams (tests/screenshot
  /// harness); production fetches librivox.org directly.
  final Future<List<EchoTrack>> Function()? librivoxLoader;

  /// Next LibriVox catalog page by offset (tests);
  /// production fetches the same endpoint with `offset`.
  final Future<List<EchoTrack>> Function(int offset)? librivoxPageLoader;
  final Future<List<EchoTrack>> Function(String query)? librivoxSearchLoader;

  /// Next LibriVox search page by offset (tests); production
  /// searches librivox.org with `offset`.
  final Future<List<EchoTrack>> Function(String query, int offset)?
  librivoxSearchPageLoader;
  final Future<List<EchoTrack>> Function(String bookId)? librivoxSectionsLoader;

  /// Offline audio download store seam (tests); production reads
  /// the registered singleton.
  final EchoAudioDownloadStore? audioDownloadStore;

  /// TV rail visibility; the phone dock mounts the tab on first
  /// visit, so it is active by construction there.
  final bool isActive;

  @override
  State<MusicDashboardScreen> createState() => _MusicDashboardScreenState();
}

enum _MusicFilter { all, songs, radio, albums, artists, playlists }

class _MusicDashboardScreenState extends State<MusicDashboardScreen> {
  final _searchController = TextEditingController();
  String? _selectedSourceKey;
  EchoCatalogFeed? _feed;
  var _feedLoading = false;
  var _feedFailed = false;
  var _feedUnsupported = false;
  MusicShelfController? _shelfOrNull;
  MusicShelfController get _shelf => _shelfOrNull!;
  var _filter = _MusicFilter.all;
  String? _lastRecordedKey;
  // No 18+ toggle leg: the age gate is deleted (owner
  // 2026-12-20), so flipping it must not clear shelves or
  // search results captured under the same viewer.
  ({bool guest, bool incognito, String profile})? _gateSnapshot;

  EchoManager? get _manager =>
      sl.isRegistered<EchoManager>() ? sl<EchoManager>() : null;
  MusicLibraryStore? get _store =>
      sl.isRegistered<MusicLibraryStore>() ? sl<MusicLibraryStore>() : null;
  EchoPlayer? get _player =>
      sl.isRegistered<EchoPlayer>() ? sl<EchoPlayer>() : null;
  EchoAudioDownloadStore? get _downloads =>
      widget.audioDownloadStore ??
      (sl.isRegistered<EchoAudioDownloadStore>()
          ? sl<EchoAudioDownloadStore>()
          : null);
  bool get _isTv => sl.isRegistered<AppMode>() && sl<AppMode>().isTv;

  @override
  void initState() {
    super.initState();
    _shelfOrNull = MusicShelfController(
      radioLoader: () => widget.radioLoader,
      radioPageLoader: () => widget.radioPageLoader,
      radioSearchLoader: () => widget.radioSearchLoader,
      radioSearchPageLoader: () => widget.radioSearchPageLoader,
      librivoxLoader: () => widget.librivoxLoader,
      librivoxPageLoader: () => widget.librivoxPageLoader,
      librivoxSearchLoader: () => widget.librivoxSearchLoader,
      librivoxSearchPageLoader: () => widget.librivoxSearchPageLoader,
      manager: () => _manager,
      store: () => _store,
    );
    _manager?.addListener(_onManagerChanged);
    _player?.addListener(_onPlayerChanged);
    _downloads?.addListener(_onDownloadsChanged);
    unawaited(_downloads?.load() ?? Future<void>.value());
    _gateSnapshot = _snapshot();
    if (widget.isActive) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _ensureFeed();
        unawaited(_shelf.loadRadio());
        unawaited(_shelf.loadLibrivox());
      });
    }
  }

  @override
  void didUpdateWidget(MusicDashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) {
      _ensureFeed();
      unawaited(_shelf.loadRadio());
      unawaited(_shelf.loadLibrivox());
    }
  }

  @override
  void dispose() {
    _manager?.removeListener(_onManagerChanged);
    _player?.removeListener(_onPlayerChanged);
    _downloads?.removeListener(_onDownloadsChanged);
    _shelf.dispose();
    _searchController.dispose();
    super.dispose();
  }

  ({bool guest, bool incognito, String profile})? _snapshot() {
    final manager = _manager;
    if (manager == null) return null;
    return (
      guest: manager.isGuest,
      incognito: manager.incognito,
      profile: manager.currentProfileId,
    );
  }

  /// Gate/profile changed under the dashboard: shelves and search
  /// results captured under the old context are cleared, never
  /// surfaced under the new one (same rule as the catalog screen).
  void _onManagerChanged() {
    final next = _snapshot();
    if (next == _gateSnapshot) return;
    _gateSnapshot = next;
    if (!mounted) return;
    setState(() {
      _feed = null;
      _feedFailed = false;
      _feedUnsupported = false;
      _selectedSourceKey = null;
    });
    _shelf.clearSearch();
    if (widget.isActive) _ensureFeed();
  }

  /// Any Echo playback (dashboard, catalog detail, mini-bar) lands
  /// in history / continue-listening. Incognito never records.
  void _onDownloadsChanged() {
    if (mounted) setState(() {});
  }

  /// Downloads a LibriVox book's chapters (or one chapter track)
  /// for offline listening. Chapters already on disk are skipped;
  /// a failure is reported honestly with how many landed.
  Future<void> _downloadTrack(EchoTrack track) async {
    final store = _downloads;
    final l10n = context.l10n;
    if (store == null) return;
    var chapters = [track];
    if (track.id.startsWith('book:')) {
      final bookId = builtinLibrivoxBookId(track);
      if (bookId == null) return;
      try {
        final sections =
            await (widget.librivoxSectionsLoader ??
                fetchBuiltinLibrivoxSections)(bookId);
        if (sections.isNotEmpty) chapters = sections;
      } catch (_) {
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l10n.echoRequestFailed)));
        return;
      }
    }
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('${l10n.download}: ${track.title}')));
    var done = 0;
    var failed = false;
    for (final chapter in chapters) {
      try {
        await store.downloadTrack(chapter);
        done++;
      } catch (_) {
        failed = true;
        break;
      }
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          failed
              ? '${l10n.echoRequestFailed} ($done/${chapters.length})'
              : '${l10n.downloads}: ${track.title} ($done)',
        ),
      ),
    );
  }

  void _onPlayerChanged() {
    final track = _player?.current;
    final manager = _manager;
    final store = _store;
    if (track == null || manager == null || store == null) return;
    final key = '${track.extensionKey}:${track.id}';
    if (key == _lastRecordedKey) return;
    _lastRecordedKey = key;
    unawaited(store.recordHistory(track, incognito: manager.incognito));
  }

  void _ensureFeed() {
    final manager = _manager;
    if (manager == null || !manager.catalogAvailable) return;
    final sources = manager.catalogExtensions;
    if (sources.isEmpty) return;
    final selected = _selectedSourceKey;
    final key =
        selected != null &&
            sources.any((s) => s.repo.artifactKey(s.extension) == selected)
        ? selected
        : sources.first.repo.artifactKey(sources.first.extension);
    if (_feed?.extensionKey == key || _feedLoading) return;
    unawaited(_loadFeed(key));
  }

  Future<void> _loadFeed(String key) async {
    final manager = _manager;
    if (manager == null) return;
    setState(() {
      _selectedSourceKey = key;
      _feedLoading = true;
      _feedFailed = false;
      _feedUnsupported = false;
    });
    try {
      final feed = await manager.homeFeed(key);
      if (!mounted || _selectedSourceKey != key) return;
      setState(() {
        _feedLoading = false;
        _feedUnsupported = feed == null;
        _feed = feed;
      });
    } catch (_) {
      if (!mounted || _selectedSourceKey != key) return;
      setState(() {
        _feedLoading = false;
        _feedFailed = true;
      });
    }
  }

  Widget _radioSection(BuildContext context) {
    final l10n = context.l10n;
    final visible = filterBuiltinRadioStations(
      _shelf.radioStations,
      _searchController.text,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(context, l10n.echoRadio),
        const SizedBox(height: 8),
        if (_shelf.radioLoading && _shelf.radioStations.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_shelf.radioFailed && _shelf.radioStations.isEmpty)
          Row(
            children: [
              Expanded(
                child: Text(l10n.echoRequestFailed, style: AppText.caption),
              ),
              TextButton(
                onPressed: () => unawaited(_shelf.loadRadio(force: true)),
                child: Text(l10n.retry),
              ),
            ],
          )
        else if (visible.isEmpty)
          Text(l10n.echoNoTracks, style: AppText.caption)
        else ...[
          for (var i = 0; i < visible.length; i++)
            _trackRow(context, visible[i], queue: visible, index: i),
          if (_shelf.radioHasMore && _searchController.text.trim().isEmpty)
            Row(
              children: [
                if (_shelf.radioMoreFailed)
                  Expanded(
                    child: Text(l10n.echoRequestFailed, style: AppText.caption),
                  )
                else
                  const Spacer(),
                TextButton(
                  onPressed: _shelf.radioLoadingMore
                      ? null
                      : () => unawaited(_shelf.loadMoreRadio()),
                  child: _shelf.radioLoadingMore
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(
                          _shelf.radioMoreFailed
                              ? l10n.retry
                              : l10n.watchSeeMore,
                        ),
                ),
              ],
            ),
        ],
      ],
    );
  }

  Widget _librivoxSection(BuildContext context) {
    final l10n = context.l10n;
    final visible = filterBuiltinLibrivoxBooks(
      _shelf.librivoxBooks,
      _searchController.text,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(context, 'LibriVox'),
        const SizedBox(height: 8),
        if (_shelf.librivoxLoading && _shelf.librivoxBooks.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_shelf.librivoxFailed && _shelf.librivoxBooks.isEmpty)
          Row(
            children: [
              Expanded(
                child: Text(l10n.echoRequestFailed, style: AppText.caption),
              ),
              TextButton(
                onPressed: () => unawaited(_shelf.loadLibrivox(force: true)),
                child: Text(l10n.retry),
              ),
            ],
          )
        else if (visible.isEmpty)
          Text(l10n.echoNoTracks, style: AppText.caption)
        else ...[
          for (var i = 0; i < visible.length; i++)
            _trackRow(context, visible[i], queue: visible, index: i),
          if (_shelf.librivoxHasMore && _searchController.text.trim().isEmpty)
            Row(
              children: [
                if (_shelf.librivoxMoreFailed)
                  Expanded(
                    child: Text(l10n.echoRequestFailed, style: AppText.caption),
                  )
                else
                  const Spacer(),
                TextButton(
                  onPressed: _shelf.librivoxLoadingMore
                      ? null
                      : () => unawaited(_shelf.loadMoreLibrivox()),
                  child: _shelf.librivoxLoadingMore
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(
                          _shelf.librivoxMoreFailed
                              ? l10n.retry
                              : l10n.watchSeeMore,
                        ),
                ),
              ],
            ),
        ],
      ],
    );
  }

  Future<void> _play(List<EchoTrack> tracks, int index) async {
    // A LibriVox book queues its whole chapter list, so
    // next/previous walk chapters instead of stopping after
    // chapter one. If the chapter fetch fails, the book
    // track itself still plays (first chapter inline, or
    // resolved by the manager) instead of a dead tap.
    if (index >= 0 &&
        index < tracks.length &&
        isBuiltinLibrivoxTrack(tracks[index]) &&
        tracks[index].id.startsWith('book:')) {
      final bookId = builtinLibrivoxBookId(tracks[index]);
      if (bookId != null) {
        try {
          final sections =
              await (widget.librivoxSectionsLoader ??
                  fetchBuiltinLibrivoxSections)(bookId);
          if (sections.isNotEmpty) {
            tracks = sections;
            index = 0;
          }
        } catch (e) {
          ErrorReporting.warning(
            'swallowed ${e.runtimeType}',
            context: 'music',
          );
        }
      }
    }
    if (!mounted) return;
    if (!mounted) return;
    // A radio station played from a filtered shelf or search
    // result still queues the whole station shelf, so next/
    // previous can switch stations instead of stopping at
    // the end of a one-item filtered queue.
    if (index >= 0 &&
        index < tracks.length &&
        isBuiltinRadioTrack(tracks[index]) &&
        _shelf.radioStations.length > tracks.length) {
      final at = _shelf.radioStations.indexWhere(
        (s) => s.id == tracks[index].id,
      );
      if (at >= 0) {
        tracks = _shelf.radioStations;
        index = at;
      }
    }
    final store = _store;
    if (store != null) {
      for (final track in tracks) {
        store.rememberSessionTrack(track);
      }
    }
    await playEchoTracks(context, tracks, index);
  }

  /// Plays a saved ref: session payload first, otherwise a fresh
  /// search through the owning extension matched on key + id.
  Future<EchoTrack?> _resolveRef(MusicTrackRef ref) async {
    final store = _store;
    final session = store?.sessionTrack(ref);
    if (session != null) return session;
    final manager = _manager;
    if (manager == null) return null;
    final query = ref.artistLine.isEmpty
        ? ref.title
        : '${ref.title} ${ref.artistLine}';
    final results = await manager.search(query);
    for (final track in results) {
      store?.rememberSessionTrack(track);
      if (track.extensionKey == ref.extensionKey && track.id == ref.id) {
        return track;
      }
    }
    for (final track in results) {
      if (track.extensionKey == ref.extensionKey &&
          track.title.toLowerCase() == ref.title.toLowerCase()) {
        return track;
      }
    }
    return null;
  }

  Future<void> _playRef(MusicTrackRef ref) async {
    final track = await _resolveRef(ref);
    if (!mounted) return;
    if (track == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.echoRequestFailed)));
      return;
    }
    await _play([track], 0);
  }

  /// Saved refs (continue / favourites / history) are the
  /// user's own library: no age gate hides them (owner
  /// deleted the age gate 20 Dec), exactly as playlist
  /// entries already behaved. Explicit or adult-signalled
  /// titles the user saved stay visible.
  List<MusicTrackRef> _visibleRefs(List<MusicTrackRef> refs) => refs;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final manager = _manager;
    final store = _store;
    final player = _player;
    final listenables = <Listenable>[_shelf, ?manager, ?store, ?player];
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListenableBuilder(
                listenable: Listenable.merge(listenables),
                builder: (context, _) => ListView(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    16,
                    20,
                    _isTv ? 40 : kDockClearance + 72,
                  ),
                  children: [
                    Text(l10n.music, style: AppText.largeTitle),
                    const SizedBox(height: 14),
                    _searchBar(context),
                    const SizedBox(height: 12),
                    _filterChips(context),
                    if (_shelf.searched || _shelf.searching) ...[
                      const SizedBox(height: 18),
                      _searchSection(context),
                    ],
                    if (_player?.current != null ||
                        (_store?.history.isNotEmpty ?? false)) ...[
                      const SizedBox(height: 22),
                      _continueSection(context),
                    ],
                    if (_filter == _MusicFilter.all ||
                        _filter == _MusicFilter.songs ||
                        _filter == _MusicFilter.radio) ...[
                      const SizedBox(height: 22),
                      _radioSection(context),
                    ],
                    if (_filter == _MusicFilter.all ||
                        _filter == _MusicFilter.songs) ...[
                      const SizedBox(height: 22),
                      _librivoxSection(context),
                    ],
                    const SizedBox(height: 22),
                    _sourcesSection(context),
                    if (_store?.favorites.isNotEmpty ?? false) ...[
                      const SizedBox(height: 22),
                      _favoritesSection(context),
                    ],
                    if (_store?.playlists.isNotEmpty ?? false) ...[
                      const SizedBox(height: 22),
                      _playlistsSection(context),
                    ],
                    if (_store?.history.isNotEmpty ?? false) ...[
                      const SizedBox(height: 22),
                      _historySection(context),
                    ],
                    const SizedBox(height: 22),
                    _downloadsSection(context),
                  ],
                ),
              ),
            ),
            const EchoMiniBar(),
            if (!_isTv) const SizedBox(height: kDockClearance - 24),
          ],
        ),
      ),
    );
  }

  Widget _searchBar(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _searchController,
            textInputAction: TextInputAction.search,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) =>
                unawaited(_shelf.search(_searchController.text)),
            decoration: InputDecoration(
              hintText: l10n.musicSearchHint,
              prefixIcon: const Icon(Icons.search_rounded),
              filled: true,
              fillColor: AppColors.surface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        FilledButton(
          onPressed: _shelf.searching
              ? null
              : () => unawaited(_shelf.search(_searchController.text)),
          child: Text(_shelf.searching ? '…' : l10n.search),
        ),
      ],
    );
  }

  Widget _filterChips(BuildContext context) {
    final l10n = context.l10n;
    final chips = <(_MusicFilter, String)>[
      (_MusicFilter.all, l10n.musicAll),
      (_MusicFilter.songs, l10n.musicSongs),
      (_MusicFilter.radio, l10n.echoRadio),
      (_MusicFilter.albums, l10n.echoKindAlbum),
      (_MusicFilter.artists, l10n.echoKindArtist),
      (_MusicFilter.playlists, l10n.echoKindPlaylist),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (filter, label) in chips) ...[
            ChoiceChip(
              label: Text(label),
              selected: _filter == filter,
              onSelected: (_) => setState(() => _filter = filter),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String title, {Widget? trailing}) {
    return Row(
      children: [
        Expanded(child: Text(title, style: AppText.headline)),
        ?trailing,
      ],
    );
  }

  Widget _searchSection(BuildContext context) {
    final l10n = context.l10n;
    if (_shelf.searching) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final results = _shelf.searchResults;
    final query = _searchController.text.trim().toLowerCase();
    final albums = <String, List<EchoTrack>>{};
    final artists = <String, List<EchoTrack>>{};
    for (final track in results) {
      final album = track.album;
      if (album != null && album.isNotEmpty) {
        albums.putIfAbsent(album, () => []).add(track);
      }
      for (final artist in track.artists) {
        artists.putIfAbsent(artist, () => []).add(track);
      }
    }
    final userPlaylists = [
      for (final playlist in _store?.playlists ?? const <MusicPlaylist>[])
        if (query.isEmpty || playlist.name.toLowerCase().contains(query))
          playlist,
    ];
    final catalogPlaylists = [
      for (final shelf in _feed?.shelves ?? const <EchoCatalogShelf>[])
        for (final entity in shelf.entities)
          if (entity.kind == EchoCatalogKind.playlist &&
              (query.isEmpty || entity.title.toLowerCase().contains(query)))
            entity,
    ];
    final showSongs =
        _filter == _MusicFilter.all ||
        _filter == _MusicFilter.songs ||
        _filter == _MusicFilter.radio;
    final showAlbums =
        _filter == _MusicFilter.all || _filter == _MusicFilter.albums;
    final showArtists =
        _filter == _MusicFilter.all || _filter == _MusicFilter.artists;
    final showPlaylists =
        _filter == _MusicFilter.all || _filter == _MusicFilter.playlists;
    final empty =
        (!showSongs || results.isEmpty) &&
        (!showAlbums || albums.isEmpty) &&
        (!showArtists || artists.isEmpty) &&
        (!showPlaylists || (userPlaylists.isEmpty && catalogPlaylists.isEmpty));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(context, l10n.search),
        const SizedBox(height: 8),
        if (empty)
          Text(
            _shelf.searchFailed ? l10n.echoRequestFailed : l10n.echoNoTracks,
            style: AppText.caption,
          ),
        if (showSongs)
          for (var i = 0; i < results.length; i++)
            _trackRow(context, results[i], queue: results, index: i),
        if (showSongs && _shelf.searchRadioHasMore)
          Row(
            children: [
              if (_shelf.searchRadioMoreFailed)
                Expanded(
                  child: Text(l10n.echoRequestFailed, style: AppText.caption),
                )
              else
                const Spacer(),
              TextButton(
                onPressed: _shelf.searchRadioLoadingMore
                    ? null
                    : () => unawaited(_shelf.loadMoreSearchRadio()),
                child: _shelf.searchRadioLoadingMore
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        _shelf.searchRadioMoreFailed
                            ? l10n.retry
                            : l10n.watchSeeMore,
                      ),
              ),
            ],
          ),
        if (showSongs && _shelf.searchLibrivoxHasMore)
          Row(
            children: [
              if (_shelf.searchLibrivoxMoreFailed)
                Expanded(
                  child: Text(l10n.echoRequestFailed, style: AppText.caption),
                )
              else
                const Spacer(),
              TextButton(
                onPressed: _shelf.searchLibrivoxLoadingMore
                    ? null
                    : () => unawaited(_shelf.loadMoreSearchLibrivox()),
                child: _shelf.searchLibrivoxLoadingMore
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        _shelf.searchLibrivoxMoreFailed
                            ? 'LibriVox · ${l10n.retry}'
                            : 'LibriVox · ${l10n.watchSeeMore}',
                      ),
              ),
            ],
          ),
        if (showAlbums)
          for (final entry in albums.entries)
            _groupRow(
              context,
              icon: Icons.album_outlined,
              title: entry.key,
              subtitle:
                  '${l10n.echoKindAlbum} · ${entry.value.first.artistLine}',
              coverUrl: entry.value.first.coverUrl,
              onTap: () => _openGroup(entry.key, entry.value),
            ),
        if (showArtists)
          for (final entry in artists.entries)
            _groupRow(
              context,
              icon: Icons.person_outline_rounded,
              title: entry.key,
              subtitle: l10n.echoKindArtist,
              coverUrl: entry.value.first.coverUrl,
              onTap: () => _openGroup(entry.key, entry.value),
            ),
        if (showPlaylists) ...[
          for (final playlist in userPlaylists)
            _groupRow(
              context,
              icon: Icons.queue_music_rounded,
              title: playlist.name,
              subtitle: '${l10n.echoKindPlaylist} · ${playlist.tracks.length}',
              coverUrl: playlist.tracks.firstOrNull?.coverUrl,
              onTap: () => _openPlaylist(playlist),
            ),
          for (final entity in catalogPlaylists)
            _groupRow(
              context,
              icon: Icons.queue_music_rounded,
              title: entity.title,
              subtitle: l10n.echoKindPlaylist,
              coverUrl: entity.coverUrl,
              onTap: () => _openEntity(entity),
            ),
        ],
      ],
    );
  }

  Widget _continueSection(BuildContext context) {
    final l10n = context.l10n;
    final player = _player;
    final history = _visibleRefs(_store?.history ?? const []);
    final current = player?.current;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(context, l10n.musicContinueListening),
        const SizedBox(height: 8),
        if (current != null)
          _groupRow(
            context,
            icon: player!.isPlaying
                ? Icons.pause_circle_filled_rounded
                : Icons.play_circle_filled_rounded,
            title: current.title,
            subtitle: current.artistLine,
            coverUrl: current.coverUrl,
            onTap: () => unawaited(player.toggle()),
          )
        else if (history.isNotEmpty)
          _refRow(context, history.first)
        else
          Text(l10n.musicEmptyHistory, style: AppText.caption),
      ],
    );
  }

  Widget _sourcesSection(BuildContext context) {
    final l10n = context.l10n;
    final manager = _manager;
    final sources = manager?.catalogExtensions ?? const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(
          context,
          l10n.echoMusicExtensions,
          trailing: TextButton.icon(
            onPressed: () => unawaited(
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const EchoSourcesScreen(),
                ),
              ),
            ),
            icon: const Icon(Icons.extension_rounded, size: 18),
            label: Text(l10n.musicManageSources),
          ),
        ),
        const SizedBox(height: 8),
        if (manager == null || !manager.catalogAvailable)
          Text(l10n.echoCatalogUnavailable, style: AppText.caption)
        else if (sources.isEmpty) ...[
          Text(l10n.musicNoSource, style: AppText.caption),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: () => unawaited(
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const EchoSourcesScreen(),
                ),
              ),
            ),
            icon: const Icon(Icons.add_rounded),
            label: Text(l10n.musicManageSources),
          ),
        ] else ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final source in sources) ...[
                  ChoiceChip(
                    label: Text(source.extension.name),
                    selected:
                        _selectedSourceKey ==
                        source.repo.artifactKey(source.extension),
                    onSelected: (_) => unawaited(
                      _loadFeed(source.repo.artifactKey(source.extension)),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (_feedLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_feedFailed)
            Text(l10n.echoRequestFailed, style: AppText.caption)
          else if (_feedUnsupported || _feed == null || _feed!.isEmpty)
            Text(l10n.echoCatalogEmpty, style: AppText.caption)
          else
            for (final shelf in _feed!.shelves) ...[
              Text(shelf.title, style: AppText.sectionTitle),
              if (shelf.subtitle != null)
                Text(shelf.subtitle ?? '', style: AppText.caption),
              const SizedBox(height: 10),
              SizedBox(
                height: 176,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: shelf.entities.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 14),
                  itemBuilder: (context, index) =>
                      _entityTile(context, shelf, shelf.entities[index]),
                ),
              ),
              const SizedBox(height: 18),
            ],
        ],
      ],
    );
  }

  Widget _favoritesSection(BuildContext context) {
    final l10n = context.l10n;
    final favorites = _visibleRefs(_store?.favorites ?? const []);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(context, l10n.musicFavorites),
        const SizedBox(height: 8),
        if (favorites.isEmpty)
          Text(l10n.musicEmptyFavorites, style: AppText.caption)
        else
          SizedBox(
            height: 176,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: favorites.length,
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (context, index) =>
                  _refTile(context, favorites[index]),
            ),
          ),
      ],
    );
  }

  Widget _playlistsSection(BuildContext context) {
    final l10n = context.l10n;
    final playlists = _store?.playlists ?? const <MusicPlaylist>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(
          context,
          l10n.musicPlaylists,
          trailing: TextButton.icon(
            onPressed: () => unawaited(_createPlaylist(context)),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: Text(l10n.musicCreatePlaylist),
          ),
        ),
        const SizedBox(height: 8),
        if (playlists.isEmpty)
          Text(l10n.musicEmptyPlaylists, style: AppText.caption)
        else
          for (final playlist in playlists)
            _groupRow(
              context,
              icon: Icons.queue_music_rounded,
              title: playlist.name,
              subtitle: '${playlist.tracks.length}',
              coverUrl: playlist.tracks.firstOrNull?.coverUrl,
              onTap: () => _openPlaylist(playlist),
            ),
      ],
    );
  }

  Widget _historySection(BuildContext context) {
    final l10n = context.l10n;
    final history = _visibleRefs(_store?.history ?? const []);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(
          context,
          l10n.history,
          trailing: history.isEmpty
              ? null
              : TextButton(
                  onPressed: () => unawaited(_store?.clearHistory()),
                  child: Text(l10n.musicClearHistory),
                ),
        ),
        const SizedBox(height: 8),
        if (history.isEmpty)
          Text(l10n.musicEmptyHistory, style: AppText.caption)
        else
          for (final ref in history.take(10)) _refRow(context, ref),
      ],
    );
  }

  Widget _downloadsSection(BuildContext context) {
    final l10n = context.l10n;
    final store = _downloads;
    final records = store?.records ?? const <EchoAudioDownload>[];
    final dirPath = store?.dirPath;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(context, l10n.downloads),
        const SizedBox(height: 8),
        if (records.isEmpty || dirPath == null)
          Text(l10n.musicDownloadsNote, style: AppText.caption)
        else
          for (var i = 0; i < records.length; i++)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: AppColors.surface2,
                child: Icon(
                  Icons.download_done_rounded,
                  color: AppColors.textPrimary,
                ),
              ),
              title: Text(
                records[i].title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                [
                  if (records[i].artistLine.isNotEmpty) records[i].artistLine,
                  if (records[i].album != null) records[i].album!,
                  '${(records[i].bytes / 1048576).toStringAsFixed(1)} MB',
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: IconButton(
                tooltip: l10n.delete,
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: () => unawaited(store!.delete(records[i])),
              ),
              onTap: () => unawaited(
                _play([for (final r in records) r.toTrack(dirPath)], i),
              ),
            ),
      ],
    );
  }

  Future<void> _createPlaylist(BuildContext context) async {
    final l10n = context.l10n;
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.musicCreatePlaylist),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(hintText: l10n.musicPlaylistName),
          onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: Text(l10n.musicCreatePlaylist),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.trim().isEmpty) return;
    await _store?.createPlaylist(name);
  }

  void _openGroup(String title, List<EchoTrack> tracks) {
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => MusicGroupDetailScreen(
            title: title,
            tracks: tracks,
            onPlay: _play,
          ),
        ),
      ),
    );
  }

  void _openPlaylist(MusicPlaylist playlist) {
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => MusicPlaylistDetailScreen(
            playlistId: playlist.id,
            resolveRef: _resolveRef,
            onPlay: _play,
          ),
        ),
      ),
    );
  }

  void _openEntity(EchoCatalogEntity entity) {
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => EchoCatalogDetailScreen(entity: entity),
        ),
      ),
    );
  }

  Widget _entityTile(
    BuildContext context,
    EchoCatalogShelf shelf,
    EchoCatalogEntity entity,
  ) {
    final shelfTracks = [
      for (final e in shelf.entities)
        if (e.track != null) e.track!,
    ];
    return _tile(
      context,
      title: entity.title,
      subtitle: entity.artistLine.isEmpty
          ? _kindLabel(context, entity.kind)
          : entity.artistLine,
      coverUrl: entity.coverUrl,
      onTap: () {
        if (entity.kind == EchoCatalogKind.track && entity.track != null) {
          final index = shelfTracks.indexWhere((t) => t.id == entity.track!.id);
          unawaited(
            _play(
              shelfTracks.isEmpty ? [entity.track!] : shelfTracks,
              index < 0 ? 0 : index,
            ),
          );
        } else {
          _openEntity(entity);
        }
      },
    );
  }

  Widget _refTile(BuildContext context, MusicTrackRef ref) {
    return _tile(
      context,
      title: ref.title,
      subtitle: ref.artistLine,
      coverUrl: ref.coverUrl,
      onTap: () => unawaited(_playRef(ref)),
    );
  }

  Widget _tile(
    BuildContext context, {
    required String title,
    required String subtitle,
    required String? coverUrl,
    required VoidCallback onTap,
  }) {
    final child = SizedBox(
      width: 128,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cover(coverUrl, 128),
          const SizedBox(height: 8),
          Text(
            title,
            style: AppText.body,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            subtitle,
            style: AppText.caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
    if (_isTv) {
      return TvFocusable(
        waitForKeyUp: true,
        borderRadius: 16,
        semanticLabel: title,
        onTap: onTap,
        child: child,
      );
    }
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: child,
    );
  }

  Widget _cover(String? url, double size) {
    final placeholder = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.surface2,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Icon(
        Icons.library_music_outlined,
        color: AppColors.textTertiary,
        size: size * 0.4,
      ),
    );
    if (url == null || url.isEmpty) return placeholder;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Image.network(
        url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => placeholder,
      ),
    );
  }

  Widget _trackRow(
    BuildContext context,
    EchoTrack track, {
    required List<EchoTrack> queue,
    required int index,
  }) {
    final store = _store;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: _cover(track.coverUrl, 48),
      title: Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [
          if (track.artistLine.isNotEmpty) track.artistLine,
          if (track.album != null && track.album!.isNotEmpty) track.album!,
          if (track.artistLine.isEmpty &&
              (track.album == null || track.album!.isEmpty))
            isBuiltinRadioTrack(track)
                ? context.l10n.echoRadio
                : context.l10n.musicSongs,
        ].join(' · '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Visible play affordance: radio rows previously offered
          // only favourite/menu, so playback hid behind a row tap
          // the owner could not see (27 Dec log: Radio tanpa play).
          IconButton(
            tooltip: context.l10n.play,
            icon: const Icon(Icons.play_circle_filled_rounded),
            color: AppColors.accent,
            onPressed: () => unawaited(_play(queue, index)),
          ),
          IconButton(
            tooltip: context.l10n.musicFavorites,
            icon: Icon(
              store != null && store.isFavorite(track)
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              color: store != null && store.isFavorite(track)
                  ? AppColors.accent
                  : null,
            ),
            onPressed: store == null
                ? null
                : () => unawaited(store.toggleFavorite(track)),
          ),
          _trackMenu(context, track),
        ],
      ),
      onTap: () => unawaited(_play(queue, index)),
    );
  }

  Widget _refRow(BuildContext context, MusicTrackRef ref) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: _cover(ref.coverUrl, 48),
      title: Text(ref.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [
          if (ref.artistLine.isNotEmpty) ref.artistLine,
          if (ref.album != null) ref.album!,
        ].join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: IconButton(
        tooltip: context.l10n.musicFavorites,
        icon: Icon(
          _store != null && _store!.isFavoriteRef(ref)
              ? Icons.favorite_rounded
              : Icons.favorite_border_rounded,
          color: _store != null && _store!.isFavoriteRef(ref)
              ? AppColors.accent
              : null,
        ),
        onPressed: () async {
          final store = _store;
          if (store == null) return;
          if (store.isFavoriteRef(ref)) {
            await store.removeFavorite(ref);
          } else {
            final track = await _resolveRef(ref);
            if (track != null) await store.toggleFavorite(track);
          }
        },
      ),
      onTap: () => unawaited(_playRef(ref)),
    );
  }

  Widget _groupRow(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required String? coverUrl,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: coverUrl != null && coverUrl.isNotEmpty
          ? _cover(coverUrl, 48)
          : CircleAvatar(
              backgroundColor: AppColors.surface2,
              child: Icon(icon, color: AppColors.textPrimary),
            ),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    );
  }

  Widget _trackMenu(BuildContext context, EchoTrack track) {
    final l10n = context.l10n;
    // Only LibriVox chapters are plain MP3 files that can be
    // downloaded for offline listening; live radio and extension
    // streams stay honestly unavailable.
    final downloadable = isBuiltinLibrivoxTrack(track) && _downloads != null;
    return PopupMenuButton<String>(
      onSelected: (value) async {
        if (value == 'download') {
          if (downloadable) {
            await _downloadTrack(track);
          } else {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(l10n.musicDownloadsNote)));
          }
          return;
        }
        if (value.startsWith('playlist:')) {
          await _store?.addToPlaylist(value.substring(9), track);
        }
      },
      itemBuilder: (context) => [
        for (final playlist in _store?.playlists ?? const <MusicPlaylist>[])
          PopupMenuItem(
            value: 'playlist:${playlist.id}',
            child: Text('${l10n.musicAddToPlaylist}: ${playlist.name}'),
          ),
        PopupMenuItem(
          value: 'download',
          child: Text(
            downloadable ? l10n.download : l10n.musicDownloadUnavailable,
          ),
        ),
      ],
    );
  }

  String _kindLabel(BuildContext context, EchoCatalogKind kind) {
    final l10n = context.l10n;
    return switch (kind) {
      EchoCatalogKind.track => l10n.echoKindTrack,
      EchoCatalogKind.album => l10n.echoKindAlbum,
      EchoCatalogKind.artist => l10n.echoKindArtist,
      EchoCatalogKind.playlist => l10n.echoKindPlaylist,
      EchoCatalogKind.radio => l10n.echoRadio,
    };
  }
}
