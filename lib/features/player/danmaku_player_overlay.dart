import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import 'danmaku_overlay.dart';
import 'danmaku_provider.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Danmaku layer — mounts the fail-closed DanmakuOverlay with the real
// gate state (identity/Kids/incognito/18+ toggle), the persisted opt-in,
// the player's playing/position streams, and the provider feed. The
// feed is queried only after opt-in + gate pass; the production
// registry is empty until a real source is chosen, so this remains an
// honest no-feed layer rather than synthetic comments. Gate/opt-in
// changes (profile switch, incognito, toggles) refresh live, and both
// DanmakuFeed and DanmakuOverlay clear/hide the moment the gate closes.
// ─────────────────────────────────────────────────────────────────────────────

class PlayerDanmakuOverlay extends StatefulWidget {
  const PlayerDanmakuOverlay({
    super.key,
    required this.playingStream,
    required this.initialPlaying,
    required this.positionStream,
    required this.initialPosition,
    required this.provenSafeContent,
    required this.request,
  });

  final Stream<bool> playingStream;
  final bool initialPlaying;
  final Stream<Duration> positionStream;
  final Duration initialPosition;

  /// Positive evidence the playing title is non-adult (proven-safe
  /// rule). False (adult or unknown) requires the 18+ toggle.
  final bool provenSafeContent;

  /// Stable identity of the episode currently open in the player.
  final DanmakuRequest request;

  @override
  State<PlayerDanmakuOverlay> createState() => _PlayerDanmakuOverlayState();
}

class _PlayerDanmakuOverlayState extends State<PlayerDanmakuOverlay> {
  final _controller = DanmakuOverlayController();
  late final DanmakuFeed _feed;
  ViewerProfileStore? _store;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<Duration>? _positionSub;
  DanmakuGateContext _gate = const DanmakuGateContext();
  bool _optIn = false;
  late bool _playing;

  /// The stored 18+ toggle, read fail-closed: a wrong-typed stored
  /// value must hide danmaku, never crash the player build.
  static bool _adultToggleOn(PlaybackPrefs? prefs) {
    try {
      return prefs?.nsfwSources ?? false;
    } on Object {
      return false;
    }
  }

  static bool _optInOn(PlaybackPrefs? prefs) {
    try {
      return prefs?.danmakuEnabled ?? false;
    } on Object {
      return false;
    }
  }

  @override
  void initState() {
    super.initState();
    _playing = widget.initialPlaying;
    _store = sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>()
        : null;
    final registry = sl.isRegistered<DanmakuProviderRegistry>()
        ? sl<DanmakuProviderRegistry>()
        : DanmakuProviderRegistry();
    _feed = DanmakuFeed(registry: registry, controller: _controller);
    IncognitoMode.notifier.addListener(_refresh);
    PlaybackPrefs.danmakuChanges.addListener(_refresh);
    PlaybackPrefs.nsfwSourcesChanges.addListener(_refresh);
    _store?.active.addListener(_refresh);
    _store?.identityRevision.addListener(_refresh);
    _playingSub = widget.playingStream.listen((playing) {
      if (!mounted || playing == _playing) return;
      _playing = playing;
      _refresh();
    });
    _positionSub = widget.positionStream.listen(_feed.onPosition);
    _refresh(rebuild: false);
    _feed.onPosition(widget.initialPosition);
  }

  @override
  void didUpdateWidget(PlayerDanmakuOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.request.key != widget.request.key ||
        oldWidget.provenSafeContent != widget.provenSafeContent) {
      _refresh(rebuild: false);
    }
  }

  void _refresh({bool rebuild = true}) {
    final prefs = sl.isRegistered<PlaybackPrefs>()
        ? sl<PlaybackPrefs>()
        : null;
    _gate = DanmakuGateContext(
      identityLoaded: _store?.isLoadedForCurrentUser ?? false,
      isKidsProfile: _store?.activeProfile.isKids ?? true,
      incognito: IncognitoMode.on,
      provenSafeContent: widget.provenSafeContent,
      adultToggleOn: _adultToggleOn(prefs),
    );
    _optIn = _optInOn(prefs);
    _feed.update(
      request: widget.request,
      optIn: _optIn,
      gate: _gate,
      playing: _playing,
    );
    if (rebuild && mounted) setState(() {});
  }

  @override
  void dispose() {
    IncognitoMode.notifier.removeListener(_refresh);
    PlaybackPrefs.danmakuChanges.removeListener(_refresh);
    PlaybackPrefs.nsfwSourcesChanges.removeListener(_refresh);
    _store?.active.removeListener(_refresh);
    _store?.identityRevision.removeListener(_refresh);
    unawaited(_playingSub?.cancel());
    unawaited(_positionSub?.cancel());
    _feed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DanmakuOverlay(
    gate: _gate,
    optIn: _optIn,
    playing: _playing,
    controller: _controller,
  );
}

