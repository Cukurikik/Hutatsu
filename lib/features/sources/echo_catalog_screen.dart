import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/app_mode.dart';
import '../../core/di/injector.dart';
import '../../core/echo/echo_catalog.dart';
import '../../core/echo/echo_manager.dart';
import '../../core/echo/echo_player.dart';
import '../../core/echo/echo_track.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_back_button.dart';
import '../../core/tv/tv_focusable.dart';
import '../../core/tv/tv_list_focusable.dart';
import '../../l10n/l10n.dart';
import '../tts/system_tts.dart';
import 'echo_mini_bar.dart';

/// Echo catalog + Radio (pilihan 18, ronde 78): first page
/// of one extension's home feed as shelves, detail for
/// album/artist/playlist/radio, play-all and radio from a
/// tapped seed. Nothing loads until the user taps browse on
/// an extension (this screen), an entity (detail) or radio;
/// opening the Echo screen loads no catalog and no code.
/// LibraryFeed is never asked for. State captured under one
/// identity/gate context is cleared the moment that context
/// changes (profile, 18+ toggle, incognito) instead of
/// surfacing under the new one. No timers and no wakelock:
/// the TV screensaver and focus behave as elsewhere.
class EchoCatalogScreen extends StatefulWidget {
  const EchoCatalogScreen({
    super.key,
    required this.extensionKey,
    required this.extensionName,
  });

  final String extensionKey;
  final String extensionName;

  @override
  State<EchoCatalogScreen> createState() => _EchoCatalogScreenState();
}

class _EchoCatalogScreenState extends State<EchoCatalogScreen>
    with _EchoContextGuard<EchoCatalogScreen> {
  EchoCatalogFeed? _feed;
  var _loading = true;
  var _unsupported = false;
  var _failed = false;

  @override
  void initState() {
    super.initState();
    guardInit();
    unawaited(_load());
  }

  @override
  void onContextCleared() {
    _feed = null;
    _loading = false;
    _unsupported = false;
    _failed = false;
  }

  @override
  bool get canReloadAfterClear => manager.catalogAvailable;

  @override
  void onContextReopened() {
    _loading = true;
    unawaited(_load());
  }

  Future<void> _load() async {
    final generation = guardGeneration;
    try {
      final feed = await manager.homeFeed(widget.extensionKey);
      if (!mounted || generation != guardGeneration) return;
      setState(() {
        _loading = false;
        _unsupported = feed == null;
        _feed = feed;
      });
    } catch (_) {
      if (!mounted || generation != guardGeneration) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // The extension name shows only while the extension is
    // currently listable under this context: a gate closing
    // (adult extension, guest, identity loss) must not leave
    // its name on screen over the cleared state.
    final title =
        !contextClearedStale &&
            manager.catalogExtensions.any(
              (a) =>
                  a.repo.artifactKey(a.extension) ==
                  widget.extensionKey,
            )
        ? widget.extensionName
        : context.l10n.echoExtensions;
    // Terminal states (empty / failed / unsupported /
    // unavailable) have no content autofocus target: land
    // D-pad focus on Back instead of stranding it. While
    // loading, Back stays unfocused so the first tile's
    // autofocus can still claim focus when it mounts.
    final hasContentTarget =
        manager.catalogAvailable &&
        !_unsupported &&
        !_failed &&
        _feed != null &&
        !_feed!.isEmpty;
    return Scaffold(
      backgroundColor: AppColors.bg,
      bottomNavigationBar: const EchoMiniBar(),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isTv)
              TvBackHeader(
                title: title,
                autofocus: !_loading && !hasContentTarget,
              )
            else
              AppBar(
                backgroundColor: AppColors.bg,
                title: Text(title, style: AppText.barTitle),
              ),
            Expanded(child: _body(context)),
          ],
        ),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final l10n = context.l10n;
    if (!manager.catalogAvailable) {
      return _message(l10n.echoCatalogUnavailable);
    }
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_unsupported) return _message(l10n.echoCatalogUnsupported);
    if (_failed) return _message(l10n.echoRequestFailed);
    final feed = _feed;
    if (feed == null || feed.isEmpty) {
      return _message(l10n.echoCatalogEmpty);
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
      children: [
        for (var s = 0; s < feed.shelves.length; s++) ...[
          Text(feed.shelves[s].title, style: AppText.headline),
          if (feed.shelves[s].subtitle != null)
            Text(feed.shelves[s].subtitle!, style: AppText.caption),
          const SizedBox(height: 10),
          _shelfRow(feed.shelves[s], autofocusFirst: isTv && s == 0),
          const SizedBox(height: 22),
        ],
      ],
    );
  }

  Widget _message(String text) => Padding(
    padding: const EdgeInsets.all(20),
    child: Text(text, style: AppText.body),
  );
}

