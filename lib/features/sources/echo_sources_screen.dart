import 'package:flutter/material.dart';

import '../../core/app_mode.dart';
import '../../core/repository/repo_lifecycle.dart';
import '../../core/dexgate/dex_trust.dart';
import '../../core/di/injector.dart';
import '../../core/echo/echo_index.dart';
import '../../core/echo/echo_lyrics.dart';
import '../../core/echo/echo_manager.dart';
import '../../core/echo/echo_player.dart';
import '../../core/echo/echo_radio.dart';
import '../../core/echo/echo_track.dart';
import '../../core/echo/echo_library.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/profile_sources.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_alert_dialog.dart';
import '../../core/tv/tv_list_focusable.dart';
import '../../core/tv/tv_text_field.dart';
import '../../core/ui/adaptive_layout.dart';
import '../../l10n/l10n.dart';
import '../tts/system_tts.dart';
import 'dex_trust_dialog.dart';
import 'echo_catalog_screen.dart';
import 'echo_player_screen.dart';
import 'locked_sources_banner.dart';
import 'suggested_repo_section.dart';
import 'suggested_repos.dart';

/// Echo music extensions (ronde 59): add an index by URL — or
/// one tap on the suggested index, same add path — then switch
/// individual music extensions on. Adding enables nothing and
/// downloads no APK; enabling installs through the DEX trust
/// gate. Only music extensions are offered; lyrics, tracker,
/// misc and non-music entries are filtered out and counted.
/// No login is performed: extensions that need an account to
/// play will fail honestly instead of receiving credentials.
/// Search and playback live here as a minimal surface; Echo
/// is not a Streaming/Manga/Novel mode.
class EchoSourcesScreen extends StatefulWidget {
  const EchoSourcesScreen({super.key});

  @override
  State<EchoSourcesScreen> createState() => _EchoSourcesScreenState();
}

class _EchoSourcesScreenState extends State<EchoSourcesScreen> {
  final _url = TextEditingController();
  final _trackQuery = TextEditingController();
  var _busy = false;
  var _searching = false;
  var _searchGeneration = 0;
  List<EchoTrack> _tracks = const [];
  EchoLyrics? _lyrics;
  String? _lyricsTrackKey;
  var _lyricsLoading = false;
  var _lyricsShown = false;
  FocusNode? _tvUrlFocus;

  // Render caps (R76 review MEDIUM-7): the library can hold
  // 500 favorites, 100 playlists x 500 tracks and 200 history
  // rows; building every row eagerly in one Column janks the
  // screen. Sections render one page and grow on demand.
  static const int _renderPage = 50;
  var _searchLimit = _renderPage;
  var _favoritesLimit = _renderPage;
  var _historyLimit = _renderPage;
  var _playlistsLimit = 20;
  final Map<String, int> _playlistLimits = {};

  // Aggregate library render budget (fix2 MEDIUM-7): per-
  // section pages alone still multiplied out (20 playlists
  // x 50 tracks + 50 favorites + 50 history built eagerly
  // in one Column, rebuilt on every position tick). The
  // whole library section now builds at most this many
  // track rows until a see-more tap grows the budget.
  static const int _libraryBudgetPage = 120;
  var _libraryBudget = _libraryBudgetPage;

  // Which profile the persisted queue was last restored for,
  // so a profile switch (or incognito ending) restores that
  // profile's queue instead of only restoring once at open.
  String? _restoredForProfile;
  bool? _restoredIdentityLoaded;
  var _restoreScheduled = false;

  // Search-result context: all results clear when the
  // profile changes instead of lingering under the new
  // context (fix2 MEDIUM-5). Explicit results are not
  // purged — no age gate (owner 2026-12-20).
  String? _searchProfile;

  // Mini-bar slider drag value (ronde 79): one seek on
  // release, never a stream of backend seeks while dragging.
  // Keyed to the queue entry occurrence it started on —
  // a duplicate entry shares the track identity, not the
  // occurrence — and cleared outright when that entry or
  // seekability goes away, so no stale value resurfaces.
  double? _miniDragValue;
  int? _miniDragEntryId;
  // A drag invalidated by a track/state change stays dead
  // until release: it must not seek the replacing track.
  bool _miniDragInvalidated = false;

  // Double-tap guard for opening the full player (LOW):
  // the mini-bar title and its open button both push the
  // route, and a fast double tap must not stack two
  // player screens.
  var _playerRouteOpen = false;

  void _clearContextState() {
    if (!mounted) return;
    // Invalidate any in-flight search: its result was
    // captured under the old context and must not land
    // over the cleared state (R78 review).
    _searchGeneration++;
    setState(() {
      _tracks = const [];
      _searching = false;
      _searchLimit = _renderPage;
      _lyrics = null;
      _lyricsTrackKey = null;
      _lyricsShown = false;
      _lyricsLoading = false;
    });
  }

  bool get _isTv => sl.isRegistered<AppMode>() && sl<AppMode>().isTv;
  EchoManager get _manager => sl<EchoManager>();
  EchoPlayer get _player => sl<EchoPlayer>();
  EchoLibraryStore get _library => sl<EchoLibraryStore>();

  /// Search/queue rendering: explicit and adult-signal
  /// tracks show like any other — no age gate (owner
  /// 2026-12-20). Only unknown-explicit waits for identity
  /// to load (privacy fail-closed, as in the player queue).
  bool _trackVisible(EchoTrack track) =>
      !track.explicitUnknown || _manager.identityLoaded;

  @override
  void initState() {
    super.initState();
    // Search/catalog state captured under one identity
    // context clears when that context changes (profile,
    // incognito) instead of surfacing under the new one.
    // The 18+ toggle no longer clears anything: no age gate.
    IncognitoMode.notifier.addListener(_clearContextState);
    if (sl.isRegistered<ViewerProfileStore>()) {
      sl<ViewerProfileStore>().contextRevision.addListener(
        _clearContextState,
      );
    }
    _scheduleRestoreCheck();
  }

