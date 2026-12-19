import 'package:flutter/material.dart';

import '../../core/app_mode.dart';
import '../../core/dexgate/dex_trust.dart';
import '../../core/di/injector.dart';
import '../../core/echo/echo_index.dart';
import '../../core/echo/echo_lyrics.dart';
import '../../core/echo/echo_manager.dart';
import '../../core/echo/echo_player.dart';
import '../../core/echo/echo_track.dart';
import '../../core/playback/playback_prefs.dart';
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
import 'echo_mini_bar.dart';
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

  @override
  void initState() {
    super.initState();
    // Search/catalog state captured under one identity/gate
    // context clears when that context changes (profile,
    // 18+ toggle, incognito) instead of surfacing under the
    // new one.
    IncognitoMode.notifier.addListener(_clearContextState);
    PlaybackPrefs.nsfwSourcesChanges.addListener(_clearContextState);
    if (sl.isRegistered<ViewerProfileStore>()) {
      sl<ViewerProfileStore>().contextRevision.addListener(
        _clearContextState,
      );
    }
  }

  void _clearContextState() {
    if (!mounted) return;
    // Invalidate any in-flight search: its result was
    // captured under the old context and must not land
    // over the cleared state (R78 review).
    _searchGeneration++;
    setState(() {
      _tracks = const [];
      _searching = false;
    });
  }

  bool get _isTv => sl.isRegistered<AppMode>() && sl<AppMode>().isTv;
  EchoManager get _manager => sl<EchoManager>();
  EchoPlayer get _player => sl<EchoPlayer>();

  @override
  void dispose() {
    IncognitoMode.notifier.removeListener(_clearContextState);
    PlaybackPrefs.nsfwSourcesChanges.removeListener(_clearContextState);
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
    if (error is EchoInstallException) return error.message;
    if (error is SourcesLockedException) return error.toString();
    return context.l10n.echoRequestFailed;
  }

  Future<void> _addUrl(String url, {required bool clearField}) {
    return _run(() async {
      await _manager.addRepo(url);
      if (clearField && mounted) _url.clear();
    }, context.l10n.echoRepositoryAdded);
  }

  Future<void> _remove(EchoRepo repo) async {
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => _isTv
          ? TvAlertDialog(
              title: l10n.removeRepository2,
              body: Text(repo.name),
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
              content: Text(repo.name),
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
    setState(() => _searching = true);
    try {
      final tracks = await _manager.search(query);
      if (mounted && generation == _searchGeneration) {
        setState(() => _tracks = tracks);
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

  Future<void> _play(int index) async {
    final tracks = _tracks;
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
      bottomNavigationBar: EchoMiniBar(onLyrics: _toggleLyrics),
      body: ListenableBuilder(
        listenable: Listenable.merge([_manager, _player]),
        builder: (context, _) {
          final repos = _manager.repos;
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
                    if (_tracks.isEmpty && !_searching)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(l10n.echoNoTracks, style: AppText.caption),
                      ),
                    for (var i = 0; i < _tracks.length; i++)
                      _trackRow(context, _tracks[i], i),
                  ],
                ),
              ),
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

  Widget _trackRow(BuildContext context, EchoTrack track, int index) {
    final playing =
        _player.current?.extensionKey == track.extensionKey &&
        _player.current?.id == track.id;
    final row = ListTile(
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
        ].join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: echoRadioButton(context, track),
      onTap: _isTv ? null : () => _play(index),
    );
    if (!_isTv) return row;
    return TvListFocusable(onTap: () => _play(index), child: row);
  }

  Widget _repoCard(BuildContext context, EchoRepo repo) {
    final l10n = context.l10n;
    final visible = <EchoExtensionInfo>[];
    var hiddenNsfw = 0;
    for (final ext in repo.extensions) {
      if (ext.isNsfw && !_manager.nsfwAllowed) {
        hiddenNsfw++;
        continue;
      }
      visible.add(ext);
    }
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
                          if (hiddenNsfw > 0)
                            l10n.echoHiddenNsfwCount(hiddenNsfw),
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