/// One horizontal shelf row. The shelf's track list is
/// built once per shelf (not once per tile), and autofocus
/// is deterministic — the first tile of the first shelf —
/// instead of depending on lazy builder order.
Widget _shelfRow(
  EchoCatalogShelf shelf, {
  required bool autofocusFirst,
}) {
  final shelfTracks = [
    for (final e in shelf.entities)
      if (e.track != null) e.track!,
  ];
  return SizedBox(
    height: 196,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: shelf.entities.length,
      separatorBuilder: (_, _) => const SizedBox(width: 14),
      itemBuilder: (context, index) => _EchoEntityTile(
        entity: shelf.entities[index],
        autofocus: autofocusFirst && index == 0,
        shelfTracks: shelfTracks,
      ),
    ),
  );
}

/// Detail for one tapped entity, or a radio result when
/// [radioSeed] is set (the seed was tapped; this screen
/// loads the radio it generates).
class EchoCatalogDetailScreen extends StatefulWidget {
  const EchoCatalogDetailScreen({
    super.key,
    required this.entity,
    this.radioSeed = false,
  });

  final EchoCatalogEntity entity;
  final bool radioSeed;

  @override
  State<EchoCatalogDetailScreen> createState() =>
      _EchoCatalogDetailScreenState();
}

class _EchoCatalogDetailScreenState extends State<EchoCatalogDetailScreen>
    with _EchoContextGuard<EchoCatalogDetailScreen> {
  EchoCatalogDetail? _detail;
  var _loading = true;
  var _failed = false;

  @override
  void initState() {
    super.initState();
    guardInit();
    unawaited(_load());
  }

  @override
  void onContextCleared() {
    _detail = null;
    _loading = false;
    _failed = false;
  }

  @override
  bool get canReloadAfterClear =>
      manager.catalogAvailable &&
      widget.entity.allowedUnder(manager.catalogGate) &&
      (!widget.radioSeed || !manager.isKids);

  @override
  void onContextReopened() {
    _loading = true;
    unawaited(_load());
  }

  Future<void> _load() async {
    final generation = guardGeneration;
    try {
      final detail = widget.radioSeed
          ? await manager.radio(widget.entity)
          : await manager.catalogDetail(widget.entity);
      if (!mounted || generation != guardGeneration) return;
      setState(() {
        _loading = false;
        _detail = detail;
      });
    } catch (_) {
      if (!mounted || generation != guardGeneration) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = _detail;
    // The tapped entity's title shows only while it is
    // allowed under the CURRENT context: after a clear
    // (gate closed, Kids, guest) the header must not keep
    // naming the hidden entity over the empty state.
    final title =
        detail?.entity.title ??
        (!contextClearedStale && canReloadAfterClear
            ? widget.entity.title
            : context.l10n.echoExtensions);
    // Same terminal-state Back autofocus as the catalog:
    // a detail with no tracks, no radio and no shelves (or
    // a failed / unavailable load) must still give D-pad
    // focus somewhere to land.
    final hasContentTarget =
        detail != null &&
        (detail.tracks.isNotEmpty ||
            detail.shelves.isNotEmpty ||
            (!widget.radioSeed &&
                detail.entity.kind != EchoCatalogKind.radio &&
                detail.entity.isRadioSupported &&
                manager.radioSupportedFor(
                  detail.entity.extensionKey,
                ) &&
                !manager.isKids));
    return Scaffold(
      backgroundColor: AppColors.bg,
      bottomNavigationBar: const EchoMiniBar(),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isTv)
              TvBackHeader(
                title: title,
                autofocus: !_loading && !hasContentTarget,
              )
            else
              AppBar(
                backgroundColor: AppColors.bg,
                title: Text(title, style: AppText.barTitle),
              ),
            Expanded(child: _body(context)),
          ],
        ),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final l10n = context.l10n;
    if (!manager.catalogAvailable) {
      return _message(l10n.echoCatalogUnavailable);
    }
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_failed) return _message(l10n.echoRequestFailed);
    final detail = _detail;
    if (detail == null) return _message(l10n.echoCatalogEmpty);
    final entity = detail.entity;
    final showRadio =
        !widget.radioSeed &&
        entity.kind != EchoCatalogKind.radio &&
        entity.isRadioSupported &&
        manager.radioSupportedFor(entity.extensionKey) &&
        !manager.isKids;
    // Exactly one TV autofocus target: play-all, else
    // radio, else the first shelf tile — a detail with only
    // shelves must not strand D-pad focus.
    final autofocusShelf =
        isTv && detail.tracks.isEmpty && !showRadio;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _EchoCover(url: entity.coverUrl, size: 112),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(entity.title, style: AppText.title),
                  const SizedBox(height: 6),
                  Text(
                    [
                      _kindLabel(context, entity.kind),
                      if (entity.artistLine.isNotEmpty) entity.artistLine,
                      if (entity.subtitle != null) entity.subtitle!,
                      if (entity.isExplicit) '18+',
                    ].join(' · '),
                    style: AppText.caption,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            if (detail.tracks.isNotEmpty)
              _actionButton(
                context,
                icon: Icons.play_arrow_rounded,
                label: l10n.echoPlayAll,
                autofocus: isTv,
                onTap: () => unawaited(
                  playEchoTracks(context, detail.tracks, 0),
                ),
              ),
            if (showRadio)
              _actionButton(
                context,
                icon: Icons.radio_rounded,
                label: l10n.echoRadio,
                autofocus: isTv && detail.tracks.isEmpty,
                onTap: () => openEchoRadio(context, entity),
              ),
          ],
        ),
        const SizedBox(height: 18),
        if (detail.tracks.isEmpty && detail.shelves.isEmpty)
          Text(l10n.echoCatalogEmpty, style: AppText.caption),
        for (var i = 0; i < detail.tracks.length; i++)
          _EchoTrackRow(
            track: detail.tracks[i],
            onTap: () =>
                unawaited(playEchoTracks(context, detail.tracks, i)),
          ),
        for (var s = 0; s < detail.shelves.length; s++) ...[
          const SizedBox(height: 22),
          Text(detail.shelves[s].title, style: AppText.headline),
          if (detail.shelves[s].subtitle != null)
            Text(detail.shelves[s].subtitle!, style: AppText.caption),
          const SizedBox(height: 10),
          _shelfRow(
            detail.shelves[s],
            autofocusFirst: autofocusShelf && s == 0,
          ),
        ],
      ],
    );
  }

  Widget _message(String text) => Padding(
    padding: const EdgeInsets.all(20),
    child: Text(text, style: AppText.body),
  );

  Widget _actionButton(
    BuildContext context, {
    required IconData icon,
    required String label,
    required bool autofocus,
    required VoidCallback onTap,
  }) {
    final child = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: AppColors.textPrimary),
        const SizedBox(width: 8),
        Text(label, style: AppText.body),
      ],
    );
    if (isTv) {
      return TvFocusable(
        autofocus: autofocus,
        waitForKeyUp: true,
        borderRadius: 18,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(18),
          ),
          child: child,
        ),
      );
    }
    return FilledButton.icon(
      onPressed: onTap,
      icon: Icon(icon),
      label: Text(label),
    );
  }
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