  /// Restore the persisted queue paused (ronde 76): nothing
  /// resolves or plays until the listener presses play, and
  /// resume re-resolves through the extension with every
  /// gate re-checked. Runs on open and again whenever the
  /// profile changes or incognito ends (LOW); while incognito
  /// is on nothing is restored, and a restored-but-unplayed
  /// queue is cleared from memory so its titles do not leak
  /// into the incognito session (the persisted queue itself
  /// is kept for afterwards).
  void _scheduleRestoreCheck() {
    if (_restoreScheduled) return;
    _restoreScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _restoreScheduled = false;
      if (!mounted) return;
      final profileId = _manager.currentProfileId;
      final identityLoaded = _manager.identityLoaded;
      if (_searchProfile != null && _searchProfile != profileId) {
        if (_tracks.isNotEmpty) {
          setState(() {
            _tracks = const [];
            _searchLimit = _renderPage;
          });
        }
      }
      _searchProfile = profileId;
      if (IncognitoMode.on) {
        if (_player.state == EchoPlaybackState.paused &&
            _player.current != null) {
          _player.stop(clearPersistedQueue: false);
        }
        _restoredForProfile = null;
        _restoredIdentityLoaded = null;
        return;
      }
      if (_player.current != null) {
        _restoredForProfile = profileId;
        _restoredIdentityLoaded = identityLoaded;
        return;
      }
      // Restore again when the profile changes OR identity
      // finishes loading (fix2 LOW: identity reopen restores
      // an unknown-explicit queue held while it was pending).
      if (_restoredForProfile == profileId &&
          _restoredIdentityLoaded == identityLoaded) {
        return;
      }
      _restoredForProfile = profileId;
      _restoredIdentityLoaded = identityLoaded;
      final saved = _library.savedQueue;
      if (saved != null) _player.restoreQueue(saved);
    });
  }

  Widget _seeMoreButton(VoidCallback onPressed) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton(
      onPressed: onPressed,
      child: Text(context.l10n.watchSeeMore),
    ),
  );

  @override
  void dispose() {
    IncognitoMode.notifier.removeListener(_clearContextState);
    if (sl.isRegistered<ViewerProfileStore>()) {
      sl<ViewerProfileStore>().contextRevision.removeListener(
        _clearContextState,
      );
    }
    _tvUrlFocus?.dispose();
    _url.dispose();
    _trackQuery.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action, String success) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(success)));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_message(error))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _message(Object error) {
    if (error is EchoInstallException) {
      final l10n = context.l10n;
      return switch (error.kind) {
      EchoInstallErrorKind.notIndex => l10n.echoInstallNotIndex,
      EchoInstallErrorKind.enterPublicHttpsUrl => l10n.echoInstallEnterPublicHttpsUrl,
      EchoInstallErrorKind.noSupportedExtensionsFiltered =>
          l10n.echoInstallNoSupportedExtensionsFiltered(error.count ?? 0),
      EchoInstallErrorKind.noSupportedExtensions => l10n.echoInstallNoSupportedExtensions,
      EchoInstallErrorKind.refreshKeptInstalled => l10n.echoInstallRefreshKeptInstalled,
      EchoInstallErrorKind.repositoryRemoved => l10n.echoInstallRepositoryRemoved,
      EchoInstallErrorKind.extensionNotInRepository => l10n.echoInstallExtensionNotInRepository,
      EchoInstallErrorKind.needAndroid => l10n.echoInstallNeedAndroid,
      EchoInstallErrorKind.switchedOff => l10n.echoInstallSwitchedOff,
      EchoInstallErrorKind.profileChangedCancelled => l10n.echoInstallProfileChangedCancelled,
      EchoInstallErrorKind.notInstalledEnableFirst => l10n.echoInstallNotInstalledEnableFirst,
      EchoInstallErrorKind.profileChangedTrustNotRecorded => l10n.echoInstallProfileChangedTrustNotRecorded,
      EchoInstallErrorKind.cannotBeVerified => l10n.echoInstallCannotBeVerified,
      EchoInstallErrorKind.notInAnyRepository => l10n.echoInstallNotInAnyRepository,
      EchoInstallErrorKind.notInstalled => l10n.echoInstallNotInstalled,
      EchoInstallErrorKind.couldNotBeLoaded => l10n.echoInstallCouldNotBeLoaded,
      EchoInstallErrorKind.noLongerActive => l10n.echoInstallNoLongerActive,
      EchoInstallErrorKind.trackBeforeProfile => l10n.echoInstallTrackBeforeProfile,
      EchoInstallErrorKind.catalogNotAvailable => l10n.echoInstallCatalogNotAvailable,
      EchoInstallErrorKind.stationNoStream => l10n.echoInstallStationNoStream,
      EchoInstallErrorKind.chapterFileMissing => l10n.echoInstallChapterFileMissing,
      EchoInstallErrorKind.audiobookNoChapter => l10n.echoInstallAudiobookNoChapter,
      EchoInstallErrorKind.notAvailableForProfile => l10n.echoInstallNotAvailableForProfile,
      EchoInstallErrorKind.couldNotBeOpened => l10n.echoInstallCouldNotBeOpened,
      EchoInstallErrorKind.radioNotAvailable => l10n.echoInstallRadioNotAvailable,
      EchoInstallErrorKind.radioCouldNotStart => l10n.echoInstallRadioCouldNotStart,
      EchoInstallErrorKind.onlyPublicHttps => l10n.echoInstallOnlyPublicHttps,
      EchoInstallErrorKind.rateLimited => l10n.echoInstallRateLimited,
      EchoInstallErrorKind.requestTimedOut => l10n.echoInstallRequestTimedOut,
      EchoInstallErrorKind.fileTooLarge => l10n.echoInstallFileTooLarge,
      EchoInstallErrorKind.requestFailed => l10n.echoInstallRequestFailed,
      EchoInstallErrorKind.tooManyRedirects => l10n.echoInstallTooManyRedirects,
      EchoInstallErrorKind.hostHttp =>
          l10n.echoInstallHostHttp(error.status ?? 0),
      };
    }
    // Locked profile: the same localized wording the hutatsu
    // sources screen shows for this exception (all 12 locales),
    // never the exception's raw English toString (review 39).
    if (error is SourcesLockedException) {
      return context.l10n.profileUsePrimarySourcesOnSubtitle;
    }
    return context.l10n.echoRequestFailed;
  }

  Future<void> _addUrl(String url, {required bool clearField}) {
    // AY24: duplikat bukan tambahan baru — katakan apa adanya.
    final alreadyInProfile = _manager.isAdded(url);
    return _run(() async {
      await _manager.addRepo(url);
      if (clearField && mounted) _url.clear();
    }, alreadyInProfile
        ? context.l10n.repositoryAlreadyInProfile
        : context.l10n.echoRepositoryAdded);
  }

  Future<void> _remove(EchoRepo repo) async {
    final l10n = context.l10n;
    // AY24: dialog menyebut dampak kepemilikan bersama.
    final impactText = switch (_manager.removeRepoImpact(repo.key)) {
      RepoRemoveImpact.otherProfilesKeepOnDevice =>
        l10n.removeRepositoryOtherProfilesKeep,
      _ => l10n.removeRepositoryLastOwner,
    };
    final removeBody = '${repo.name}\n\n$impactText';
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => _isTv
          ? TvAlertDialog(
              title: l10n.removeRepository2,
              body: Text(removeBody),
              actions: [
                TvAlertAction(
                  label: l10n.cancel,
                  autofocus: true,
                  onTap: () => Navigator.of(dialog).pop(false),
                ),
                TvAlertAction(
                  label: l10n.remove,
                  primary: true,
                  onTap: () => Navigator.of(dialog).pop(true),
                ),
              ],
            )
          : AlertDialog(
              title: Text(l10n.removeRepository2),
              content: Text(removeBody),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialog).pop(false),
                  child: Text(l10n.cancel),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialog).pop(true),
                  child: Text(l10n.remove),
                ),
              ],
            ),
    );
    if (ok != true || !mounted) return;
    await _run(
      () => _manager.removeRepo(repo.key),
      context.l10n.echoRepositoryRemoved,
    );
  }

  Future<void> _toggle(
    EchoRepo repo,
    EchoExtensionInfo ext,
    bool enabled,
  ) async {
    await _run(
      () => _manager.setExtensionEnabled(
        repo.key,
        ext.id,
        enabled,
        confirm: (challenge) => showDexTrustConfirm(context, challenge),
      ),
      enabled ? context.l10n.enabled : context.l10n.disabled,
    );
  }

  Future<void> _searchTracks() async {
    final query = _trackQuery.text.trim();
    if (query.isEmpty || _searching) return;
    final generation = ++_searchGeneration;
    final profileId = _manager.currentProfileId;
    setState(() => _searching = true);
    try {
      final tracks = await _manager.search(query);
      if (mounted &&
          generation == _searchGeneration &&
          _manager.currentProfileId == profileId) {
        setState(() {
          // Explicit results land like any other — no age
          // gate; unknown-explicit rendering waits only for
          // identity (_trackVisible).
          _tracks = tracks;
          _searchLimit = _renderPage;
        });
      }
    } catch (error) {
      if (mounted && generation == _searchGeneration) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_message(error))));
      }
    } finally {
      if (mounted && generation == _searchGeneration) {
        setState(() => _searching = false);
      }
    }
  }

  Future<void> _playList(List<EchoTrack> tracks, int index) async {
    final generation = _searchGeneration;
    // Shared audio handler: novel TTS yields before music.
    try {
      final handler = await SystemTts.instance();
      await handler.yieldToMusic();
    } catch (_) {
      // No handler on this platform; in-app playback still works.
    }
    // Context cleared while yielding: the queue was
    // captured under the old context, do not start it.
    if (!mounted || generation != _searchGeneration) return;
    await _player.playQueue(tracks, index);
    if (mounted && _player.state == EchoPlaybackState.error) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.echoRequestFailed)),
      );
    }
  }

  String _trackKey(EchoTrack track) =>
      '${track.extensionKey}@${track.id}';

  Future<void> _toggleLyrics() async {
    final track = _player.current;
    if (track == null) return;
    if (_lyricsShown && _lyricsTrackKey == _trackKey(track)) {
      setState(() => _lyricsShown = false);
      return;
    }
    setState(() {
      _lyricsShown = true;
      _lyricsLoading = true;
      _lyrics = null;
      _lyricsTrackKey = _trackKey(track);
    });
    final lyrics = await _manager.lyricsFor(track);
    if (!mounted || _lyricsTrackKey != _trackKey(track)) return;
    setState(() {
      _lyrics = lyrics;
      _lyricsLoading = false;
    });
  }

  Widget _lyricsPanel(BuildContext context) {
    final l10n = context.l10n;
    final track = _player.current;
    if (!_lyricsShown || track == null ||
        !_trackVisible(track) ||
        _lyricsTrackKey != _trackKey(track)) {
      return const SizedBox.shrink();
    }
    final lyrics = _lyrics;
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: _panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.echoLyrics, style: AppText.headline),
            const SizedBox(height: 8),
            if (_lyricsLoading)
              Text(l10n.echoLyricsLoading, style: AppText.caption)
            else if (lyrics == null || lyrics.isEmpty)
              Text(l10n.echoLyricsNone, style: AppText.caption)
            else if (lyrics.kind == EchoLyricsKind.simple)
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 320),
                child: SingleChildScrollView(
                  child: Text(lyrics.text, style: AppText.body),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 320),
                child: Builder(
                  builder: (context) {
                    final positionMs = _player.position.inMilliseconds;
                    final active = lyrics.activeLineIndex(positionMs);
                    final start = active < 0
                        ? 0
                        : (active - 4).clamp(0, lyrics.lines.length);
                    final end = (start + 40).clamp(0, lyrics.lines.length);
                    return ListView.builder(
                      itemCount: end - start,
                      itemBuilder: (context, j) {
                        final i = start + j;
                        final line = lyrics.lines[i];
                    final isActive = i == active;
                    if (line.words.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          line.text,
                          style: isActive
                              ? AppText.headline
                              : AppText.caption,
                        ),
                      );
                    }
                    final activeWord =
                        lyrics.activeWordIndex(i, positionMs);
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: RichText(
                        text: TextSpan(
                          children: [
                            for (var w = 0; w < line.words.length; w++)
                              TextSpan(
                                text: w == 0
                                    ? line.words[w].text
                                    : ' ${line.words[w].text}',
                                style: isActive && w <= activeWord
                                    ? AppText.headline
                                    : AppText.caption,
                              ),
                          ],
                        ),
                      ),
                        );
                      },
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final suggested = suggestedReposFor(SuggestedRepoFormat.echo);
    final screen = Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        title: Text(l10n.echoExtensions, style: AppText.barTitle),
      ),
      bottomNavigationBar: _miniBar(context),
      body: ListenableBuilder(
        listenable: Listenable.merge([
          _manager,
          _player,
          _library,
          IncognitoMode.notifier,
        ]),
        builder: (context, _) {
          _scheduleRestoreCheck();
          final repos = _manager.repos;
          // One favorites parse per build, shared by every
          // track row (MEDIUM-7).
          final favoriteIds = _library.favoriteIdentities;
          // Explicit search results are filtered at render
          // too, so a gate/profile change hides them in the
          // very next frame (fix2 MEDIUM-5).
          final visibleTracks = [
            for (final track in _tracks)
              if (_trackVisible(track)) track,
          ];
          // Foldable/tablet: search+lyrics in the primary pane,
          // index/providers in the secondary. Phone and TV keep the
          // exact single scrolling column (AdaptiveTwoPane stacks).
          return AdaptiveTwoPane(
            primary: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
              const LockedSourcesBanner(),
              _lyricsPanel(context),
              DexQuarantineSection(
                ecosystem: DexEcosystem.echo,
                onAccept: (entry) => _run(
                  () => _manager.acceptQuarantined(entry),
                  l10n.echoInstalled,
                ),
              ),
              if (!_manager.androidSupported) ...[
                _panel(child: Text(l10n.echoAndroidOnly, style: AppText.body)),
                const SizedBox(height: 22),
              ],
              _sectionLabel(l10n.echoSearchTracks),
              _panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_manager.activeExtensions.isEmpty)
                      Text(
                        l10n.echoNoActiveExtensions,
                        style: AppText.caption,
                      ),
                    if (!_manager.catalogAvailable)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          l10n.echoCatalogUnavailable,
                          style: AppText.caption,
                        ),
                      ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _isTv
                              ? TvTextField(
                                  controller: _trackQuery,
                                  enabled: !_searching,
                                  onSubmitted: (_) => _searchTracks(),
                                  decoration: InputDecoration(
                                    hintText: l10n.echoSearchHint,
                                  ),
                                )
                              : TextField(
                                  controller: _trackQuery,
                                  enabled: !_searching,
                                  onSubmitted: (_) => _searchTracks(),
                                  decoration: InputDecoration(
                                    hintText: l10n.echoSearchHint,
                                    filled: true,
                                    fillColor: AppColors.bg.withValues(
                                      alpha: .3,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(18),
                                      borderSide: BorderSide.none,
                                    ),
                                    contentPadding: const EdgeInsets.all(18),
                                  ),
                                ),
                        ),
                        const SizedBox(width: 12),
                        FilledButton(
                          onPressed: _searching ? null : _searchTracks,
                          child: Text(_searching ? '…' : l10n.search),
                        ),
                      ],
                    ),
                    if (visibleTracks.isEmpty && !_searching)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(l10n.echoNoTracks, style: AppText.caption),
                      ),
                    for (
                      var i = 0;
                      i < visibleTracks.length && i < _searchLimit;
                      i++
                    )
                      _trackRow(
                        context,
                        visibleTracks[i],
                        i,
                        favoriteIds: favoriteIds,
                        queueContext: visibleTracks,
                      ),
                    if (visibleTracks.length > _searchLimit)
                      _seeMoreButton(
                        () => setState(() => _searchLimit += _renderPage),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              _librarySection(context, favoriteIds),
              const SizedBox(height: 22),
              ],
            ),
            secondary: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
              _sectionLabel(l10n.echoAddIndex),
              _panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_isTv)
                      TvTextField(
                        controller: _url,
                        focusNode: _tvUrlFocus ??= FocusNode(
                          debugLabel: 'echo-repo-url',
                        ),
                        enabled: !_busy,
                        keyboardType: TextInputType.url,
                        autocorrect: false,
                        enableSuggestions: false,
                        onSubmitted: (_) => _busy
                            ? null
                            : _addUrl(_url.text, clearField: true),
                        decoration: InputDecoration(
                          hintText: l10n.echoIndexUrl,
                        ),
                      )
                    else
                      TextField(
                        controller: _url,
                        enabled: !_busy,
                        keyboardType: TextInputType.url,
                        autocorrect: false,
                        enableSuggestions: false,
                        onSubmitted: (_) => _busy
                            ? null
                            : _addUrl(_url.text, clearField: true),
                        decoration: InputDecoration(
                          hintText: l10n.echoIndexUrl,
                          filled: true,
                          fillColor: AppColors.bg.withValues(alpha: .3),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(18),
                            borderSide: BorderSide.none,
                          ),
                          contentPadding: const EdgeInsets.all(18),
                        ),
                      ),
                    const SizedBox(height: 16),
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _url,
                      builder: (context, value, _) => FilledButton(
                        onPressed: _busy || value.text.trim().isEmpty
                            ? null
                            : () => _addUrl(_url.text, clearField: true),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                        child: Text(_busy ? '…' : l10n.echoAddIndex),
                      ),
                    ),
                    const SizedBox(height: 20),
                    SuggestedRepoSection(
                      repos: suggested,
                      isAdded: (repo) => _manager.isAdded(repo.url),
                      onAdd: (repo) => _addUrl(repo.url, clearField: false),
                      isTv: _isTv,
                      enabled: !_busy,
                    ),
                    Text(l10n.echoPrivacyNote, style: AppText.caption),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              _panel(
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.echoExtensionsEnabled,
                        style: AppText.headline,
                      ),
                    ),
                    Switch(
                      value: _manager.masterEnabled,
                      activeTrackColor: AppColors.accent,
                      activeThumbColor: AppColors.textPrimary,
                      inactiveTrackColor: AppColors.surface2,
                      inactiveThumbColor: AppColors.textSecondary,
                      onChanged: _busy
                          ? null
                          : (enabled) => _run(
                              () => _manager.setMasterEnabled(enabled),
                              enabled
                                  ? l10n.echoExtensionsEnabled
                                  : l10n.disabled,
                            ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              _sectionLabel(l10n.providers),
              if (repos.isEmpty)
                Text(l10n.echoNoRepositories, style: AppText.caption),
              for (final repo in repos) _repoCard(context, repo),
              ],
            ),
          );
        },
      ),
    );
    return screen;
  }

  Future<void> _openPlayer(BuildContext context) async {
    if (_playerRouteOpen) return;
    _playerRouteOpen = true;
    try {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const EchoPlayerScreen(),
        ),
      );
    } finally {
      _playerRouteOpen = false;
    }
  }

  Widget? _miniBar(BuildContext context) {
    final l10n = context.l10n;
    return ListenableBuilder(
      listenable: _player,
      builder: (context, _) {
        final track = _player.current;
        // Fail-closed like the full player: an explicit
        // track under a closed gate shows no metadata here
        // either, even in the frame before the player hides
        // the entry.
        if (track == null || !_trackVisible(track)) {
          return const SizedBox.shrink();
        }
        final duration = _player.duration;
        final position = _player.position;
        // Seeking is only real while a loaded track is
        // playing or paused; in resolving/error/needs-
        // resolve the slider must not pretend (LOW).
        final seekable =
            !_player.needsResolve &&
            (_player.state == EchoPlaybackState.playing ||
                _player.state == EchoPlaybackState.paused);
        if (!seekable || _miniDragEntryId != _player.currentEntryId) {
          if (_miniDragValue != null) _miniDragInvalidated = true;
          _miniDragValue = null;
          _miniDragEntryId = null;
        }
        final miniDrag = _miniDragValue;
        // Pause affordance follows the newest transport
        // intent (LOW): resolving tap is a pause-cancel and
        // an in-flight resume is already heading to playing,
        // so both show pause like the full player.
        final showPause =
            _player.isPlaying ||
            _player.state == EchoPlaybackState.resolving ||
            _player.transportWantsPlaying;
        return Container(
          color: AppColors.surface,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        onTap: () => _openPlayer(context),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              track.title,
                              style: AppText.body,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              // Status/artist first, then the
                              // armed sleep timer — visible
                              // in every state, resolving and
                              // error included, never replaced
                              // by the status text.
                              [
                                if (_player.state ==
                                    EchoPlaybackState.resolving)
                                  l10n.echoResolving
                                else if (_player.state ==
                                    EchoPlaybackState.error)
                                  l10n.echoPlaybackError
                                else if (track.artistLine.isNotEmpty)
                                  track.artistLine,
                                if (_player.sleepAtEndOfTrack)
                                  '${l10n.sleepTimer} · '
                                      '${l10n.echoSleepEndOfTrack}'
                                else if (_player.sleepTimerRemaining !=
                                    null)
                                  l10n.echoSleepRemaining(
                                    echoFormatDuration(
                                      _player.sleepTimerRemaining!,
                                    ),
                                  ),
                              ].join(' · '),
                              style: AppText.caption,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.echoOpenPlayer,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.open_in_full_rounded),
                    onPressed: () => _openPlayer(context),
                  ),
                  IconButton(
                    tooltip: l10n.echoShuffle,
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.shuffle_rounded,
                      color: _player.shuffle
                          ? AppColors.accent
                          : AppColors.textSecondary,
                    ),
                    onPressed: () => _player.setShuffle(!_player.shuffle),
                  ),
                  IconButton(
                    tooltip: l10n.echoPrevious,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.skip_previous_rounded),
                    onPressed: () => _player.previous(),
                  ),
                  IconButton(
                    tooltip: showPause ? l10n.pause : l10n.play,
                    icon: Icon(
                      showPause
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                    ),
                    onPressed: () => _player.toggle(),
                  ),
                  IconButton(
                    tooltip: l10n.next,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.skip_next_rounded),
                    onPressed: () => _player.next(),
                  ),
                  IconButton(
                    tooltip: switch (_player.repeat) {
                      EchoRepeatMode.off => l10n.echoRepeatOff,
                      EchoRepeatMode.all => l10n.echoRepeatAll,
                      EchoRepeatMode.one => l10n.echoRepeatOne,
                    },
                    icon: Icon(
                      _player.repeat == EchoRepeatMode.one
                          ? Icons.repeat_one_rounded
                          : Icons.repeat_rounded,
                      color: _player.repeat == EchoRepeatMode.off
                          ? AppColors.textSecondary
                          : AppColors.accent,
                    ),
                    onPressed: _player.cycleRepeat,
                  ),
                  IconButton(
                    tooltip: l10n.echoQueue,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.queue_music_rounded),
                    onPressed: () => _showQueue(context),
                  ),
                  IconButton(
                    tooltip: l10n.echoLyrics,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.lyrics_rounded),
                    onPressed: _toggleLyrics,
                  ),
                  if (_player.isLive)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Chip(
                        label: Text(l10n.live),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  IconButton(
                    tooltip: l10n.echoStop,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.stop_rounded),
                    onPressed: () => _player.stop(),
                  ),
                ],
              ),
              if (!_player.isLive && duration > Duration.zero)
                // On TV the slider must not take D-pad focus:
                // left/right would scrub instead of moving
                // focus between transport controls.
                Focus(
                  canRequestFocus: !_isTv,
                  skipTraversal: _isTv,
                  child: Slider(
                  value: (miniDrag ??
                          position.inMilliseconds
                              .clamp(0, duration.inMilliseconds)
                              .toDouble())
                      .clamp(0.0, duration.inMilliseconds.toDouble()),
                  max: duration.inMilliseconds.toDouble(),
                  onChangeStart: seekable
                      ? (_) => _miniDragInvalidated = false
                      : null,
                  onChanged: seekable
                      ? (value) {
                          if (_miniDragInvalidated) return;
                          setState(() {
                            _miniDragValue = value;
                            _miniDragEntryId = _player.currentEntryId;
                          });
                        }
                      : null,
                  onChangeEnd: seekable
                      ? (value) {
                          final valid = !_miniDragInvalidated &&
                              _miniDragEntryId ==
                                  _player.currentEntryId;
                          setState(() {
                            _miniDragValue = null;
                            _miniDragEntryId = null;
                            _miniDragInvalidated = false;
                          });
                          if (valid) {
                            _player.seek(
                              Duration(milliseconds: value.round()),
                            );
                          }
                        }
                      : null,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _trackRow(
    BuildContext context,
    EchoTrack track,
    int index, {
    required Set<String> favoriteIds,
    List<EchoTrack>? queueContext,
    EchoPlaylist? playlist,
  }) {
    final l10n = context.l10n;
    final playing =
        _player.current?.extensionKey == track.extensionKey &&
        _player.current?.id == track.id;
    final favorite = favoriteIds.contains(echoTrackIdentity(track));
    // Own Material so ink/focus highlights paint above the
    // panel's DecoratedBox (and TV focus stays visible).
    final row = Material(
      type: MaterialType.transparency,
      child: ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        playing ? Icons.equalizer_rounded : Icons.music_note_rounded,
        color: AppColors.accent,
      ),
      title: Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [
          if (track.artistLine.isNotEmpty) track.artistLine,
          if (track.album != null) track.album!,
          if (track.isExplicit) '18+',
        ].join(' \u00b7 '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ?echoRadioButton(context, track),
          IconButton(
            tooltip: favorite
                ? l10n.echoRemoveFavorite
                : l10n.echoAddFavorite,
            icon: Icon(
              favorite
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              color: favorite ? AppColors.accent : AppColors.textSecondary,
            ),
            onPressed: () => _toggleFavorite(track),
          ),
          // Focusable Material menu: reachable and operable by
          // TV D-pad exactly like the row itself.
          PopupMenuButton<String>(
            tooltip: l10n.more,
            onSelected: (action) =>
                _trackAction(context, track, action, playlist: playlist),
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'next',
                child: Text(l10n.echoPlayNext),
              ),
              PopupMenuItem(
                value: 'queue',
                child: Text(l10n.echoAddToQueue),
              ),
              PopupMenuItem(
                value: 'playlist',
                child: Text(l10n.echoAddToPlaylist),
              ),
              if (playlist != null)
                PopupMenuItem(
                  value: 'unplaylist',
                  child: Text(l10n.echoRemoveFromPlaylist),
                ),
            ],
          ),
        ],
      ),
        onTap: () => _playList(queueContext ?? _tracks, index),
      ),
    );
    if (!_isTv) return row;
    return TvListFocusable(
      onTap: () => _playList(queueContext ?? _tracks, index),
      child: row,
    );
  }

  Future<void> _toggleFavorite(EchoTrack track) async {
    final result = await _library.toggleFavorite(track);
    if (!mounted) return;
    if (result == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.echoLibrarySaveFailed)),
      );
    }
  }

  Future<void> _trackAction(
    BuildContext context,
    EchoTrack track,
    String action, {
    EchoPlaylist? playlist,
  }) async {
    switch (action) {
      case 'next':
        await _player.playNext(track);
      case 'queue':
        await _player.addToQueue(track);
      case 'playlist':
        await _pickPlaylist(context, track);
      case 'unplaylist':
        if (playlist != null) {
          await _library.removeFromPlaylist(playlist.id, track);
        }
    }
  }

  Future<void> _pickPlaylist(BuildContext context, EchoTrack track) async {
    final l10n = context.l10n;
    final playlists = _library.playlists;
    // Scrollable, lazily built picker (LOW): up to 100
    // playlists must not overflow the dialog or build eagerly,
    // and TV D-pad focus starts on the first playlist.
    Widget pickerBody(BuildContext dialog) => SizedBox(
      width: double.maxFinite,
      // Fixed height: a shrink-wrapping viewport inside a
      // dialog Column throws on intrinsic measurement.
      height: playlists.isEmpty
          ? 0
          : (playlists.length * 56.0).clamp(56.0, 320.0),
      child: ListView.builder(
        itemCount: playlists.length,
        itemBuilder: (context, i) => ListTile(
          autofocus: i == 0,
          title: Text(
            playlists[i].name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          onTap: () => Navigator.of(dialog).pop(playlists[i].id),
        ),
      ),
    );
    final choice = await showDialog<String>(
      context: context,
      builder: (dialog) => _isTv
          ? TvAlertDialog(
              title: l10n.echoAddToPlaylist,
              body: pickerBody(dialog),
              actions: [
                TvAlertAction(
                  label: l10n.echoCreatePlaylist,
                  autofocus: playlists.isEmpty,
                  onTap: () => Navigator.of(dialog).pop('__new__'),
                ),
                TvAlertAction(
                  label: l10n.cancel,
                  onTap: () => Navigator.of(dialog).pop(),
                ),
              ],
            )
          : AlertDialog(
              title: Text(l10n.echoAddToPlaylist),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  pickerBody(dialog),
                  ListTile(
                    leading: const Icon(Icons.add_rounded),
                    title: Text(l10n.echoCreatePlaylist),
                    onTap: () => Navigator.of(dialog).pop('__new__'),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialog).pop(),
                  child: Text(l10n.cancel),
                ),
              ],
            ),
    );
    if (choice == null || !mounted) return;
    if (choice == '__new__') {
      final created = await _createPlaylistDialog(this.context, seed: [track]);
      if (created == null && mounted) _librarySaveFailed();
      return;
    }
    final ok = await _library.addToPlaylist(choice, track);
    if (!ok && mounted) _librarySaveFailed();
  }

  void _librarySaveFailed() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.echoLibrarySaveFailed)),
    );
  }

  Future<EchoPlaylist?> _createPlaylistDialog(
    BuildContext context, {
    List<EchoTrack> seed = const [],
    EchoPlaylist? rename,
  }) async {
    final l10n = context.l10n;
    final controller = TextEditingController(text: rename?.name ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (dialog) {
        final field = _isTv
            ? TvTextField(
                controller: controller,
                autofocus: true,
                onSubmitted: (value) => Navigator.of(dialog).pop(value),
                decoration: InputDecoration(hintText: l10n.echoPlaylistName),
              )
            : TextField(
                controller: controller,
                autofocus: true,
                onSubmitted: (value) => Navigator.of(dialog).pop(value),
                decoration: InputDecoration(hintText: l10n.echoPlaylistName),
              );
        return _isTv
            ? TvAlertDialog(
                title: rename == null
                    ? l10n.echoCreatePlaylist
                    : l10n.echoRenamePlaylist,
                body: field,
                actions: [
                  TvAlertAction(
                    label: l10n.cancel,
                    onTap: () => Navigator.of(dialog).pop(),
                  ),
                  TvAlertAction(
                    label: l10n.save,
                    primary: true,
                    autofocus: true,
                    onTap: () =>
                        Navigator.of(dialog).pop(controller.text),
                  ),
                ],
              )
            : AlertDialog(
                title: Text(
                  rename == null
                      ? l10n.echoCreatePlaylist
                      : l10n.echoRenamePlaylist,
                ),
                content: field,
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(dialog).pop(),
                    child: Text(l10n.cancel),
                  ),
                  FilledButton(
                    onPressed: () =>
                        Navigator.of(dialog).pop(controller.text),
                    child: Text(l10n.save),
                  ),
                ],
              );
      },
    );
    controller.dispose();
    if (name == null || name.trim().isEmpty || !mounted) return null;
    if (rename != null) {
      final ok = await _library.renamePlaylist(rename.id, name);
      return ok ? rename.copyWith(name: name.trim()) : null;
    }
    return _library.createPlaylist(name, tracks: seed);
  }

  Future<void> _showQueue(BuildContext context) async {
    final l10n = context.l10n;
    await showDialog<void>(
      context: context,
      builder: (dialog) => ListenableBuilder(
        listenable: _player,
        builder: (context, _) {
          final queue = _player.queue;
          // Same rules as the full player screen (LOW):
          // only upcoming rows move/remove, move-up stops
          // at the current-track boundary, clear-upcoming
          // is disabled when nothing is upcoming, and the
          // move tooltips say which way.
          final hasUpcoming = _player.index + 1 < queue.length;
          final body = SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (queue.isEmpty)
                  Text(l10n.echoNoTracks, style: AppText.caption),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: queue.length,
                    itemBuilder: (context, i) {
                      final track = queue[i];
                      final current = i == _player.index;
                      final upcoming = i > _player.index;
                      // Fail-closed like every Echo surface: a
                      // gated explicit row renders nothing.
                      if (!_trackVisible(track)) {
                        return const SizedBox.shrink();
                      }
                      return ListTile(
                        leading: Icon(
                          current
                              ? Icons.equalizer_rounded
                              : Icons.music_note_rounded,
                          color: AppColors.accent,
                        ),
                        title: Text(
                          track.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          track.artistLine,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: upcoming
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: l10n.echoMoveUp,
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(
                                      Icons.keyboard_arrow_up_rounded,
                                    ),
                                    onPressed: i <= _player.index + 1
                                        ? null
                                        : () => _player.moveInQueue(
                                            i,
                                            i - 1,
                                          ),
                                  ),
                                  IconButton(
                                    tooltip: l10n.echoMoveDown,
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                    ),
                                    onPressed: i + 1 >= queue.length
                                        ? null
                                        : () => _player.moveInQueue(
                                            i,
                                            i + 1,
                                          ),
                                  ),
                                  IconButton(
                                    tooltip: l10n.echoRemoveFromQueue,
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(
                                      Icons.close_rounded,
                                    ),
                                    onPressed: () =>
                                        _player.removeFromQueue(i),
                                  ),
                                ],
                              )
                            : null,
                        onTap: current
                            ? null
                            : () {
                                Navigator.of(dialog).pop();
                                _player.jumpTo(i);
                              },
                      );
                    },
                  ),
                ),
              ],
            ),
          );
          return _isTv
              ? TvAlertDialog(
                  title: l10n.echoQueue,
                  body: body,
                  actions: [
                    // TvAlertAction has no disabled state, so
                    // an empty upcoming omits the action
                    // instead of offering a lying no-op.
                    if (hasUpcoming)
                      TvAlertAction(
                        label: l10n.echoClearUpcoming,
                        onTap: _player.clearUpcoming,
                      ),
                    TvAlertAction(
                      label: l10n.close,
                      primary: true,
                      autofocus: true,
                      onTap: () => Navigator.of(dialog).pop(),
                    ),
                  ],
                )
              : AlertDialog(
                  title: Text(l10n.echoQueue),
                  content: body,
                  actions: [
                    TextButton(
                      onPressed: hasUpcoming
                          ? _player.clearUpcoming
                          : null,
                      child: Text(l10n.echoClearUpcoming),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.of(dialog).pop(),
                      child: Text(l10n.close),
                    ),
                  ],
                );
        },
      ),
    );
  }

  Widget _librarySection(BuildContext context, Set<String> favoriteIds) {
    final l10n = context.l10n;
    final favorites = _library.favorites;
    final playlists = _library.playlists;
    final history = _library.history;
    final historyTracks = [for (final entry in history) entry.track];
    // Aggregate budget allocation across sections (fix2
    // MEDIUM-7): favorites, then playlist tracks, then
    // history share one row budget; see-more grows it.
    var remaining = _libraryBudget;
    int takeRows(int length, int limit) {
      var count = length < limit ? length : limit;
      if (count > remaining) count = remaining;
      if (count < 0) count = 0;
      remaining -= count;
      return count;
    }

    final favoritesRendered = takeRows(favorites.length, _favoritesLimit);
    final playlistRendered = <String, int>{
      for (final playlist in playlists.take(_playlistsLimit))
        playlist.id: takeRows(
          playlist.tracks.length,
          _playlistLimits[playlist.id] ?? _renderPage,
        ),
    };
    final historyRendered = takeRows(history.length, _historyLimit);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionLabel(l10n.echoLibrary),
        _panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (IncognitoMode.on) ...[
                Text(l10n.echoLibraryIncognito, style: AppText.caption),
                const SizedBox(height: 12),
              ],
              // T7 personal radio: a local station from this
              // profile's favorites/history, widened by playlist
              // tracks. Hidden under incognito — personal
              // signals never build a station there.
              if (!IncognitoMode.on &&
                  (favorites.isNotEmpty || history.isNotEmpty)) ...[
                FilledButton.icon(
                  onPressed: () => _playList(
                    echoPersonalRadioQueue(
                      personalSignalsAllowed: !IncognitoMode.on,
                      favorites: favorites,
                      history: history,
                      discoveryPool: [
                        for (final playlist in playlists)
                          ...playlist.tracks,
                      ],
                    ),
                    0,
                  ),
                  icon: const Icon(Icons.radio_rounded),
                  label: Text(l10n.echoPersonalRadio),
                ),
                const SizedBox(height: 16),
              ],
              Row(
                children: [
                  Expanded(
                    child: Text(l10n.echoFavorites, style: AppText.headline),
                  ),
                  if (favorites.isNotEmpty)
                    TextButton.icon(
                      onPressed: () => _playList(favorites, 0),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: Text(l10n.echoPlayAll),
                    ),
                ],
              ),
              if (favorites.isEmpty)
                Text(l10n.echoNoFavorites, style: AppText.caption),
              for (var i = 0; i < favoritesRendered; i++)
                _trackRow(
                  context,
                  favorites[i],
                  i,
                  favoriteIds: favoriteIds,
                  queueContext: favorites,
                ),
              if (favorites.length > favoritesRendered)
                _seeMoreButton(
                  () => setState(() {
                    _favoritesLimit += _renderPage;
                    _libraryBudget += _libraryBudgetPage;
                  }),
                ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(l10n.echoPlaylists, style: AppText.headline),
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      final created = await _createPlaylistDialog(context);
                      if (created == null && mounted) {
                        // Cancel and refusal look the same here;
                        // only surface a failure when a name was
                        // actually submitted is unknowable, so stay
                        // silent rather than scolding a cancel.
                      }
                    },
                    icon: const Icon(Icons.add_rounded),
                    label: Text(l10n.echoCreatePlaylist),
                  ),
                ],
              ),
              if (playlists.isEmpty)
                Text(l10n.echoNoPlaylists, style: AppText.caption),
              for (final playlist in playlists.take(_playlistsLimit)) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(playlist.name, style: AppText.body),
                    ),
                    if (playlist.tracks.isNotEmpty)
                      IconButton(
                        tooltip: l10n.echoPlayAll,
                        icon: const Icon(Icons.play_arrow_rounded),
                        onPressed: () => _playList(playlist.tracks, 0),
                      ),
                    IconButton(
                      tooltip: l10n.echoRenamePlaylist,
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () =>
                          _createPlaylistDialog(context, rename: playlist),
                    ),
                    IconButton(
                      tooltip: l10n.echoDeletePlaylist,
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed: () => _library.deletePlaylist(playlist.id),
                    ),
                  ],
                ),
                for (
                  var i = 0;
                  i < (playlistRendered[playlist.id] ?? 0);
                  i++
                )
                  _trackRow(
                    context,
                    playlist.tracks[i],
                    i,
                    favoriteIds: favoriteIds,
                    queueContext: playlist.tracks,
                    playlist: playlist,
                  ),
                if (playlist.tracks.length >
                    (playlistRendered[playlist.id] ?? 0))
                  _seeMoreButton(
                    () => setState(() {
                      _playlistLimits[playlist.id] =
                          (_playlistLimits[playlist.id] ?? _renderPage) +
                          _renderPage;
                      _libraryBudget += _libraryBudgetPage;
                    }),
                  ),
              ],
              if (playlists.length > _playlistsLimit)
                _seeMoreButton(
                  () => setState(() {
                    _playlistsLimit += 20;
                    _libraryBudget += _libraryBudgetPage;
                  }),
                ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(l10n.echoHistory, style: AppText.headline),
                  ),
                  if (history.isNotEmpty)
                    TextButton(
                      onPressed: () => _library.clearHistory(),
                      child: Text(l10n.echoClearHistory),
                    ),
                ],
              ),
              if (history.isEmpty)
                Text(l10n.echoNoHistory, style: AppText.caption),
              for (var i = 0; i < historyRendered; i++)
                _trackRow(
                  context,
                  history[i].track,
                  i,
                  favoriteIds: favoriteIds,
                  queueContext: historyTracks,
                ),
              if (history.length > historyRendered)
                _seeMoreButton(
                  () => setState(() {
                    _historyLimit += _renderPage;
                    _libraryBudget += _libraryBudgetPage;
                  }),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _repoCard(BuildContext context, EchoRepo repo) {
    final l10n = context.l10n;
    // Every extension lists, adult-flagged included — no
    // age gate (owner 2026-12-20); the row still labels it.
    final visible = repo.extensions;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: AppColors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(repo.name, style: AppText.title),
                      const SizedBox(height: 6),
                      Text(
                        [
                          l10n.echoExtensionsCount(repo.extensions.length),
                          if (repo.filteredTotal > 0)
                            l10n.echoFilteredCount(repo.filteredTotal),
                          if (_manager.repoIsStale(repo.key)) 'stale',
                        ].join(' · '),
                        style: AppText.caption,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: l10n.refresh,
                  icon: const Icon(Icons.refresh_rounded),
                  onPressed: _busy
                      ? null
                      : () => _run(
                          () async {
                            await _manager.refreshRepo(repo.key);
                          },
                          l10n.echoRepositoryRefreshed,
                        ),
                ),
                IconButton(
                  tooltip: l10n.remove,
                  icon: const Icon(Icons.delete_outline_rounded),
                  onPressed: _busy ? null : () => _remove(repo),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final ext in visible) _extensionRow(context, repo, ext),
          ],
        ),
      ),
    );
  }

  Widget _extensionRow(
    BuildContext context,
    EchoRepo repo,
    EchoExtensionInfo ext,
  ) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ext.name, style: AppText.body),
                Text(
                  [
                    if (ext.isLyrics) l10n.echoLyrics,
                    if (ext.subtitle.isNotEmpty) ext.subtitle,
                    if (ext.isNsfw) '18+',
                    if (repo.isInstalled(ext)) l10n.echoInstalled,
                  ].join(' · '),
                  style: AppText.caption,
                ),
              ],
            ),
          ),
          // Catalog browse (pilihan 18): explicit tap only —
          // opening this screen loads no catalog and no
          // extension code. Hidden while the catalog gate is
          // shut (guest / identity not loaded) or the
          // extension is known to have no home feed.
          if (repo.isInstalled(ext) &&
              repo.isUserEnabled(ext) &&
              _manager.catalogAvailable &&
              repo.capability(ext, 'hasHomeFeed') != false)
            IconButton(
              tooltip: l10n.echoBrowseCatalog,
              icon: const Icon(Icons.library_music_rounded),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => EchoCatalogScreen(
                      extensionKey: repo.artifactKey(ext),
                      extensionName: ext.name,
                    ),
                  ),
                );
              },
            ),
          if (repo.isInstalled(ext))
            IconButton(
              tooltip: l10n.echoUpdateExtension,
              icon: const Icon(Icons.system_update_alt_rounded),
              onPressed: _busy
                  ? null
                  : () => _run(
                      () => _manager.updateExtension(
                        repo.key,
                        ext.id,
                        confirm: (challenge) =>
                            showDexTrustConfirm(context, challenge),
                      ),
                      l10n.echoRepositoryRefreshed,
                    ),
            ),
          Switch(
            value: repo.isUserEnabled(ext),
            activeTrackColor: AppColors.accent,
            activeThumbColor: AppColors.textPrimary,
            inactiveTrackColor: AppColors.surface2,
            inactiveThumbColor: AppColors.textSecondary,
            onChanged: _busy
                ? null
                : (enabled) => _toggle(repo, ext, enabled),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(text, style: AppText.headline),
  );

  Widget _panel({required Widget child}) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(28),
    ),
    child: child,
  );
}