/// Plays [tracks] from [index] through the shared handler:
/// novel TTS yields first, exactly like search playback.
/// The identity/gate context is snapshotted BEFORE the TTS
/// yield and re-checked after it: the queue was captured
/// under the old context, so a profile switch, gate closing
/// or incognito flip while TTS yields must not start it
/// under the new context (R78 review MEDIUM-B).
Future<void> playEchoTracks(
  BuildContext context,
  List<EchoTrack> tracks,
  int index, {

  /// Test seam for the TTS yield.
  Future<void> Function()? ttsYield,
}) async {
  if (tracks.isEmpty || index < 0 || index >= tracks.length) {
    return;
  }
  final manager = sl.isRegistered<EchoManager>()
      ? sl<EchoManager>()
      : null;
  final captured = manager?.captureContext();
  try {
    if (ttsYield != null) {
      await ttsYield();
    } else {
      // Bounded: a hung audio-session init must never leave
      // a tapped station silently unplayed (P0 RB5). The
      // catch below already treats session failure as
      // non-blocking for in-app playback.
      final handler = await SystemTts.instance().timeout(
        const Duration(seconds: 3),
      );
      await handler.yieldToMusic().timeout(const Duration(seconds: 3));
    }
  } catch (_) {
    // No handler on this platform; in-app playback still works.
  }
  if (!context.mounted) return;
  if (manager != null &&
      captured != null &&
      !manager.contextStillValid(captured)) {
    return;
  }
  final player = sl<EchoPlayer>();
  await player.playQueue(tracks, index);
  if (context.mounted && player.state == EchoPlaybackState.error) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(context.l10n.echoRequestFailed)));
  }
}

/// Opens radio for a tapped seed entity.
void openEchoRadio(BuildContext context, EchoCatalogEntity seed) {
  unawaited(
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            EchoCatalogDetailScreen(entity: seed, radioSeed: true),
      ),
    ),
  );
}

/// Radio button for a track row, or null when radio cannot
/// run for this track/profile (Kids fail closed on radio's
/// unknown explicit state; guest/identity have no catalog).
/// The seed entity (payload bind = JSON encode of up to
/// 64 KiB) is memoised per track object: rows rebuild on
/// every player position tick and must not re-bind.
final Expando<({EchoCatalogEntity? seed})> _radioSeedMemo =
    Expando('echoRadioSeed');

Widget? echoRadioButton(BuildContext context, EchoTrack track) {
  final manager = sl<EchoManager>();
  if (!manager.catalogAvailable ||
      manager.isKids ||
      !manager.radioSupportedFor(track.extensionKey)) {
    return null;
  }
  final memo = _radioSeedMemo[track] ??= (
    seed: echoTrackSeedEntity(track),
  );
  final seed = memo.seed;
  if (seed == null) return null;
  final isTv = sl.isRegistered<AppMode>() && sl<AppMode>().isTv;
  if (isTv) {
    // D-pad focusable with a visible ring, like every other
    // TV control — a bare IconButton's focus is invisible
    // at 10 feet and traps the row's focus walk.
    return TvFocusable(
      waitForKeyUp: true,
      borderRadius: 24,
      semanticLabel: context.l10n.echoRadio,
      onTap: () => openEchoRadio(context, seed),
      child: const Padding(
        padding: EdgeInsets.all(10),
        child: Icon(Icons.radio_rounded, color: AppColors.textPrimary),
      ),
    );
  }
  return IconButton(
    tooltip: context.l10n.echoRadio,
    icon: const Icon(Icons.radio_rounded),
    onPressed: () => openEchoRadio(context, seed),
  );
}

class _EchoEntityTile extends StatelessWidget {
  const _EchoEntityTile({
    required this.entity,
    required this.autofocus,
    required this.shelfTracks,
  });

  final EchoCatalogEntity entity;
  final bool autofocus;
  final List<EchoTrack> shelfTracks;

  bool get _isTv => sl.isRegistered<AppMode>() && sl<AppMode>().isTv;

  void _open(BuildContext context) {
    if (entity.kind == EchoCatalogKind.track && entity.track != null) {
      final index = shelfTracks.indexWhere(
        (t) => t.id == entity.track!.id,
      );
      unawaited(
        playEchoTracks(
          context,
          shelfTracks.isEmpty ? [entity.track!] : shelfTracks,
          index < 0 ? 0 : index,
        ),
      );
      return;
    }
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => EchoCatalogDetailScreen(entity: entity),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tile = SizedBox(
      width: 140,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _EchoCover(url: entity.coverUrl, size: 140),
          const SizedBox(height: 8),
          Text(
            entity.title,
            style: AppText.body,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            [
              _kindLabel(context, entity.kind),
              if (entity.artistLine.isNotEmpty) entity.artistLine,
              if (entity.isExplicit) '18+',
            ].join(' · '),
            style: AppText.caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
    if (_isTv) {
      return TvFocusable(
        autofocus: autofocus,
        waitForKeyUp: true,
        borderRadius: 18,
        semanticLabel: entity.title,
        onTap: () => _open(context),
        child: tile,
      );
    }
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => _open(context),
      child: tile,
    );
  }
}

class _EchoTrackRow extends StatelessWidget {
  const _EchoTrackRow({required this.track, required this.onTap});

  final EchoTrack track;
  final VoidCallback onTap;

  bool get _isTv => sl.isRegistered<AppMode>() && sl<AppMode>().isTv;

  @override
  Widget build(BuildContext context) {
    final player = sl<EchoPlayer>();
    final playing =
        player.current?.extensionKey == track.extensionKey &&
        player.current?.id == track.id;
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
      onTap: _isTv ? null : onTap,
    );
    if (!_isTv) return row;
    return TvListFocusable(onTap: onTap, child: row);
  }
}

class _EchoCover extends StatelessWidget {
  const _EchoCover({required this.url, required this.size});

  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.surface2,
        borderRadius: BorderRadius.circular(18),
      ),
      child: const Icon(Icons.music_note_rounded, size: 40),
    );
    final cover = url;
    if (cover == null) return placeholder;
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Image.network(
        cover,
        width: size,
        height: size,
        fit: BoxFit.cover,
        // Decode at display size, not source size: a shelf
        // of full-resolution covers must not blow the image
        // cache (TV boxes especially).
        cacheWidth: (size * MediaQuery.devicePixelRatioOf(context))
            .round()
            .clamp(1, 1024),
        errorBuilder: (_, _, _) => placeholder,
      ),
    );
  }
}

/// Clears catalog state when the identity/gate context it
/// was captured under changes: profile/context revision,
/// 18+ toggle either way, incognito flip, or any manager
/// change that alters the snapshot. In-flight loads are
/// generation-discarded; the manager re-checks its own
/// capture after every await as the second line.
mixin _EchoContextGuard<T extends StatefulWidget> on State<T> {
  EchoContextSnapshot? _captured;
  var _generation = 0;
  var _clearedStale = false;

  EchoManager get manager => sl<EchoManager>();
  bool get isTv => sl.isRegistered<AppMode>() && sl<AppMode>().isTv;
  int get guardGeneration => _generation;

  /// State was cleared by a context change and NOT reloaded
  /// (not an opening transition for the same profile): the
  /// header must not keep naming what the old context had
  /// open over the cleared surface.
  bool get contextClearedStale => _clearedStale;

  void onContextCleared();

  /// Whether the new context permits reloading what was
  /// cleared (catalog available, entity still allowed).
  bool get canReloadAfterClear;

  /// Reload under the new context. Called only on an
  /// OPENING transition for the SAME profile (identity
  /// loads, gate opens, guest leaves, Kids lifts) that
  /// also [canReloadAfterClear]: a profile switch, an
  /// incognito flip or a gate closing clears and stays
  /// cleared — reloading then would run extension code
  /// under a context the user never tapped into, and
  /// surface the old context's entity under the new one
  /// (R78 review MEDIUM-A).
  void onContextReopened();

  void guardInit() {
    _captured = manager.captureContext();
    manager.addListener(_checkContext);
    IncognitoMode.notifier.addListener(_checkContext);
    PlaybackPrefs.nsfwSourcesChanges.addListener(_checkContext);
    if (sl.isRegistered<ViewerProfileStore>()) {
      sl<ViewerProfileStore>().contextRevision.addListener(_checkContext);
    }
  }

  void _checkContext() {
    if (!mounted) return;
    final now = manager.captureContext();
    final before = _captured;
    if (before != null && before.sameAs(now)) return;
    _captured = now;
    _generation++;
    setState(() {
      onContextCleared();
      if (before != null &&
          before.opensTo(now) &&
          canReloadAfterClear) {
        _clearedStale = false;
        onContextReopened();
      } else {
        _clearedStale = true;
      }
    });
  }

  @override
  void dispose() {
    manager.removeListener(_checkContext);
    IncognitoMode.notifier.removeListener(_checkContext);
    PlaybackPrefs.nsfwSourcesChanges.removeListener(_checkContext);
    if (sl.isRegistered<ViewerProfileStore>()) {
      sl<ViewerProfileStore>().contextRevision.removeListener(_checkContext);
    }
    super.dispose();
  }
}
