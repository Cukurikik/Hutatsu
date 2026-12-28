import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';

import '../privacy/incognito_mode.dart';
import 'echo_crossfade.dart';
import 'echo_eq_preset.dart';
import 'echo_gapless.dart';
import 'echo_library.dart';
import 'echo_manager.dart';
import 'echo_rate_store.dart';
import 'echo_replay_gain.dart';
import 'echo_smart_queue.dart';
import 'echo_track.dart';
import '../logging/error_reporting.dart';

/// Audio backend seam so lifecycle tests run against a fake
/// instead of mpv. Production is media_kit audio-only
/// (`vo: 'null'`, the Piper TTS pattern) — no new player
/// dependency, and never a player from the video pool.
abstract interface class EchoAudioBackend {
  /// Loads [stream] WITHOUT starting playback. media_kit's
  /// open defaults to autoplay, so a late-landing open
  /// would hijack the surface after a gate close, profile
  /// switch, pause-cancel or next; the player presses play
  /// explicitly only after re-checking generation and
  /// playability (R79 review HIGH-1).
  Future<void> open(EchoStream stream);
  Future<void> play();
  Future<void> pause();
  Future<void> stop();
  Future<void> seek(Duration position);
  Future<void> setRate(double rate);

  /// Applies an mpv `af` filter chain ('' clears it). Only
  /// ever called with a chain built from a closed preset;
  /// flat clears, so the default path adds no filter.
  Future<void> setEqChain(String chain);

  /// Sets backend volume in `[0, 1]`. Only the opt-in
  /// crossfade and opt-in replay gain ever call this; with
  /// both off (the defaults) volume is never touched.
  /// Echo has no manual volume control of its own, so no
  /// listener volume exists for either to overwrite.
  Future<void> setVolume(double volume);
  Stream<bool> get completed;
  Stream<Duration> get position;
  Stream<Duration> get duration;
  Future<void> dispose();
}

class MediaKitEchoBackend implements EchoAudioBackend {
  // Lazy: constructing Player throws when MediaKit never initialised
  // (libmpv failure at boot), and EchoPlayer is built from the Music
  // dashboard initState — that throw erased the whole Music UI
  // (owner HP 29 Dec). The player is created on first real use;
  // streams stay empty until then.
  Player? _playerOrNull;

  Player get _player => _playerOrNull ??= Player(
    configuration: const PlayerConfiguration(vo: 'null'),
  );

  @override
  Future<void> open(EchoStream stream) => _player.open(
    Media(stream.url, httpHeaders: stream.headers),
    // Never autoplay: see the interface contract. A stream
    // that lands late loads paused, never sounding.
    play: false,
  );

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> setRate(double rate) => _player.setRate(rate);

  @override
  Future<void> setEqChain(String chain) async {
    final platform = _player.platform;
    if (platform is NativePlayer) {
      await platform.setProperty('af', chain);
    }
  }

  @override
  Future<void> setVolume(double volume) {
    final clamped = volume.isFinite
        ? volume.clamp(0.0, 1.0)
        : (volume.isNaN || volume < 0 ? 0.0 : 1.0);
    return _player.setVolume(clamped * 100);
  }

  @override
  Stream<bool> get completed => _playerOrNull?.stream.completed ?? const Stream.empty();

  @override
  Stream<Duration> get position => _playerOrNull?.stream.position ?? const Stream.empty();

  @override
  Stream<Duration> get duration => _playerOrNull?.stream.duration ?? const Stream.empty();

  @override
  Future<void> dispose() async => _playerOrNull?.dispose();
}

enum EchoPlaybackState { idle, resolving, playing, paused, error }

/// How one tracked backend rate call ended for its caller:
/// it landed within the bound, the backend refused it, or
/// the bound passed with the raw call still draining. The
/// guarded path must tell a refusal from a timeout: a
/// refused duplicate of a still-draining (or already
/// confirmed) desired rate carries no pause duty, while a
/// timeout keeps its honest-pause duty (re-review-7).
enum _RateApplyOutcome { landed, refused, timedOut }

/// Playback rates the full player offers (ronde 79). A closed
/// set, so a hostile or buggy caller can never drive the
/// backend to a rate mpv would reject or a listener cannot
/// undo; [EchoPlayer.setRate] refuses anything outside it.
const List<double> echoPlaybackRates = [
  0.5,
  0.75,
  1.0,
  1.25,
  1.5,
  1.75,
  2.0,
];

/// Sleep-timer choices the full player offers, in minutes,
/// beside off and end-of-track. A closed set like the rates:
/// the UI can never arm an unbounded or accidental timer.
const List<int> echoSleepTimerMinutes = [15, 30, 45, 60];

/// One queue entry. The same track object may be queued more
/// than once, so entries carry a unique id: removing, moving
/// or unshuffling one occurrence must never disturb its twin
/// (R76 review MEDIUM-3).
class _QueueEntry {
  const _QueueEntry(this.id, this.track);
  final int id;
  final EchoTrack track;
}

/// One explicit entry hidden by the closed adult gate
/// (fix2 MEDIUM-5). Anchored to the visible entry it
/// follows in play order and in source order (null = before
/// every visible entry), so queue mutations while gated
/// merge it back into the persisted snapshot at its exact
/// place instead of overwriting it, and reopening the gate
/// restores it there. Never shown, never played while gated.
class _HiddenEntry {
  _HiddenEntry(this.entry, {this.playAfterId});
  final _QueueEntry entry;
  int? playAfterId;
  int? sourceAfterId;
}

/// One in-flight crossfade overlap. The primary backend
/// keeps sounding while the next track resolves and opens
/// paused on a lazily created second backend; the ramp then
/// trades volume equal-power and the secondary becomes the
/// primary. Every await re-checks that this session is
/// still the live one — any abort (pause, stop, next,
/// seek, gate close, profile switch, extension stop, sleep
/// fire, setting change, dispose) clears it, stops the
/// secondary and restores the primary volume, so a late
/// landing can never sound over the surface that replaced
/// it.
class _CrossfadeSession {
  _CrossfadeSession({
    required this.primary,
    required this.primaryEntryId,
    required this.nextIndex,
    required this.nextEntryId,
    required this.fadeSeconds,
    required this.generation,
    this.gapless = false,
    this.primaryVolumeFactor = 1.0,
    this.nextVolumeFactor = 1.0,
  });

  final EchoAudioBackend primary;
  final int primaryEntryId;
  final int nextIndex;
  final int nextEntryId;
  final int fadeSeconds;
  final int generation;

  /// Gapless preload instead of a crossfade overlap: the
  /// secondary resolves and opens paused inside the preload
  /// window and only presses play at the primary's
  /// completion, so the transition has no resolve/open gap
  /// and no overlap. Shares this session so every abort
  /// path (pause, stop, next, seek, gate, profile, queue
  /// mutation, rate/EQ change, sleep arm, dispose) covers
  /// the preload fail-closed exactly like the overlap.
  final bool gapless;

  /// Replay-gain base volume factors captured when the
  /// session starts: the ramp trades these bases (never a
  /// hardcoded 1.0), an abort restores the primary base,
  /// and the swap lands on the next base. Captured, not
  /// re-read, so a setting/profile change mid-transition
  /// aborts first and re-applies its own base afterwards
  /// instead of silently retargeting this session.
  final double primaryVolumeFactor;
  final double nextVolumeFactor;

  EchoAudioBackend? secondary;
  Timer? rampTimer;
  int rampStep = 0;
  int rampSteps = 0;
  bool ramping = false;
  bool armed = false;
  bool finishing = false;
  bool volumeTouched = false;
  bool primaryCompleted = false;
  bool secondaryCompleted = false;
  bool secondaryTornDown = false;
  Duration secondaryPosition = Duration.zero;
  Duration secondaryDuration = Duration.zero;
  final List<StreamSubscription<dynamic>> secondarySubs = [];
}

/// Music playback surface (ronde 59, queue completed in
/// ronde 76): shuffle/repeat/play-next/add-to-queue/reorder/
/// remove, play/pause/next/previous/seek/stop, and
/// honest stop semantics — stop closes the stream, clears
/// the queue position and publishes idle; nothing keeps
/// playing in the background after stop, disable, master-off
/// or a profile switch. Background playback while the app is
/// alive rides the shared audio handler (see SystemTts
/// arbitration); process death ends playback, no resume is
/// invented.
class EchoPlayer extends ChangeNotifier {
  /// The player currently holding a queue, for the shared
  /// audio handler's arbitration (SystemTts routes media
  /// controls here while music is active; TTS starting stops
  /// music, music starting stops TTS).
  static EchoPlayer? activeInstance;

  /// Set by the shared audio handler once it exists, so
  /// music publishes to the same notification/session as
  /// novel TTS instead of a second AudioService.
  static void Function(EchoTrack? track, EchoPlaybackState state)?
  publishHook;

  EchoPlayer({
    required EchoManager manager,
    EchoAudioBackend? backend,
    Future<void> Function()? onBeforePlay,
    void Function(EchoTrack? track, EchoPlaybackState state)? onPublish,
    void Function(EchoTrack track, String? profileId)? onTrackStarted,
    void Function(
      List<EchoTrack> queue,
      int index,
      bool shuffle,
      EchoRepeatMode repeat,
      List<int> sourceOrder,
      String? profileId,
    )?
    onQueueChanged,
    Random? random,
    EchoRatePersistence? rateStore,
    EchoEqPersistence? eqStore,
    EchoCrossfadePersistence? crossfadeStore,
    EchoGaplessPersistence? gaplessStore,
    EchoReplayGainPersistence? replayGainStore,
    EchoAudioBackend Function()? crossfadeBackendFactory,
    Duration Function()? monotonicElapsed,
    Duration openTimeout = const Duration(seconds: 30),
    Duration playTimeout = const Duration(seconds: 15),
    Duration stopTimeout = const Duration(seconds: 5),
  }) : _manager = manager,
       _openTimeout = openTimeout,
       _playTimeout = playTimeout,
       _stopTimeout = stopTimeout,
       _backend = backend ?? MediaKitEchoBackend(),
       _onBeforePlay = onBeforePlay,
       _onPublish = onPublish,
       _onTrackStarted = onTrackStarted,
       _onQueueChanged = onQueueChanged,
       _rateStore = rateStore,
       _eqStore = eqStore,
       _crossfadeStore = crossfadeStore,
       _gaplessStore = gaplessStore,
       _replayGainStore = replayGainStore,
       _crossfadeBackendFactory = crossfadeBackendFactory,
       _monotonicElapsedOverride = monotonicElapsed,
       _random = random ?? Random() {
    _bindBackend(_backend);
    // Registered in the manager's listener sets and removed
    // on dispose: a second player never unwires this one,
    // and this one's dispose never unwires the second.
    _manager.addExtensionStoppedListener(stopForExtension);
    _manager.addPlaybackMustStopListener(_onPlaybackMustStop);
    _manager.addAdultGateClosedListener(_handleAdultGateClosed);
    _manager.onSleepTimerMustCancel = cancelSleepTimer;
    // A fresh session restores this identity's persisted
    // rate (paused, nothing autoplays); an unloaded identity
    // or incognito starts at the session default and the
    // first play/restore re-checks (see _ensureRateForIdentity).
    _ensureRateForIdentity();
    _ensureEqForIdentity();
    _ensureCrossfadeForIdentity();
    _ensureGaplessForIdentity();
    _ensureReplayGainForIdentity();
    _manager.onAdultGateReopened = _handleAdultGateReopened;
    IncognitoMode.notifier.addListener(_onIncognitoChanged);
  }

  final EchoManager _manager;
  /// The sounding backend. Crossfade swaps in the second
  /// backend at the end of the overlap and stops/disposes
  /// the old primary; every other path keeps this instance.
  EchoAudioBackend _backend;
  final Future<void> Function()? _onBeforePlay;
  final void Function(EchoTrack? track, EchoPlaybackState state)?
  _onPublish;
  final void Function(EchoTrack track, String? profileId)? _onTrackStarted;
  final void Function(
    List<EchoTrack> queue,
    int index,
    bool shuffle,
    EchoRepeatMode repeat,
    List<int> sourceOrder,
    String? profileId,
  )?
  _onQueueChanged;
  final Random _random;
  final EchoRatePersistence? _rateStore;
  final EchoEqPersistence? _eqStore;
  final EchoCrossfadePersistence? _crossfadeStore;
  final EchoGaplessPersistence? _gaplessStore;
  final EchoReplayGainPersistence? _replayGainStore;

  /// Creates the second backend for an overlap. Invoked
  /// lazily, only when a crossfade actually triggers —
  /// never at construction and never while crossfade is
  /// off. Production default is a second media_kit player.
  final EchoAudioBackend Function()? _crossfadeBackendFactory;

  /// Monotonic elapsed source for the sleep-timer countdown
  /// (tests inject a fake; production reads [_sleepStopwatch]).
  /// A wall-clock jump — NTP correction, manual clock change,
  /// timezone travel — must never lengthen or shorten the
  /// countdown: the firing [Timer] already runs on monotonic
  /// time, so the displayed remaining time reads the same
  /// kind of clock and the two can never disagree.
  final Duration Function()? _monotonicElapsedOverride;
  final Stopwatch _sleepStopwatch = Stopwatch()..start();

  Duration _monotonicElapsed() =>
      _monotonicElapsedOverride?.call() ?? _sleepStopwatch.elapsed;

  /// A stream open or play press that never answers must not
  /// pin the surface in resolving forever (ronde 79): each
  /// backend call is bounded, a timed-out open falls through
  /// to the next resolved stream, and a timed-out play lands
  /// in the honest error state with the backend stopped.
  /// Stop is bounded too (R79 review MEDIUM-1): the clean
  /// state is published before the backend is awaited, so a
  /// hung native stop never keeps the old profile's
  /// metadata on screen.
  final Duration _openTimeout;
  final Duration _playTimeout;
  final Duration _stopTimeout;

  StreamSubscription<bool>? _completedSub;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration>? _durationSub;

  /// Binds completed/position/duration to [backend], which
  /// must already be [_backend]. Each closure captures its
  /// backend and ignores events once a crossfade swap has
  /// replaced it, so a late completed/position from the
  /// stopped old primary can never advance or repaint the
  /// track that replaced it.
  void _bindBackend(EchoAudioBackend backend) {
    unawaited(_completedSub?.cancel());
    unawaited(_positionSub?.cancel());
    unawaited(_durationSub?.cancel());
    _completedSub = backend.completed.listen((done) {
      if (!done || backend != _backend) return;
      final session = _xf;
      if (session != null && session.primary == backend) {
        // The outgoing track ended inside the overlap:
        // never advance twice. While ramping, the ramp
        // owns the transition and finishes the swap;
        // while still resolving the incoming track, the
        // overlap is abandoned and the ordinary advance
        // owns the transition instead. An armed gapless
        // preload swaps in here with only a play press —
        // that is the whole point — while a preload still
        // resolving is abandoned the same way.
        if (session.gapless && session.armed) {
          session.primaryCompleted = true;
          unawaited(_finishGapless(session));
          return;
        }
        if (session.ramping) {
          session.primaryCompleted = true;
          return;
        }
        _abortCrossfade(suppressRetry: true);
      }
      unawaited(_advance());
    });
    _positionSub = backend.position.listen((p) {
      if (backend != _backend) return;
      // Backend position is only meaningful for a loaded
      // track. While resolving / needs-resolve / idle /
      // error the stream reports the previous stream or
      // the reset a backend stop emits (0), which must not
      // overwrite the display — above all a sleep-kept
      // resume position waiting for its seek-back.
      final loaded =
          !_needsResolve &&
          (_state == EchoPlaybackState.playing ||
              _state == EchoPlaybackState.paused);
      if (!loaded) return;
      _position = p;
      notifyListeners();
      _maybeStartCrossfade();
      _maybeStartGapless();
    });
    _durationSub = backend.duration.listen((d) {
      if (backend != _backend) return;
      final changed = d != _duration;
      _duration = d;
      notifyListeners();
      if (changed &&
          (_state == EchoPlaybackState.playing ||
              _state == EchoPlaybackState.paused)) {
        _publish();
      }
    });
  }

  List<_QueueEntry> _entries = const [];

  /// Entry ids in the order the queue was handed over, before
  /// shuffle. Always a permutation of the live entries:
  /// play-next inserts after the current entry, reorder moves
  /// the entry here too, clear-upcoming and remove drop
  /// exactly their entries — so unshuffling restores the
  /// order the listener actually arranged, duplicates and
  /// all (MEDIUM-3).
  List<int> _sourceOrder = const [];

  /// Gated explicit entries preserved for merge/restore,
  /// in play order; [_hiddenSourceOrder] is their entry ids
  /// in source order.
  List<_HiddenEntry> _hidden = const [];
  List<int> _hiddenSourceOrder = const [];
  int _nextEntryId = 0;
  int _index = -1;
  bool _shuffle = false;
  EchoRepeatMode _repeat = EchoRepeatMode.off;

  /// Playback rate. Persisted per account+profile through
  /// [EchoRatePersistence] (never with the queue, never a
  /// title/URL/header): a fresh session and a profile switch
  /// restore that identity's rate, restore stays paused, and
  /// incognito keeps the rate session-only. The rate is
  /// re-applied after every fresh stream open (mpv may
  /// reset it on open).
  double _rate = 1.0;

  /// Identity [_rate] was loaded or chosen under; null while
  /// the identity has not loaded. A mismatch on the next
  /// play/restore/rate tap reloads the new identity's rate,
  /// which also covers the first identity load at boot (it
  /// deliberately does not bump the profile context).
  String? _rateIdentity;
  bool _rateLoaded = false;

  /// Adopted identity rate not yet confirmed on the backend
  /// (review 21:15 MEDIUM). Loading a rate from the store
  /// is not confirmation: until a backend setRate for the
  /// newest desired rate lands after the fresh open (or on
  /// the loaded backend before a bare play / restart seek),
  /// this stays set, a refused apply keeps it pending for
  /// the next open/resume/next instead of reverting to the
  /// previous identity's rate, and nothing sounds at the
  /// unconfirmed identity rate. A user-chosen rate clears
  /// it only once that choice itself is confirmed with
  /// nothing stale left in flight (or recorded while
  /// nothing is loaded); while a stale adopt call still
  /// drains, a confirmed choice moves this pending rate
  /// to itself, like the protected session rate, so the
  /// stale landing's hold cannot revert the label or the
  /// resume confirm to the superseded adopt rate
  /// (re-review-6 MEDIUM-1). Incognito never reads it
  /// into a write and plays its session rate.
  double? _adoptPendingRate;

  /// The adopt-pending rate is still waiting for a fresh
  /// open to confirm it on: a stale rate call landing in
  /// the meantime must be held, never re-asserted into the
  /// stopped/outgoing backend, where a refusal would
  /// revert the new identity's rate to the stale one
  /// before the open even lands.
  bool _adoptAwaitingOpen = false;

  /// Session rate left by discarding an adopt-pending rate
  /// on an identity switch under incognito (re-review-4
  /// MEDIUM): the session default 1x, or a listener choice
  /// that had already confirmed. Discarding the adopt does
  /// not confirm this rate — the stale adopt confirm can
  /// still land over the sounding incognito track, and its
  /// re-assertion can be refused or hang. Until the
  /// re-assertion (or the next open/resume/next confirm)
  /// lands with nothing stale left in flight, this stays
  /// the protected desired rate: a refused re-assertion
  /// never reverts the label/session to the stale backend
  /// rate, a hung one pauses honestly like an unconfirmed
  /// adopt, and incognito never writes it. Leaving
  /// incognito adopts the target identity's rate over it.
  double? _protectedSessionRate;

  /// The protected session rate is still waiting for a
  /// fresh open to confirm it on, like [_adoptAwaitingOpen]:
  /// a stale landing in the meantime is held, not
  /// re-asserted into the stopped/outgoing backend.
  bool _protectedAwaitingOpen = false;

  /// A caller is awaiting [_confirmUnconfirmedRate] and owns
  /// the failure landing (paused loaded for a restart,
  /// paused needs-resolve after an open): the settle
  /// handler must not pre-empt it with its own pause.
  int _rateConfirmInFlight = 0;

  /// Identity captured when the listener last chose a rate,
  /// persisted only once the backend confirms that intent.
  /// Null for an adopted (loaded) rate and under incognito,
  /// so neither is ever written back.
  String? _ratePersistIdentity;

  /// Rate intent of the listener's latest explicit choice
  /// (setRate / cycleRate), and that same intent once the
  /// choice has actually landed on the backend. An
  /// adopt-pending rate can outlive a confirmed override
  /// while an older adopt confirm is still in flight, so
  /// the incognito-switch discard must tell the two apart:
  /// an unconfirmed intent is superseded, a confirmed
  /// listener choice is the session rate and is kept
  /// (re-review-3 LOW). Zero = no such intent yet.
  int _userRateIntent = 0;
  int _confirmedUserRateIntent = 0;
  double _confirmedUserRate = 1.0;

  /// Sleep timer: a one-shot deadline timer plus a 1-second
  /// ticker that only republishes the remaining time, or
  /// the end-of-track flag consumed by [_advance]. The
  /// intent counter makes every cancel/re-arm supersede a
  /// callback already queued, the same discipline as the
  /// transport/rate/seek intents. [_sleepArmedAtElapsed] is
  /// the monotonic elapsed reading at arm time; remaining
  /// time is total minus monotonic elapsed since, never a
  /// wall-clock deadline.
  Timer? _sleepTimer;
  Timer? _sleepTicker;
  Duration? _sleepArmedAtElapsed;
  Duration? _sleepTotal;
  bool _sleepAtEndOfTrack = false;
  int _sleepIntent = 0;

  /// Playback position to seek back to when a sleep-expired
  /// queue resumes: expiry keeps the queue, its index and
  /// the position, and the manual resume re-resolves fresh
  /// (a stream URL is never replayed) then seeks here.
  /// Keyed to the queue entry occurrence, so a track change
  /// can never inherit another track's position.
  int? _resumeEntryId;
  Duration _resumePosition = Duration.zero;

  /// True for a restored (or pause-cancelled) queue that has
  /// not resolved a stream yet: resume must resolve fresh
  /// instead of pressing play on an empty backend.
  bool _needsResolve = false;
  String? _profileId;

  /// Actual viewer who claimed the queue, beside the
  /// effective bucket [_profileId]: the bucket aliases
  /// uses-primary/guest/other-account-default onto `default`,
  /// so bucket-only checks passed for the previous viewer
  /// during the switch window (R78 review LOW).
  String? _viewerIdentity;
  EchoPlaybackState _state = EchoPlaybackState.idle;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  int _generation = 0;
  bool _disposed = false;
  bool _isLive = false;

  void _onPlaybackMustStop() {
    // A profile switch aborts any overlap first: the
    // incoming track belongs to the old profile.
    _abortCrossfade();
    // A sleep timer armed under the old profile/account
    // never survives into the new one — cancelled even
    // when nothing is loaded, so an idle-armed timer
    // cannot fire under the switched-in identity.
    cancelSleepTimer();
    if (current != null || _state != EchoPlaybackState.idle) {
      // Profile context changed: the persisted queue
      // belongs to the old profile and must survive for
      // its return; clearing it here would erase the new
      // profile's queue.
      unawaited(stop(clearPersistedQueue: false));
    } else {
      // Nothing to stop, but the new profile's persisted
      // rate and EQ preset still load now, not at the next play.
      _ensureRateForIdentity();
      _ensureEqForIdentity();
      _ensureCrossfadeForIdentity();
      _ensureGaplessForIdentity();
      _ensureReplayGainForIdentity();
    }
  }

  bool _playable(EchoTrack track) => _manager.isTrackPlayable(
    track,
    _profileId,
    viewerIdentity: _viewerIdentity,
  );

  /// Incognito flips re-publish immediately so the shared
  /// notification turns generic (or back) without waiting
  /// for the next state change. Playback itself continues:
  /// incognito suppresses recording and naming, not listening.
  void _onIncognitoChanged() {
    if (_disposed || current == null) return;
    _setState(_state);
  }

  /// Generation that currently owns the backend (R79 review
  /// HIGH-1). Every invalidation claims ownership for its
  /// new generation, so a stale completion — an open, play
  /// or seek landing after stop/next/gate-close — can tell
  /// the backend now belongs to a newer generation and must
  /// not stop it. Only the owner stops the backend.
  int _backendOwner = 0;

  /// Latest rate/seek/transport intent (R79 re-review
  /// MEDIUM-1/2): intent is not just a Dart field. A slow
  /// backend call from an older intent can land after the
  /// newer intent's call and physically overwrite it, so
  /// every backend call is tracked until it truly settles
  /// (even past its caller timeout) and a stale landing
  /// re-asserts the newest intent on the backend. The
  /// pending target stays alive while any call is in
  /// flight, so realistic UI taps separated by microtasks
  /// or frames keep accumulating from the intent, never
  /// from the not-yet-updated confirmed value.
  int _rateIntent = 0;
  int _seekIntent = 0;
  int _transportIntent = 0;

  /// Newest rate intent not yet settled on the backend;
  /// null once every rate call has settled at the intent.
  double? _pendingRateTarget;
  int _rateInFlight = 0;

  /// Rate calls whose caller bound has not passed yet, by
  /// call id to rate intent. A stale landing may
  /// early-return only while a call for the newest intent
  /// is still inside its bound: that call lands after the
  /// stale one, or times out and its guarded handler
  /// evaluates the sounding rate. Once the newest intent
  /// has already timed out — its handler may rightly have
  /// skipped the honest pause because the backend then
  /// sounded the pending rate — a stale landing after the
  /// bound changes the sounding rate with nothing left to
  /// evaluate it, so the settle must re-assert, hold, or
  /// pause instead of early-returning and sounding stale
  /// without a bound (re-review-6 MEDIUM-2).
  final Map<int, int> _rateBoundPending = {};
  int _rateCallSeq = 0;

  /// Rate calls still draining on the backend, by call id
  /// to rate intent, past their caller bound too. Several
  /// calls can share one intent/desired rate — the
  /// listener's own call, its re-assertion after a stale
  /// landing, a resume confirm — so a settle failure is
  /// only the last word when no other call for the same
  /// intent is left draining and the backend has not
  /// already landed the desired rate (re-review-7).
  final Map<int, int> _rateCallsInFlight = {};

  /// Fresh bound for a deferred duplicate failure
  /// (re-review-8): deferring to a same-intent call still
  /// draining is only honest while that drain is itself
  /// bounded. The remaining call may already be past its
  /// caller bound — its timeout rightly skipped the pause
  /// when the backend then sounded the pending rate, and
  /// a stale landing has since changed the sounding rate
  /// — so no timer is left to evaluate a drain that hangs
  /// forever. Arming one playTimeout from the deferred
  /// failure bounds the stale sounding: if
  /// the drain still has not settled when it expires, on
  /// the same intent/generation/entry/transport surface
  /// and with the backend still off the desired rate, the
  /// track pauses honestly instead of sounding stale
  /// under the desired label without a bound.
  Timer? _deferredRateFailureTimer;

  /// Last rate a backend call actually landed, in settle
  /// order: the honest value to revert to when the newest
  /// intent (or its re-assertion) fails.
  double _backendRate = 1.0;

  /// Coalesced cycleRate batch: taps inside one microtask
  /// reach the backend once, at the final rate. The batch
  /// target is separate from [_pendingRateTarget], which
  /// outlives the batch while the backend call is in
  /// flight, so the next tap — a frame later — still
  /// accumulates from the pending intent.
  double? _cycleTarget;
  int _cycleIntent = 0;
  Future<bool>? _cycleFuture;

  /// Newest seek intent not yet settled on the backend, so
  /// seekBy presses accumulate from where the listener is
  /// heading while any seek is in flight.
  Duration? _pendingSeekTarget;
  int _seekInFlight = 0;
  Duration _backendSeekTarget = Duration.zero;

  /// Newest transport intent: true = wants playing, false
  /// = wants paused, null = no live intent (idle/error).
  /// Pause/resume/toggle decide from this, not only from
  /// the published state, so a pause during an in-flight
  /// resume (state still paused) and a resume during an
  /// in-flight pause are both honoured instead of lost.
  bool? _transportDesiredPlaying;
  int _transportInFlight = 0;

  /// Invalidates every in-flight resolve/open/play and
  /// claims backend ownership for the new generation.
  /// Returns the new generation, which is also the owner
  /// token for [_stopBackend]. Seek and transport intents
  /// are superseded too: their stale backend landings are
  /// re-evaluated against whatever intent replaces them.
  /// The rate intent survives: rate is a session
  /// preference across tracks, and a stale rate landing
  /// still re-asserts the newest rate.
  int _invalidateBackend() {
    // Every invalidation — stop, next/previous/jump play,
    // pause-cancel, sleep fire, gate/context stop, dispose
    // — aborts an in-flight overlap fail-closed: secondary
    // stopped, primary volume restored, late landings
    // discarded by the session check.
    _abortCrossfade();
    // The deferred-failure bound owns only the generation
    // it was armed on; a replacement surface (next, gate,
    // sleep expiry, stop) must never be paused by it.
    _deferredRateFailureTimer?.cancel();
    _deferredRateFailureTimer = null;
    _pendingSeekTarget = null;
    _seekIntent++;
    _transportIntent++;
    _transportDesiredPlaying = null;
    _backendOwner = ++_generation;
    return _generation;
  }

  /// Bounded backend stop, owner-only at issue time: a
  /// stale generation completing late never issues a stop
  /// over the newer generation's backend, and a hung
  /// native stop never pins the caller (state is always
  /// published before this is awaited). The raw stop is
  /// still tracked until it settles: one issued for a
  /// failed/timed-out pause (or a pause-cancel) can land
  /// after a resume already started sounding, and then
  /// the newest transport intent is re-asserted instead
  /// of the stale stop silently winning (MEDIUM-2).
  Future<void> _stopBackend({required int owner}) async {
    if (owner != _backendOwner) return;
    final raw = Future<void>.sync(() => _backend.stop());
    unawaited(
      raw.then(
        (_) => _stopBackendSettled(),
        onError: (Object _) {},
      ),
    );
    try {
      await raw.timeout(_stopTimeout);
    } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in raw.timeout', context: 'echo'); }
  }

  void _stopBackendSettled() {
    if (_disposed) return;
    if (_transportDesiredPlaying != true ||
        _state != EchoPlaybackState.playing ||
        _transportInFlight > 0) {
      return;
    }
    final track = current;
    if (track == null || !_playable(track)) {
      return;
    }
    unawaited(
      _applyTransport(
        playing: true,
        intent: _transportIntent,
        generation: _generation,
        primary: true,
      ),
    );
  }

  EchoPlaybackState get state => _state;
  EchoTrack? get current =>
      _index >= 0 && _index < _entries.length ? _entries[_index].track : null;
  /// Stable per-occurrence ids parallel to [queue], so a
  /// drag-reorder row (or the media-session queue) keys on
  /// the occurrence, never on a duplicated track identity.
  List<int> get queueEntryIds =>
      List.unmodifiable([for (final entry in _entries) entry.id]);

  List<EchoTrack> get queue =>
      List.unmodifiable([for (final entry in _entries) entry.track]);
  int get index => _index;
  Duration get position => _position;
  Duration get duration => _duration;
  bool get isPlaying => _state == EchoPlaybackState.playing;
  bool get shuffle => _shuffle;
  EchoRepeatMode get repeat => _repeat;

  /// The rate the listener last asked for: the pending
  /// intent while a backend call is in flight (the label
  /// follows the taps and reverts honestly if the backend
  /// refuses), else the confirmed rate.
  double get rate => _pendingRateTarget ?? _rate;

  /// Active EQ preset. Persisted per account+profile
  /// through [EchoEqPersistence] like the rate; incognito
  /// keeps the choice session-only. Flat adds no filter.
  EchoEqPreset _eqPreset = EchoEqPreset.flat;
  String? _eqIdentity;
  bool _eqLoaded = false;

  /// Session kill-switch: a backend that refuses the
  /// equalizer chain (filter missing in this ffmpeg build)
  /// disables EQ for the session and the plain chain is
  /// re-applied, so audio returns instead of dying — the
  /// Player v2 fail-closed pattern. The stored choice is
  /// kept; a fresh session may try again.
  bool _eqSessionDisabled = false;

  EchoEqPreset get eqPreset => _eqPreset;
  bool get eqSessionDisabled => _eqSessionDisabled;

  void _ensureEqForIdentity() {
    final store = _eqStore;
    if (store == null) return;
    final identity = store.identity;
    if (_eqLoaded && identity == _eqIdentity) return;
    _eqIdentity = identity;
    _eqLoaded = true;
    _eqPreset = store.read() ?? EchoEqPreset.flat;
    unawaited(_applyEq());
  }

  /// Explicit listener choice from the closed preset set.
  /// Applies live even under Kids/incognito (an audio
  /// preference, not content), but only persists outside
  /// incognito under a loaded identity.
  Future<void> setEqPreset(EchoEqPreset preset) async {
    // The incoming backend carries the old chain; an EQ
    // change mid-overlap aborts fail-closed instead of
    // swapping into a stale chain.
    if (preset != _eqPreset) _abortCrossfade();
    _eqPreset = preset;
    _eqSessionDisabled = false;
    notifyListeners();
    await _applyEq();
    final store = _eqStore;
    final identity = store?.identity;
    if (store != null && identity != null) {
      _eqIdentity = identity;
      _eqLoaded = true;
      await store.write(preset, identity: identity);
    }
  }

  Future<void> _applyEq() async {
    final chain = _eqSessionDisabled
        ? ''
        : echoEqAfChain(_eqPreset);
    try {
      await _backend.setEqChain(chain);
    } catch (_) {
      if (chain.isEmpty) return;
      _eqSessionDisabled = true;
      try {
        await _backend.setEqChain('');
      } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in _backend.setEqChain', context: 'echo'); }
      if (!_disposed) notifyListeners();
    }
  }


  /// Active crossfade choice in seconds (0 = off, the
  /// default). Persisted per account+profile through
  /// [EchoCrossfadePersistence] like the EQ preset;
  /// incognito keeps the choice session-only.
  int _crossfadeSeconds = 0;
  String? _crossfadeIdentity;
  bool _crossfadeLoaded = false;

  /// The one in-flight overlap, or null. A second trigger
  /// while one runs is ignored; the ramp owns the surface.
  _CrossfadeSession? _xf;

  /// Entry pair whose overlap already failed (resolve, open,
  /// play or volume): position ticks must not retry it every
  /// 100 ms and hammer the extension. Cleared implicitly
  /// when the pair changes; a setting change also clears it.
  int? _xfFailedPrimaryEntryId;
  int? _xfFailedNextEntryId;

  int get crossfadeSeconds => _crossfadeSeconds;

  /// Whether an overlap is resolving or ramping right now.
  bool get crossfadeActive => _xf != null && !_xf!.gapless;

  /// Active gapless choice (off by default). Persisted per
  /// account+profile through [EchoGaplessPersistence] like
  /// crossfade; incognito keeps it session-only. Mutually
  /// exclusive with crossfade: arming one disarms the other,
  /// so the label never claims a transition the armed
  /// crossfade would silently pre-empt.
  bool _gapless = false;
  String? _gaplessIdentity;
  bool _gaplessLoaded = false;

  bool get gapless => _gapless;

  /// Whether a gapless preload is resolving or armed right
  /// now (the next track already open paused).
  bool get gaplessPreloading => _xf?.gapless ?? false;
  bool get gaplessArmed => (_xf?.gapless ?? false) && _xf!.armed;

  /// Active replay-gain choice (off by default). Persisted
  /// per account+profile through [EchoReplayGainPersistence]
  /// like gapless; incognito keeps it session-only. When on,
  /// a track carrying valid extension gain metadata plays
  /// at that factor (never above 1.0); a track without
  /// metadata plays at exactly 1.0, as before.
  bool _replayGain = false;
  String? _replayGainIdentity;
  bool _replayGainLoaded = false;

  /// Base volume factor last applied to the sounding
  /// backend. Starts at 1.0 (a fresh backend is at full
  /// volume), so with replay gain off and no crossfade
  /// the volume is never touched at all; it only moves
  /// when a factor is actually applied or restored, which
  /// is what lets a later track restore exactly 1.0
  /// instead of inheriting the previous track's factor.
  double _appliedVolumeFactor = 1.0;

  bool get replayGain => _replayGain;

  /// Base volume factor for [track] under the current
  /// setting: the track's sanitized gain factor while
  /// replay gain is on, else exactly 1.0.
  double _baseVolumeFactor(EchoTrack? track) =>
      _replayGain ? echoReplayGainFactor(track?.replayGainDb) : 1.0;

  /// Applies the current track's base factor to the
  /// sounding backend. A no-op when the backend already
  /// sits at that factor — in particular the default
  /// (setting off, or no metadata, factor 1.0 on a fresh
  /// backend) never touches volume. [force] re-applies
  /// after a fresh open, which may have reset the native
  /// volume, but still never calls for a plain 1.0 on a
  /// backend already known to be at 1.0. A refused call
  /// never fails the track (the EQ pattern); the applied
  /// factor stays at its old value so the next track
  /// retries the restore instead of stranding it.
  Future<void> _applyBaseVolume({bool force = false}) async {
    final factor = _baseVolumeFactor(current);
    if (factor == _appliedVolumeFactor && (!force || factor == 1.0)) {
      return;
    }
    try {
      await _backend.setVolume(factor);
      _appliedVolumeFactor = factor;
    } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in _backend.setVolume', context: 'echo'); }
  }

  void _ensureReplayGainForIdentity({bool applyLive = true}) {
    final store = _replayGainStore;
    if (store == null) return;
    final identity = store.identity;
    if (_replayGainLoaded && identity == _replayGainIdentity) {
      return;
    }
    final identityChanged = identity != _replayGainIdentity;
    _replayGainIdentity = identity;
    if (store.incognitoOn) {
      // Reading under incognito proves nothing about the
      // stored choice, so it must not mark this identity
      // loaded: when incognito ends, the next ensure
      // still loads the persisted choice. A session choice
      // made through setReplayGain marks loaded itself and
      // survives; a bare identity change under incognito
      // resets to off, fail-closed.
      _replayGainLoaded = false;
      if (identityChanged && _replayGain) {
        _replayGain = false;
        if (applyLive) {
          if (_xf != null) _abortCrossfade();
          unawaited(_applyBaseVolume());
        }
      }
      return;
    }
    _replayGainLoaded = true;
    final loaded = store.read();
    if (loaded == _replayGain) return;
    _replayGain = loaded;
    if (!applyLive) return;
    // The identity's choice differs from the sounding
    // one: a transition captured the old bases, so abort
    // it fail-closed, then land the new base on the
    // current track instead of leaving the old factor.
    if (_xf != null) _abortCrossfade();
    if (_state != EchoPlaybackState.resolving) {
      unawaited(_applyBaseVolume());
    }
  }

  /// Explicit listener choice. Applies live even under
  /// Kids/incognito (an audio preference, not content),
  /// but only persists outside incognito under a loaded
  /// identity. Toggling mid-transition aborts it
  /// fail-closed (its captured bases are stale) and the
  /// current track immediately lands on the new base, so
  /// no track keeps the previous setting's volume.
  Future<void> setReplayGain(bool enabled) async {
    if (enabled != _replayGain) {
      _replayGain = enabled;
      if (_xf != null) _abortCrossfade();
      // While resolving, the backend may still carry the
      // previous track; _playCurrent lands the new base
      // on the fresh open instead of retargeting it here.
      if (_state != EchoPlaybackState.resolving) {
        await _applyBaseVolume();
      }
    }
    notifyListeners();
    final store = _replayGainStore;
    final identity = store?.identity;
    if (store != null && identity != null) {
      _replayGainIdentity = identity;
      _replayGainLoaded = true;
      await store.write(enabled, identity: identity);
    }
  }

  void _ensureGaplessForIdentity() {
    final store = _gaplessStore;
    if (store == null) return;
    final identity = store.identity;
    if (_gaplessLoaded && identity == _gaplessIdentity) {
      return;
    }
    _gaplessIdentity = identity;
    _gaplessLoaded = true;
    _gapless = store.read();
    if (_gapless && _crossfadeSeconds != 0) {
      // A stored pair from before mutual exclusion (or a
      // hand-edited box): crossfade was armed first in this
      // session, so gapless yields honestly instead of
      // claiming a preload that would never start.
      _gapless = false;
    }
  }

  /// Explicit listener choice. Applies live even under
  /// Kids/incognito (an audio preference, not content), but
  /// only persists outside incognito under a loaded
  /// identity. Arming gapless disarms crossfade (persisted
  /// too); disarming mid-preload aborts it fail-closed and
  /// the ordinary completion advance owns the transition.
  Future<void> setGapless(bool enabled) async {
    if (enabled != _gapless) {
      if (_xf?.gapless ?? false) _abortCrossfade();
      _xfFailedPrimaryEntryId = null;
      _xfFailedNextEntryId = null;
    }
    _gapless = enabled;
    if (enabled && _crossfadeSeconds != 0) {
      _abortCrossfade();
      _crossfadeSeconds = 0;
      final xfStore = _crossfadeStore;
      final xfIdentity = xfStore?.identity;
      if (xfStore != null && xfIdentity != null) {
        _crossfadeIdentity = xfIdentity;
        _crossfadeLoaded = true;
        await xfStore.write(0, identity: xfIdentity);
      }
    }
    notifyListeners();
    final store = _gaplessStore;
    final identity = store?.identity;
    if (store != null && identity != null) {
      _gaplessIdentity = identity;
      _gaplessLoaded = true;
      await store.write(enabled, identity: identity);
    }
  }

  void _ensureCrossfadeForIdentity() {
    final store = _crossfadeStore;
    if (store == null) return;
    final identity = store.identity;
    if (_crossfadeLoaded && identity == _crossfadeIdentity) {
      return;
    }
    _crossfadeIdentity = identity;
    _crossfadeLoaded = true;
    _crossfadeSeconds = store.read();
  }

  /// Explicit listener choice from the closed set; anything
  /// outside it sanitizes to off, fail-closed. Applies live
  /// even under Kids/incognito (an audio preference, not
  /// content), but only persists outside incognito under a
  /// loaded identity. Changing the setting mid-overlap —
  /// to off or to another length — aborts the overlap
  /// safely and restores the primary volume.
  Future<void> setCrossfadeSeconds(int seconds) async {
    final sanitized = echoSanitizeCrossfadeSeconds(seconds);
    if (sanitized != _crossfadeSeconds) {
      _abortCrossfade();
      _xfFailedPrimaryEntryId = null;
      _xfFailedNextEntryId = null;
    }
    _crossfadeSeconds = sanitized;
    if (sanitized != 0 && _gapless) {
      // Mutual exclusion: the overlap transition replaces
      // the gapless one, persisted so the next session
      // does not resurrect both.
      _gapless = false;
      final gaplessStore = _gaplessStore;
      final gaplessIdentity = gaplessStore?.identity;
      if (gaplessStore != null && gaplessIdentity != null) {
        _gaplessIdentity = gaplessIdentity;
        _gaplessLoaded = true;
        await gaplessStore.write(
          false,
          identity: gaplessIdentity,
        );
      }
    }
    notifyListeners();
    final store = _crossfadeStore;
    final identity = store?.identity;
    if (store != null && identity != null) {
      _crossfadeIdentity = identity;
      _crossfadeLoaded = true;
      await store.write(sanitized, identity: identity);
    }
  }

  /// Position-tick trigger. Pure eligibility lives in
  /// [echoCrossfadePlan]; this adds the live-surface checks
  /// the plan cannot see (transport intent, needs-resolve,
  /// current track playable, failed-pair suppression).
  void _maybeStartCrossfade() {
    if (_disposed || _xf != null) return;
    if (_crossfadeSeconds == 0) return;
    if (_state != EchoPlaybackState.playing ||
        _transportDesiredPlaying != true ||
        _needsResolve) {
      return;
    }
    final track = current;
    if (track == null ||
        !_manager.isTrackPlayable(track, _profileId)) {
      return;
    }
    // The plan needs the next track's gate/playable state,
    // which depends on which entry is next; resolve that
    // index the same way the plan does, then let the plan
    // re-derive and judge it.
    final int? nextIndex;
    if (_index + 1 < _entries.length) {
      nextIndex = _index + 1;
    } else if (_repeat == EchoRepeatMode.all &&
        !_shuffle &&
        _entries.length > 1) {
      nextIndex = 0;
    } else {
      nextIndex = null;
    }
    if (nextIndex == null) return;
    final nextTrack = _entries[nextIndex].track;
    final plan = echoCrossfadePlan(
      fadeSeconds: _crossfadeSeconds,
      playing: true,
      position: _position,
      duration: _duration,
      rate: rate,
      sleepAtEndOfTrack: _sleepAtEndOfTrack,
      repeat: _repeat,
      shuffle: _shuffle,
      index: _index,
      queueLength: _entries.length,
      nextGated: _gated(nextTrack),
      nextPlayable: _manager.isTrackPlayable(
        nextTrack,
        _profileId,
      ),
    );
    if (plan == null) return;
    final primaryEntryId = _entries[_index].id;
    final nextEntryId = _entries[plan.nextIndex].id;
    if (_xfFailedPrimaryEntryId == primaryEntryId &&
        _xfFailedNextEntryId == nextEntryId) {
      return;
    }
    final session = _CrossfadeSession(
      primary: _backend,
      primaryEntryId: primaryEntryId,
      nextIndex: plan.nextIndex,
      nextEntryId: nextEntryId,
      fadeSeconds: plan.fadeSeconds,
      generation: _generation,
      primaryVolumeFactor: _baseVolumeFactor(track),
      nextVolumeFactor: _baseVolumeFactor(nextTrack),
    );
    _xf = session;
    unawaited(_runCrossfade(session));
  }

  /// Position-tick trigger for the gapless preload. Pure
  /// eligibility lives in [echoGaplessPlan]; this adds the
  /// live-surface checks the plan cannot see, mirroring
  /// [_maybeStartCrossfade].
  void _maybeStartGapless() {
    if (_disposed || _xf != null) return;
    if (!_gapless || _crossfadeSeconds != 0) return;
    if (_state != EchoPlaybackState.playing ||
        _transportDesiredPlaying != true ||
        _needsResolve) {
      return;
    }
    final track = current;
    if (track == null ||
        !_manager.isTrackPlayable(track, _profileId)) {
      return;
    }
    final int? nextIndex;
    if (_index + 1 < _entries.length) {
      nextIndex = _index + 1;
    } else if (_repeat == EchoRepeatMode.all &&
        !_shuffle &&
        _entries.length > 1) {
      nextIndex = 0;
    } else {
      nextIndex = null;
    }
    if (nextIndex == null) return;
    final nextTrack = _entries[nextIndex].track;
    final plan = echoGaplessPlan(
      enabled: _gapless,
      crossfadeSeconds: _crossfadeSeconds,
      playing: true,
      position: _position,
      duration: _duration,
      rate: rate,
      sleepAtEndOfTrack: _sleepAtEndOfTrack,
      repeat: _repeat,
      shuffle: _shuffle,
      index: _index,
      queueLength: _entries.length,
      nextGated: _gated(nextTrack),
      nextPlayable: _manager.isTrackPlayable(
        nextTrack,
        _profileId,
      ),
    );
    if (plan == null) return;
    final primaryEntryId = _entries[_index].id;
    final nextEntryId = _entries[plan.nextIndex].id;
    if (_xfFailedPrimaryEntryId == primaryEntryId &&
        _xfFailedNextEntryId == nextEntryId) {
      return;
    }
    final session = _CrossfadeSession(
      primary: _backend,
      primaryEntryId: primaryEntryId,
      nextIndex: plan.nextIndex,
      nextEntryId: nextEntryId,
      fadeSeconds: 0,
      generation: _generation,
      gapless: true,
      primaryVolumeFactor: _baseVolumeFactor(track),
      nextVolumeFactor: _baseVolumeFactor(nextTrack),
    );
    _xf = session;
    unawaited(_runGapless(session));
  }

  /// Resolve and open the next track paused on the second
  /// backend, armed for the completion swap. The fresh
  /// backend starts at full volume, so only a replay-gain
  /// base below 1.0 is applied before arming; with replay
  /// gain off volume is never touched. Any
  /// failure aborts fail-closed with retry suppression:
  /// secondary stopped, primary keeps playing, and the
  /// ordinary completion advance owns the transition.
  Future<void> _runGapless(_CrossfadeSession session) async {
    final nextTrack = _entries[session.nextIndex].track;
    try {
      final streams = await _manager.resolveStreams(
        nextTrack,
        profileId: _profileId,
      );
      if (!_crossfadeStillValid(session)) {
        _abortCrossfadeSession(session);
        return;
      }
      final secondary =
          _crossfadeBackendFactory?.call() ??
          MediaKitEchoBackend();
      session.secondary = secondary;
      session.secondarySubs.add(
        secondary.position.listen((p) {
          session.secondaryPosition = p;
        }),
      );
      session.secondarySubs.add(
        secondary.duration.listen((d) {
          session.secondaryDuration = d;
        }),
      );
      session.secondarySubs.add(
        secondary.completed.listen((done) {
          if (!done) return;
          // A paused preload completing on its own is a
          // stream that ended before it sounded; the swap
          // still happens at the primary's completion and
          // then advances normally, never sounding twice.
          session.secondaryCompleted = true;
        }),
      );
      Object? lastError;
      var opened = false;
      for (final stream in streams) {
        try {
          await secondary.open(stream).timeout(_openTimeout);
          opened = true;
          break;
        } catch (e) {
          lastError = e;
          if (_xf != session) {
            unawaited(
              secondary.stop().catchError((Object _) {}),
            );
            return;
          }
          if (e is TimeoutException) {
            try {
              await secondary.stop().timeout(_stopTimeout);
            } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in secondary.stop', context: 'echo'); }
            if (!_crossfadeStillValid(session)) {
              _abortCrossfadeSession(session);
              return;
            }
          }
        }
      }
      if (!opened) throw lastError ?? StateError('no stream');
      if (!_crossfadeStillValid(session)) {
        _abortCrossfadeSession(session);
        return;
      }
      // Same EQ chain and rate as the primary before it can
      // sound, exactly like the crossfade arm.
      final chain = _eqSessionDisabled
          ? ''
          : echoEqAfChain(_eqPreset);
      try {
        await secondary.setEqChain(chain).timeout(_playTimeout);
      } catch (_) {
        if (chain.isEmpty) rethrow;
        _eqSessionDisabled = true;
        await secondary.setEqChain('').timeout(_playTimeout);
        try {
          await session.primary.setEqChain('');
        } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in primary.setEqChain', context: 'echo'); }
        if (!_disposed) notifyListeners();
      }
      if (!_crossfadeStillValid(session)) {
        _abortCrossfadeSession(session);
        return;
      }
      await secondary.setRate(rate).timeout(_playTimeout);
      if (session.nextVolumeFactor != 1.0) {
        // Land the incoming base while still paused, so
        // the swap never bursts at full volume.
        await secondary
            .setVolume(session.nextVolumeFactor)
            .timeout(_playTimeout);
      }
      if (!_crossfadeStillValid(session)) {
        _abortCrossfadeSession(session);
        return;
      }
      session.armed = true;
    } catch (_) {
      if (_xf == session) {
        _abortCrossfadeSession(
          session,
          suppressRetry: true,
        );
      }
    }
  }

  /// Primary completion with an armed preload: press play
  /// on the already-open secondary and swap surfaces. The
  /// only latency left is the play press itself — no
  /// resolve, no open. A refused play falls back to the
  /// ordinary advance (fresh resolve) while still playing;
  /// an abort landing during the press (pause, gate,
  /// profile) stops the secondary and never advances over
  /// the surface that replaced it.
  Future<void> _finishGapless(_CrossfadeSession session) async {
    if (_xf != session || session.finishing) return;
    session.finishing = true;
    final secondary = session.secondary;
    if (secondary == null || !_crossfadeStillValid(session)) {
      _abortCrossfadeSession(session, suppressRetry: true);
      unawaited(_advance());
      return;
    }
    try {
      await secondary.play().timeout(_playTimeout);
    } catch (_) {
      if (_xf == session) {
        _abortCrossfadeSession(session, suppressRetry: true);
        unawaited(_advance());
      }
      return;
    }
    if (_xf != session || !_crossfadeStillValid(session)) {
      _abortCrossfadeSession(session, suppressRetry: true);
      return;
    }
    final oldPrimary = session.primary;
    _xf = null;
    for (final sub in session.secondarySubs) {
      unawaited(sub.cancel());
    }
    _backend = secondary;
    _bindBackend(secondary);
    _appliedVolumeFactor = session.nextVolumeFactor;
    _index = session.nextIndex;
    _needsResolve = false;
    _transportDesiredPlaying = true;
    _position = session.secondaryPosition;
    final trackDurationMs =
        _entries[session.nextIndex].track.durationMs;
    _duration = session.secondaryDuration > Duration.zero
        ? session.secondaryDuration
        : (trackDurationMs != null && trackDurationMs > 0
              ? Duration(milliseconds: trackDurationMs)
              : Duration.zero);
    _backendRate = rate;
    _backendSeekTarget = Duration.zero;
    if (_resumeEntryId != currentEntryId) {
      _resumeEntryId = null;
      _resumePosition = Duration.zero;
    }
    _queueChanged();
    _setState(EchoPlaybackState.playing);
    _onTrackStarted?.call(
      _entries[session.nextIndex].track,
      _profileId,
    );
    unawaited(() async {
      try {
        await oldPrimary.stop().timeout(_stopTimeout);
      } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in oldPrimary.stop', context: 'echo'); }
      try {
        await oldPrimary.dispose();
      } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in oldPrimary.dispose', context: 'echo'); }
    }());
    if (session.secondaryCompleted) {
      unawaited(_advance());
    }
  }

  bool _crossfadeStillValid(_CrossfadeSession session) {
    if (_disposed || _xf != session) return false;
    if (session.generation != _generation) return false;
    if (_backend != session.primary) return false;
    if (_state != EchoPlaybackState.playing ||
        _transportDesiredPlaying != true ||
        _needsResolve) {
      return false;
    }
    if (session.gapless) {
      if (!_gapless || _crossfadeSeconds != 0) return false;
    } else if (_crossfadeSeconds != session.fadeSeconds) {
      return false;
    }
    if (_sleepAtEndOfTrack || _repeat == EchoRepeatMode.one) {
      return false;
    }
    if (currentEntryId != session.primaryEntryId) return false;
    if (session.nextIndex < 0 ||
        session.nextIndex >= _entries.length ||
        _entries[session.nextIndex].id != session.nextEntryId) {
      return false;
    }
    final nextTrack = _entries[session.nextIndex].track;
    if (_gated(nextTrack) ||
        !_manager.isTrackPlayable(nextTrack, _profileId)) {
      return false;
    }
    return true;
  }

  /// Resolve, open paused, arm and ramp the incoming track.
  /// Any failure aborts fail-closed: secondary stopped,
  /// primary volume restored, primary keeps playing and the
  /// ordinary completion advance owns the transition.
  Future<void> _runCrossfade(_CrossfadeSession session) async {
    final nextTrack = _entries[session.nextIndex].track;
    try {
      final streams = await _manager.resolveStreams(
        nextTrack,
        profileId: _profileId,
      );
      if (!_crossfadeStillValid(session)) {
        _abortCrossfadeSession(session);
        return;
      }
      // The second backend is created only now: the overlap
      // really triggered and the next stream resolved.
      final secondary =
          _crossfadeBackendFactory?.call() ??
          MediaKitEchoBackend();
      session.secondary = secondary;
      session.secondarySubs.add(
        secondary.position.listen((p) {
          session.secondaryPosition = p;
        }),
      );
      session.secondarySubs.add(
        secondary.duration.listen((d) {
          session.secondaryDuration = d;
        }),
      );
      session.secondarySubs.add(
        secondary.completed.listen((done) {
          if (!done) return;
          session.secondaryCompleted = true;
          // A very short incoming track can end inside the
          // ramp: finish the swap now instead of ramping
          // into silence, then advance normally.
          if (session.ramping && _xf == session) {
            unawaited(_finishCrossfade(session));
          }
        }),
      );
      Object? lastError;
      var opened = false;
      for (final stream in streams) {
        try {
          await secondary.open(stream).timeout(_openTimeout);
          opened = true;
          break;
        } catch (e) {
          lastError = e;
          if (_xf != session) {
            // Aborted during the open: it loads paused, and
            // this stop clears a late landing.
            unawaited(
              secondary.stop().catchError((Object _) {}),
            );
            return;
          }
          if (e is TimeoutException) {
            try {
              await secondary.stop().timeout(_stopTimeout);
            } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in secondary.stop', context: 'echo'); }
            if (!_crossfadeStillValid(session)) {
              _abortCrossfadeSession(session);
              return;
            }
          }
        }
      }
      if (!opened) throw lastError ?? StateError('no stream');
      if (!_crossfadeStillValid(session)) {
        _abortCrossfadeSession(session);
        return;
      }
      // Same EQ chain and rate as the primary, volume zero,
      // all before the play press so the incoming track can
      // never burst in at full volume or the wrong rate.
      final chain = _eqSessionDisabled
          ? ''
          : echoEqAfChain(_eqPreset);
      try {
        await secondary.setEqChain(chain).timeout(_playTimeout);
      } catch (_) {
        if (chain.isEmpty) rethrow;
        // The Player v2 / Echo EQ fail-closed pattern: a
        // refused chain disables EQ for the session and the
        // plain chain is re-applied on both backends.
        _eqSessionDisabled = true;
        await secondary.setEqChain('').timeout(_playTimeout);
        try {
          await session.primary.setEqChain('');
        } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in primary.setEqChain', context: 'echo'); }
        if (!_disposed) notifyListeners();
      }
      if (!_crossfadeStillValid(session)) {
        _abortCrossfadeSession(session);
        return;
      }
      await secondary.setRate(rate).timeout(_playTimeout);
      await secondary.setVolume(0).timeout(_playTimeout);
      // Rechecked immediately before the play press, like
      // _playCurrent: gate close, profile switch, pause or
      // a setting change during resolve/open must not start
      // the incoming track sounding.
      if (!_crossfadeStillValid(session)) {
        _abortCrossfadeSession(session);
        return;
      }
      await secondary.play().timeout(_playTimeout);
      if (!_crossfadeStillValid(session)) {
        _abortCrossfadeSession(session);
        return;
      }
      // Ramp what is actually left: resolve/open latency ate
      // into the fade window, so the wall-clock ramp is the
      // smaller of the chosen fade and the primary's
      // remaining wall-clock time. Too little left means
      // the ordinary advance is more honest than a stub
      // overlap.
      final remainingWall =
          (_duration - _position).inMicroseconds /
          rate /
          Duration.microsecondsPerSecond;
      final rampSeconds = remainingWall < session.fadeSeconds
          ? remainingWall
          : session.fadeSeconds.toDouble();
      if (rampSeconds < 0.5) {
        _abortCrossfadeSession(
          session,
          suppressRetry: true,
        );
        return;
      }
      session.ramping = true;
      session.volumeTouched = true;
      session.rampSteps = (rampSeconds * 10).ceil();
      session.rampTimer = Timer.periodic(
        const Duration(milliseconds: 100),
        (_) => _crossfadeTick(session),
      );
    } catch (_) {
      if (_xf == session) {
        _abortCrossfadeSession(
          session,
          suppressRetry: true,
        );
      }
    }
  }

  void _crossfadeTick(_CrossfadeSession session) {
    if (_xf != session || _disposed) return;
    session.rampStep++;
    if (session.rampStep >= session.rampSteps) {
      unawaited(_finishCrossfade(session));
      return;
    }
    final gains = echoCrossfadeGains(
      session.rampStep / session.rampSteps,
    );
    final secondary = session.secondary;
    if (secondary == null) return;
    unawaited(
      session.primary
          .setVolume(gains.out * session.primaryVolumeFactor)
          .catchError(
        (Object _) {
          if (_xf == session) {
            _abortCrossfadeSession(
          session,
          suppressRetry: true,
        );
          }
        },
      ),
    );
    unawaited(
      secondary
          .setVolume(gains.into * session.nextVolumeFactor)
          .catchError((Object _) {
        if (_xf == session) {
          _abortCrossfadeSession(
          session,
          suppressRetry: true,
        );
        }
      }),
    );
  }

  /// End of the ramp: the secondary becomes the primary.
  /// Index, queue snapshot, publish and history move
  /// together; the old primary is stopped and disposed;
  /// subscriptions rebind to the new backend (stale events
  /// from the old one are ignored by identity in
  /// [_bindBackend]).
  Future<void> _finishCrossfade(_CrossfadeSession session) async {
    if (_xf != session || session.finishing) return;
    session.finishing = true;
    session.rampTimer?.cancel();
    session.rampTimer = null;
    final secondary = session.secondary;
    if (secondary == null || !_crossfadeStillValid(session)) {
      _abortCrossfadeSession(
          session,
          suppressRetry: true,
        );
      return;
    }
    try {
      await secondary
          .setVolume(session.nextVolumeFactor)
          .timeout(_playTimeout);
    } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in timeout', context: 'echo'); }
    if (_xf != session || !_crossfadeStillValid(session)) {
      _abortCrossfadeSession(
          session,
          suppressRetry: true,
        );
      return;
    }
    final oldPrimary = session.primary;
    _xf = null;
    for (final sub in session.secondarySubs) {
      unawaited(sub.cancel());
    }
    _backend = secondary;
    _bindBackend(secondary);
    _appliedVolumeFactor = session.nextVolumeFactor;
    _index = session.nextIndex;
    _needsResolve = false;
    _transportDesiredPlaying = true;
    final rampElapsed = Duration(
      milliseconds: session.rampStep * 100,
    );
    final estimated = Duration(
      microseconds: (rampElapsed.inMicroseconds * rate).round(),
    );
    _position = session.secondaryPosition > estimated
        ? session.secondaryPosition
        : estimated;
    final trackDurationMs =
        _entries[session.nextIndex].track.durationMs;
    _duration = session.secondaryDuration > Duration.zero
        ? session.secondaryDuration
        : (trackDurationMs != null && trackDurationMs > 0
              ? Duration(milliseconds: trackDurationMs)
              : Duration.zero);
    _backendRate = rate;
    _backendSeekTarget = Duration.zero;
    if (_resumeEntryId != currentEntryId) {
      _resumeEntryId = null;
      _resumePosition = Duration.zero;
    }
    _queueChanged();
    _setState(EchoPlaybackState.playing);
    _onTrackStarted?.call(
      _entries[session.nextIndex].track,
      _profileId,
    );
    unawaited(() async {
      try {
        await oldPrimary.stop().timeout(_stopTimeout);
      } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in oldPrimary.stop', context: 'echo'); }
      try {
        await oldPrimary.dispose();
      } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in oldPrimary.dispose', context: 'echo'); }
    }());
    if (session.secondaryCompleted) {
      unawaited(_advance());
    }
  }

  /// Fail-closed abort: cancel the ramp, stop and dispose
  /// the secondary, restore the primary volume to its
  /// captured base factor (exactly 1.0 with replay gain
  /// off). No-op when no overlap is in flight, so every
  /// transport/queue/gate path can call it unconditionally.
  /// After a completed swap [_xf] is already null, so an
  /// abort can never stop the track that just took over.
  void _abortCrossfade({
    bool suppressRetry = false,
    bool restoreVolume = true,
  }) {
    final session = _xf;
    if (session == null) return;
    _abortCrossfadeSession(
      session,
      suppressRetry: suppressRetry,
      restoreVolume: restoreVolume,
    );
  }

  void _abortCrossfadeSession(
    _CrossfadeSession session, {
    bool suppressRetry = false,
    bool restoreVolume = true,
  }) {
    if (_xf != session) return;
    _xf = null;
    session.rampTimer?.cancel();
    session.rampTimer = null;
    for (final sub in session.secondarySubs) {
      unawaited(sub.cancel());
    }
    if (suppressRetry) {
      _xfFailedPrimaryEntryId = session.primaryEntryId;
      _xfFailedNextEntryId = session.nextEntryId;
    }
    final secondary = session.secondary;
    if (secondary != null && !session.secondaryTornDown) {
      session.secondaryTornDown = true;
      unawaited(() async {
        try {
          await secondary.stop().timeout(_stopTimeout);
        } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in secondary.stop', context: 'echo'); }
        try {
          await secondary.dispose();
        } catch (e) { ErrorReporting.warning('swallowed ${e.runtimeType} in secondary.dispose', context: 'echo'); }
      }());
    }
    if (restoreVolume && session.volumeTouched && !_disposed) {
      if (session.primary == _backend) {
        _appliedVolumeFactor = session.primaryVolumeFactor;
      }
      unawaited(
        session.primary
            .setVolume(session.primaryVolumeFactor)
            .catchError((Object _) {}),
      );
    }
  }

  /// Whether a sleep timer is armed, timed or end-of-track.
  bool get sleepTimerActive =>
      _sleepArmedAtElapsed != null || _sleepAtEndOfTrack;

  /// Armed to stop when the current track finishes instead
  /// of advancing (repeat-one included: sleep wins).
  bool get sleepAtEndOfTrack => _sleepAtEndOfTrack;

  /// Time left on a timed sleep timer; null when off or
  /// armed for end-of-track. Derived from monotonic elapsed
  /// time since arming, so a wall-clock jump cannot move
  /// it. Never negative, never longer than the armed total
  /// before rounding, and rounded up to whole seconds so
  /// a freshly armed 15 minutes reads 15:00, not 14:59,
  /// until a full second passes.
  Duration? get sleepTimerRemaining {
    final armedAt = _sleepArmedAtElapsed;
    final total = _sleepTotal;
    if (armedAt == null || total == null) return null;
    var remaining = total - (_monotonicElapsed() - armedAt);
    if (remaining <= Duration.zero) return Duration.zero;
    // A monotonic source never runs backwards; clamp anyway
    // so the countdown can never read longer than armed.
    if (remaining > total) remaining = total;
    return Duration(
      seconds: (remaining.inMilliseconds + 999) ~/ 1000,
    );
  }

  /// The armed timed duration, so surfaces can mark the
  /// chosen option; null when off or end-of-track.
  Duration? get sleepTimerTotal => _sleepTotal;

  /// Unique id of the current queue entry occurrence, so
  /// surfaces can key per-track state (slider drag) to
  /// this occurrence even when the same track is queued
  /// twice. Null with no current entry.
  int? get currentEntryId =>
      _index >= 0 && _index < _entries.length ? _entries[_index].id : null;

  /// True while the newest transport intent wants playing
  /// — including a resume still in flight, whose published
  /// state is still paused. Surfaces show the pause
  /// affordance for it, and toggle pauses it.
  bool get transportWantsPlaying => _transportDesiredPlaying == true;
  bool get needsResolve => _needsResolve;
  int get hiddenCount => _hidden.length;
  bool get hasNext =>
      _entries.isNotEmpty &&
      (_index + 1 < _entries.length || _repeat == EchoRepeatMode.all);
  bool get hasPrevious => _entries.isNotEmpty && _index > 0;

  bool get _gateClosed => !_manager.identityLoaded;

  /// Gated for queue visibility: unknown-explicit before
  /// identity loads only (privacy fail-closed). Explicit
  /// and adult-signal tracks are never hidden — no age
  /// gate (owner removed it 20 Dec). Catalog
  /// tracks are not hidden here — no catalog-reopen event
  /// would restore them — but [_playable] refuses them
  /// while the catalog is unavailable, so they still
  /// never play or publish as resolving.
  bool _gated(EchoTrack track) =>
      track.explicitUnknown && _gateClosed;

  /// Any hidden gated entry at all — at the head of the
  /// queue (anchored before every visible entry), in the
  /// middle (already passed in play order) or upcoming —
  /// must survive the visible queue ending (fix4
  /// MEDIUM-5). fix3 preserved only upcoming hidden
  /// entries, so next/completion at the visible end routed
  /// through stop() and erased a head or middle hidden
  /// track the gate was only hiding. While [_hidden] is
  /// non-empty the end of the visible queue is never a
  /// stop()-clears-everything.
  bool get _preserveHiddenAtEnd => _hidden.isNotEmpty;

  /// The visible queue ended while hidden gated entries
  /// exist: stop the backend and land paused
  /// on the last visible entry, preserving the visible
  /// queue, the hidden entries and the persisted snapshot
  /// whole — never the stop()-clears-everything path, which
  /// would erase the hidden tracks the gate is only
  /// hiding, not deleting (fix3 MEDIUM-5).
  Future<void> _endVisiblePreservingHidden() async {
    final owner = _invalidateBackend();
    _needsResolve = true;
    _position = Duration.zero;
    _duration = Duration.zero;
    _queueChanged();
    _transportDesiredPlaying = false;
    _setState(EchoPlaybackState.paused);
    await _stopBackend(owner: owner);
  }

  /// Starts [track] as the only visible entry while hidden
  /// gated entries exist (fix3 MEDIUM-5): play-next/add on
  /// an all-gated queue must not route through playQueue,
  /// which clears the hidden entries and overwrites their
  /// persisted snapshot. The hidden entries keep their
  /// anchors and merge back into the snapshot; reopening
  /// the gate restores them around the new track.
  Future<void> _startPreservingHidden(EchoTrack track) async {
    if (_hidden.length >= echoMaxQueueTracks) return;
    final entry = _entry(track);
    _entries = List.unmodifiable([entry]);
    _sourceOrder = [entry.id];
    _index = 0;
    _needsResolve = false;
    activeInstance = this;
    _profileId ??= _manager.currentProfileId;
    _viewerIdentity ??= _manager.currentViewerIdentity;
    _queueChanged();
    await _playCurrent();
  }

  /// Play order with hidden gated entries merged back at
  /// their anchors: what gets persisted, so a mutation
  /// while gated never overwrites the hidden snapshot.
  List<_QueueEntry> _mergedEntries() {
    if (_hidden.isEmpty) return _entries;
    final out = <_QueueEntry>[];
    void addAnchored(int? anchorId) {
      for (final hidden in _hidden) {
        if (hidden.playAfterId == anchorId) out.add(hidden.entry);
      }
    }

    addAnchored(null);
    for (final entry in _entries) {
      out.add(entry);
      addAnchored(entry.id);
    }
    // Anchor entry gone without re-anchoring (defensive):
    // preserve the hidden entry at the end rather than
    // dropping it from the persisted snapshot.
    final placed = {for (final entry in out) entry.id};
    for (final hidden in _hidden) {
      if (!placed.contains(hidden.entry.id)) out.add(hidden.entry);
    }
    return out;
  }

  /// Source order (entry ids) with hidden entries merged
  /// back at their source anchors.
  List<int> _mergedSourceIds() {
    if (_hidden.isEmpty) return _sourceOrder;
    final byId = {for (final hidden in _hidden) hidden.entry.id: hidden};
    final out = <int>[];
    void addAnchored(int? anchorId) {
      for (final id in _hiddenSourceOrder) {
        if (byId[id]?.sourceAfterId == anchorId) out.add(id);
      }
    }

    addAnchored(null);
    for (final id in _sourceOrder) {
      out.add(id);
      addAnchored(id);
    }
    final placed = out.toSet();
    for (final id in _hiddenSourceOrder) {
      if (!placed.contains(id)) out.add(id);
    }
    return out;
  }

  void _queueChanged() {
    final merged = _mergedEntries();
    final position = <int, int>{
      for (var i = 0; i < merged.length; i++) merged[i].id: i,
    };
    final currentId =
        _index >= 0 && _index < _entries.length ? _entries[_index].id : null;
    _onQueueChanged?.call(
      List.unmodifiable([for (final entry in merged) entry.track]),
      currentId == null ? (merged.isEmpty ? -1 : 0) : position[currentId]!,
      _shuffle,
      _repeat,
      List.unmodifiable([
        for (final id in _mergedSourceIds())
          if (position.containsKey(id)) position[id]!,
      ]),
      _profileId,
    );
  }

  /// After visible entries are dropped, hidden anchors that
  /// pointed at a dropped entry move to the nearest
  /// surviving predecessor, so the hidden entry keeps its
  /// approximate place instead of jumping to an end.
  void _reanchorHidden({
    required List<_QueueEntry> oldEntries,
    required List<int> oldSource,
  }) {
    if (_hidden.isEmpty) return;
    final live = {for (final entry in _entries) entry.id};
    int? predecessor(List<int> order, int? anchorId) {
      if (anchorId == null || live.contains(anchorId)) return anchorId;
      final at = order.indexOf(anchorId);
      for (var i = at - 1; i >= 0; i--) {
        if (live.contains(order[i])) return order[i];
      }
      return null;
    }

    final oldIds = [for (final entry in oldEntries) entry.id];
    for (final hidden in _hidden) {
      hidden.playAfterId = predecessor(oldIds, hidden.playAfterId);
      hidden.sourceAfterId = predecessor(oldSource, hidden.sourceAfterId);
    }
  }

  /// The opened stream is live radio: seek is inert.
  bool get isLive => _isLive;

  void _setState(EchoPlaybackState state) {
    _state = state;
    _publish();
    if (!_disposed) notifyListeners();
  }

  void _publish() {
    if (_disposed) return;
    _onPublish?.call(current, _state);
    publishHook?.call(current, _state);
  }

  /// EA3: re-publish the current track/state to the shared
  /// media session without a state transition — seek, rate,
  /// shuffle/repeat and queue edits change what the
  /// lockscreen/notification must show (position, speed,
  /// modes, queue index) while the state itself stays put.
  void republishMediaSession() => _publish();

  _QueueEntry _entry(EchoTrack track) => _QueueEntry(_nextEntryId++, track);

  /// Caps [tracks] to the queue limit by windowing around
  /// [startIndex], so the chosen track is always inside the
  /// window and keeps its identity as current — never a
  /// RangeError or a silently different track when the list
  /// is longer than the cap (MEDIUM-4).
  ({List<EchoTrack> tracks, int index}) _cappedWindow(
    List<EchoTrack> tracks,
    int startIndex,
  ) {
    if (tracks.length <= echoMaxQueueTracks) {
      return (tracks: tracks, index: startIndex);
    }
    final start = (startIndex - echoMaxQueueTracks ~/ 2).clamp(
      0,
      tracks.length - echoMaxQueueTracks,
    );
    return (
      tracks: tracks.sublist(start, start + echoMaxQueueTracks),
      index: startIndex - start,
    );
  }

  /// Arms a timed sleep timer. Only a positive, bounded
  /// duration is accepted (the UI offers
  /// [echoSleepTimerMinutes]); anything else is refused and
  /// the current timer kept. Re-arming replaces the old
  /// timer outright — the superseded callback can never
  /// fire into the new intent.
  bool setSleepTimer(Duration duration) {
    if (_disposed ||
        duration <= Duration.zero ||
        duration > const Duration(hours: 12)) {
      return false;
    }
    final intent = ++_sleepIntent;
    _sleepTimer?.cancel();
    _sleepTicker?.cancel();
    _sleepAtEndOfTrack = false;
    _sleepTotal = duration;
    _sleepArmedAtElapsed = _monotonicElapsed();
    _sleepTimer = Timer(
      duration,
      () => unawaited(_sleepExpired(intent)),
    );
    // Remaining-time republication only; the deadline timer
    // above is the one that acts. A paused queue produces
    // no position ticks, so without this the countdown
    // would freeze on screen while still running.
    _sleepTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_disposed && intent == _sleepIntent) notifyListeners();
    });
    notifyListeners();
    return true;
  }

  /// Arms the sleep timer for the end of the track now
  /// playing: when it finishes, playback stops paused on
  /// the same queue entry instead of advancing — repeat-one
  /// and repeat-all included. A manual next/previous/jump
  /// keeps it armed for the track the listener chose; only
  /// a natural completion, switching it off, a manual stop,
  /// a gate/context close or dispose disarms it.
  void setSleepAtEndOfTrack() {
    if (_disposed) return;
    // Sleep wins over overlap: arming end-of-track during
    // a ramp aborts it, so the timer applies to the track
    // the listener armed it on, not the incoming one.
    _abortCrossfade();
    _sleepIntent++;
    _sleepTimer?.cancel();
    _sleepTicker?.cancel();
    _sleepTimer = null;
    _sleepTicker = null;
    _sleepArmedAtElapsed = null;
    _sleepTotal = null;
    _sleepAtEndOfTrack = true;
    notifyListeners();
  }

  /// Switches the sleep timer off. Clean and immediate: the
  /// queued callback is superseded, so a timer cancelled in
  /// the same moment it would fire never acts.
  void cancelSleepTimer() {
    if (!sleepTimerActive) return;
    _disarmSleepTimer();
    if (!_disposed) notifyListeners();
  }

  /// Disarms without publishing; callers that publish a
  /// state change right after (stop, gate close, dispose)
  /// use this so listeners see one coherent change.
  void _disarmSleepTimer() {
    _sleepIntent++;
    _sleepTimer?.cancel();
    _sleepTicker?.cancel();
    _sleepTimer = null;
    _sleepTicker = null;
    _sleepArmedAtElapsed = null;
    _sleepTotal = null;
    _sleepAtEndOfTrack = false;
  }

  /// Timed expiry: pause cleanly, never stop-and-clear.
  /// The queue, its index and the playback position stay;
  /// the backend is stopped (bounded, owner-only) and the
  /// next manual resume re-resolves fresh and seeks back
  /// to the kept position. Nothing autoplays or resurrects:
  /// an idle/error surface just disarms, and a resolve or
  /// resume in flight is superseded through the same
  /// generation/intent invalidation as a pause-cancel, so
  /// its late landing re-asserts paused instead of
  /// sounding over the expiry.
  Future<void> _sleepExpired(int intent) async {
    if (_disposed || intent != _sleepIntent) return;
    _disarmSleepTimer();
    final track = current;
    if (track == null ||
        _state == EchoPlaybackState.idle ||
        _state == EchoPlaybackState.error) {
      notifyListeners();
      return;
    }
    // Capture the listener's newest position intent, in
    // order: a seek still in flight (its landing after
    // this expiry must not be forgotten), the position
    // already saved for this same entry (a re-arm after
    // an earlier expiry, whose backend stop reset the
    // position stream to 0), then the live position.
    final entryId = currentEntryId;
    final saved = (_resumeEntryId != null && _resumeEntryId == entryId)
        ? _resumePosition
        : null;
    _resumeEntryId = entryId;
    _resumePosition = _pendingSeekTarget ?? saved ?? _position;
    _position = _resumePosition;
    final owner = _invalidateBackend();
    _needsResolve = true;
    _transportDesiredPlaying = false;
    _setState(EchoPlaybackState.paused);
    await _stopBackend(owner: owner);
  }

  /// Loads the current identity's persisted rate when it
  /// differs from the identity the live rate belongs to —
  /// session start, profile/account switch, or the first
  /// identity load landing after construction. Incognito
  /// reads nothing: the live session rate is kept and only
  /// the identity bookkeeping moves, so leaving incognito
  /// does not silently replace the session choice. An
  /// unloaded identity or a corrupt/out-of-range stored
  /// value falls back to 1x, fail-safe.
  void _ensureRateForIdentity({bool applyToBackend = true}) {
    final store = _rateStore;
    if (store == null || _disposed) return;
    final identity = store.identity;
    if (_rateLoaded &&
        identity == _rateIdentity &&
        _adoptPendingRate == null) {
      return;
    }
    if (identity == _rateIdentity &&
        _adoptPendingRate != null &&
        !applyToBackend) {
      // Adopt-pending for this identity: the caller confirms
      // it at the one safe moment — after the fresh open in
      // _playCurrent, or awaited before a bare play press /
      // restart seek — never by poking the outgoing backend.
      return;
    }
    final identityChanged = identity != _rateIdentity;
    _rateIdentity = identity;
    if (store.incognitoOn) {
      // Not loaded: if the identity switched under
      // incognito, leaving incognito must still load the
      // new identity's persisted rate instead of keeping
      // the previous identity's session rate. A rate the
      // listener explicitly chooses under incognito marks
      // itself loaded in _captureRatePersist, so that
      // session choice survives leaving incognito.
      if (identityChanged && _adoptPendingRate != null) {
        // An adopt-pending rate belongs to the identity it
        // was loaded for and was never confirmed or chosen
        // as a session rate: it must not win over the
        // switched-in identity, neither as the incognito
        // session rate nor — through the adopt-pending
        // early return above, once _rateIdentity has moved
        // — after incognito ends. Discard it (and any
        // unconfirmed override of it) back to the session
        // default; leaving incognito then loads the new
        // identity's rate. The same identity keeping its
        // adopt-pending rate across incognito is untouched.
        // A listener override of this adopt that already
        // landed (and persisted once, for the identity it
        // was chosen under) is the session rate, not part
        // of the unconfirmed adopt: keep it. Anything else
        // still in flight is unconfirmed and is discarded
        // back to the session default.
        final confirmedChoice =
            _confirmedUserRateIntent == _rateIntent;
        // The session rate that replaces the adopt is
        // desired, not confirmed: protect it until its
        // re-assertion / next confirm lands (re-review-4).
        _protectedSessionRate =
            confirmedChoice ? _confirmedUserRate : 1.0;
        _protectedAwaitingOpen =
            _adoptAwaitingOpen ||
            _needsResolve ||
            _state == EchoPlaybackState.resolving ||
            _state == EchoPlaybackState.idle ||
            _state == EchoPlaybackState.error;
        _adoptPendingRate = null;
        _adoptAwaitingOpen = false;
        // Already persisted once at confirmation (or never
        // captured): no write may follow the switch, least
        // of all under incognito or for the new identity.
        _ratePersistIdentity = null;
        _cycleTarget = null;
        // Supersede every rate call still in flight — the
        // hanging adopt confirm above all. Without this
        // bump its late landing still reads as the newest
        // intent and settles over the session rate on the
        // sounding incognito track (re-review-3 MEDIUM);
        // superseded, it re-asserts the session rate below
        // instead of overwriting it.
        _rateIntent++;
        _rate = _protectedSessionRate!;
        _pendingRateTarget = _rate;
        notifyListeners();
      }
      _rateLoaded = false;
      return;
    }
    _rateLoaded = true;
    _adoptRate(
      identity == null ? 1.0 : (store.read() ?? 1.0),
      applyToBackend: applyToBackend,
    );
  }

  /// Adopts a loaded rate as the live preference without
  /// persisting it back. Supersedes any in-flight user
  /// rate intent, and reaches the backend through the same
  /// tracked path as a user setRate when a track is loaded;
  /// otherwise it stays adopt-pending until the next fresh
  /// open confirms it. A stale intent landing while it is
  /// awaiting that open is held, not re-asserted into the
  /// stopped backend (review 21:15 R1).
  void _adoptRate(double rate, {bool applyToBackend = true}) {
    _cycleTarget = null;
    _ratePersistIdentity = null;
    // The target identity's adopted rate replaces any
    // discard-protected session rate (leaving incognito).
    _protectedSessionRate = null;
    _protectedAwaitingOpen = false;
    _adoptPendingRate = rate;
    _adoptAwaitingOpen = true;
    final intent = ++_rateIntent;
    _pendingRateTarget = rate;
    // A fresh resolve re-applies the rate after its open,
    // so adopting for one must not poke the outgoing /
    // stopped backend first: a refused poke would revert
    // the adopted identity rate before the open lands.
    final loaded =
        applyToBackend &&
        !_needsResolve &&
        (_state == EchoPlaybackState.playing ||
            _state == EchoPlaybackState.paused ||
            _state == EchoPlaybackState.resolving);
    if (!loaded) {
      _rate = rate;
      if (_rateInFlight == 0) _pendingRateTarget = null;
      notifyListeners();
      return;
    }
    _adoptAwaitingOpen = false;
    if (rate == _rate &&
        rate == _backendRate &&
        _rateInFlight == 0) {
      // Already the rate actually landed on the loaded
      // backend: confirmed, nothing to poke.
      _pendingRateTarget = null;
      _adoptPendingRate = null;
      notifyListeners();
      return;
    }
    unawaited(_applyRate(rate, intent));
  }

  /// Captures the identity a user-chosen rate belongs to.
  /// Under incognito or an unloaded identity the choice is
  /// session-only and nothing is captured to write.
  void _captureRatePersist() {
    final store = _rateStore;
    _ratePersistIdentity = (store == null || store.incognitoOn)
        ? null
        : store.identity;
    if (store != null) _rateIdentity = store.identity;
    _rateLoaded = true;
  }

  /// Persists a rate the backend (or the not-loaded path)
  /// has confirmed. The store rechecks identity and
  /// incognito at write time, so a flip between the tap
  /// and the confirmation refuses the write.
  void _persistConfirmedRate(double rate) {
    final store = _rateStore;
    final identity = _ratePersistIdentity;
    if (store == null || identity == null) return;
    // One confirmed choice, one write: clear the captured
    // identity as the write is issued, so a later settle
    // (re-assertion, fresh-open re-apply) does not persist
    // the same choice again. The store still rechecks
    // identity and incognito at write time.
    _ratePersistIdentity = null;
    unawaited(store.write(rate, identity: identity));
  }

  /// Awaits backend confirmation of the unconfirmed rate
  /// — an adopt-pending identity rate, or the protected
  /// session rate a discard left behind — (or of a user
  /// rate that superseded it while confirming) before
  /// anything sounds. Returns true when nothing is
  /// unconfirmed, under incognito with no protected rate
  /// (session rate, nothing read), or the newest desired
  /// rate landed; false when the backend refused or timed
  /// out — the rate stays pending for the next
  /// open/resume/next retry, and the caller must not play
  /// or seek at the stale rate (review 21:15 R2/R3,
  /// re-review-4). A user override that itself fails falls
  /// back to confirming the pending rate, so a failed
  /// override never sounds the stale rate either.
  Future<bool> _confirmUnconfirmedRate() async {
    if (_adoptPendingRate == null &&
        _protectedSessionRate == null) {
      return true;
    }
    if (_protectedSessionRate == null &&
        (_rateStore?.incognitoOn ?? false)) {
      return true;
    }
    // The surface this confirm owns: a next / restore /
    // pause-cancel / profile switch superseding it owns
    // the backend instead, and this confirm must not
    // retry the new desired rate over that surface (it
    // would consume the re-assertion's landing and press
    // down the settle handler's honest pause).
    final generation = _generation;
    final entryId = currentEntryId;
    _rateConfirmInFlight++;
    try {
      for (var attempt = 0; attempt < 3; attempt++) {
        final desired =
            _pendingRateTarget ??
            _protectedSessionRate ??
            _adoptPendingRate ??
            _rate;
        final intent = _rateIntent;
        _adoptAwaitingOpen = false;
        _protectedAwaitingOpen = false;
        final applied =
            await _applyRate(desired, intent) ==
                _RateApplyOutcome.landed &&
            intent == _rateIntent;
        if (_disposed) return false;
        if (applied) return true;
        if (_adoptPendingRate == null &&
            _protectedSessionRate == null) {
          return true;
        }
        if (generation != _generation ||
            entryId != currentEntryId) {
          return false;
        }
        final nowDesired =
            _pendingRateTarget ??
            _protectedSessionRate ??
            _adoptPendingRate ??
            _rate;
        if (intent == _rateIntent && nowDesired == desired) {
          return false;
        }
      }
      return false;
    } finally {
      _rateConfirmInFlight--;
      // A superseded confirm pressed down the settle
      // handler's honest pause while it was in flight
      // (the refused re-assertion of a discard-protected
      // rate above all). If it leaves the current surface
      // sounding at the stale rate with the desired rate
      // still pending and no rate call left to settle or
      // time out, pause honestly now, position kept; a
      // replacement sounding at the desired rate, or a
      // caller that still owns this surface, is untouched.
      final pending =
          _protectedSessionRate ??
          ((_rateStore?.incognitoOn ?? false)
              ? null
              : _adoptPendingRate);
      if (!_disposed &&
          (generation != _generation ||
              entryId != currentEntryId) &&
          pending != null &&
          _backendRate != pending &&
          _rateInFlight == 0 &&
          _rateConfirmInFlight == 0 &&
          _state == EchoPlaybackState.playing &&
          _transportDesiredPlaying == true) {
        final currentEntry = currentEntryId;
        if (currentEntry != null &&
            _position > Duration.zero) {
          _resumeEntryId = currentEntry;
          _resumePosition = _position;
        }
        unawaited(
          _pauseForUnconfirmedRate(generation: _generation),
        );
      }
    }
  }

  /// Honest silence when the identity rate could not be
  /// confirmed: land paused, needs-resolve, queue and
  /// index whole, backend stopped as owner. The
  /// adopt-pending rate stays for the resume/next retry,
  /// which re-resolves and confirms after its open; a
  /// sleep-kept position for this entry is not consumed.
  Future<void> _pauseForUnconfirmedRate({
    required int generation,
  }) async {
    if (_disposed || generation != _generation) return;
    final owner = _invalidateBackend();
    _needsResolve = true;
    // The pending rate now waits for the retry's fresh
    // open: a stale rate landing in the meantime is held,
    // never treated as confirmation on the stopped backend.
    if (_adoptPendingRate != null) _adoptAwaitingOpen = true;
    if (_protectedSessionRate != null) {
      _protectedAwaitingOpen = true;
    }
    _transportDesiredPlaying = false;
    _setState(EchoPlaybackState.paused);
    await _stopBackend(owner: owner);
  }

  /// Previous-restart / bare-seek variant: the track is
  /// loaded, so pause it in place instead of resolving
  /// fresh — the retry confirms the rate on this backend
  /// before the seek or play press. The position is kept
  /// for the resume if the pause itself has to stop.
  Future<void> _pauseLoadedForUnconfirmedRate() async {
    if (_disposed) return;
    if (_state == EchoPlaybackState.paused) {
      _transportDesiredPlaying = false;
      notifyListeners();
      return;
    }
    if (_state != EchoPlaybackState.playing) return;
    final entryId = currentEntryId;
    final position = _position;
    final intent = ++_transportIntent;
    _transportDesiredPlaying = false;
    final generation = _generation;
    _setState(EchoPlaybackState.paused);
    await _applyTransport(
      playing: false,
      intent: intent,
      generation: generation,
      primary: true,
    );
    // Only a pause that had to stop into needs-resolve
    // needs the position kept for the fresh resume; a
    // loaded pause keeps it in the backend, and saving it
    // here would resurrect it after a restart seek.
    if (_needsResolve &&
        entryId != null &&
        entryId == currentEntryId &&
        position > Duration.zero) {
      _resumeEntryId = entryId;
      _resumePosition = position;
    }
  }

  /// Plays [queue] starting at [startIndex]. Rapid track
  /// changes are generation-guarded: a resolve that lands
  /// after a newer play/stop is discarded, never opened.
  /// The queue is CLAIMED synchronously, before any await:
  /// a stop or a newer playQueue landing while the previous
  /// player is still stopping wins, and this call then
  /// aborts instead of resurrecting its queue afterwards
  /// (R78 review).
  /// Explicit tracks are gated here too (MEDIUM-5): a gated
  /// chosen track refuses the whole play, and gated upcoming
  /// tracks are dropped from the queue instead of surfacing
  /// in the queue UI or failing at resolve time.
  Future<void> playQueue(List<EchoTrack> queue, int startIndex) async {
    if (queue.isEmpty || startIndex < 0 || startIndex >= queue.length) {
      return;
    }
    final profileId = _manager.currentProfileId;
    final viewerIdentity = _manager.currentViewerIdentity;
    // Gate BEFORE the claim publishes anything: a track the
    // current context may not play (explicit while shut,
    // unknown for Kids, catalog while guest, extension
    // inactive) must never reach the notification/session
    // or the mini-bar, not even as a resolving title that
    // errors a moment later (R78 review LOW). The error
    // publishes with no track attached. A gated chosen
    // track while something is already playing/paused
    // refuses without disturbing that playback instead
    // (MEDIUM-5): the tap was on a track the gate hides,
    // not a request to stop the current one.
    if (!_manager.isTrackPlayable(
      queue[startIndex],
      profileId,
      viewerIdentity: viewerIdentity,
    )) {
      if (_gated(queue[startIndex]) && current != null) return;
      final claim = _invalidateBackend();
      _entries = const [];
      _sourceOrder = const [];
      _hidden = const [];
      _hiddenSourceOrder = const [];
      _index = -1;
      _profileId = null;
      _viewerIdentity = null;
      _isLive = false;
      _needsResolve = false;
      _position = Duration.zero;
      _duration = Duration.zero;
      final other = activeInstance;
      activeInstance = this;
      _setState(EchoPlaybackState.error);
      if (other != null && other != this) await other.stop();
      if (claim != _generation || _disposed) return;
      await _stopBackend(owner: claim);
      if (claim == _generation && !_disposed) {
        _setState(EchoPlaybackState.error);
      }
      return;
    }
    _abortCrossfade();
    _ensureRateForIdentity();
    var tracks = queue;
    var chosen = startIndex;
    if (_gateClosed) {
      tracks = [];
      chosen = 0;
      for (var i = 0; i < queue.length; i++) {
        if (_gated(queue[i])) continue;
        if (i == startIndex) chosen = tracks.length;
        tracks.add(queue[i]);
      }
    }
    // Claim synchronously, before any await: a stop or a
    // newer playQueue landing while the previous player is
    // still stopping wins, and this call then aborts
    // instead of resurrecting its queue afterwards.
    final claim = _invalidateBackend();
    final window = _cappedWindow(tracks, chosen);
    final entries = [for (final track in window.tracks) _entry(track)];
    _sourceOrder = [for (final entry in entries) entry.id];
    if (_shuffle && entries.length > 1) {
      // The chosen track plays first; the rest shuffle behind
      // it instead of the tap landing somewhere random.
      final rest = [...entries]..removeAt(window.index);
      rest.shuffle(_random);
      _entries = List.unmodifiable([entries[window.index], ...rest]);
      _index = 0;
    } else {
      _entries = List.unmodifiable(entries);
      _index = window.index;
    }
    _hidden = const [];
    _hiddenSourceOrder = const [];
    _needsResolve = false;
    _isLive = false;
    _position = Duration.zero;
    _duration = Duration.zero;
    final other = activeInstance;
    activeInstance = this;
    _profileId = profileId;
    _viewerIdentity = viewerIdentity;
    _queueChanged();
    _setState(EchoPlaybackState.resolving);
    // Singleton surface: another player holding a queue
    // stops first, so two queues never publish or play.
    if (other != null && other != this) await other.stop();
    if (claim != _generation || _disposed) return;
    await _playCurrent();
  }

  /// Restores a persisted queue without playing or resolving
  /// anything. The surface shows it paused; resume resolves
  /// the stream fresh through the extension, honouring every
  /// gate again. No-op while a queue for the same profile is
  /// already loaded; a queue left over from another profile
  /// is replaced, never carried across (LOW: restore on
  /// profile change). Gated explicit tracks — whether they
  /// arrive in [EchoQueueSnapshot.hiddenTracks] or inline —
  /// become hidden entries with exact play/source anchors,
  /// so mutations merge them back into the snapshot and
  /// reopening the gate restores them (MEDIUM-5). A snapshot
  /// whose every track is gated clears the old queue instead
  /// of leaving it showing (fix2 LOW: all-gated restore),
  /// retaining only the hidden entries for gate reopen.
  /// Duplicates survive; the source order is restored, so a
  /// shuffled queue still unshuffles to the handed-over
  /// order (MEDIUM-3).
  void restoreQueue(EchoQueueSnapshot snapshot) {
    _abortCrossfade();
    // Restore stays paused; only the rate preference loads.
    _ensureRateForIdentity();
    final hasContent =
        snapshot.tracks.isNotEmpty || snapshot.hiddenTracks.isNotEmpty;
    if (!hasContent) {
      if (_profileId != _manager.currentProfileId) {
        _clearLiveQueue();
      }
      return;
    }
    // An all-gated snapshot clears the old queue even for
    // the same profile (fix2 LOW); a snapshot with visible
    // tracks never disturbs a live same-profile queue.
    final hasVisible = snapshot.tracks.any((track) => !_gated(track));
    if (hasVisible &&
        _entries.isNotEmpty &&
        _profileId == _manager.currentProfileId) {
      return;
    }
    if (_entries.isNotEmpty) {
      final owner = _invalidateBackend();
      unawaited(_stopBackend(owner: owner));
    }
    // Rebuild the full play order: visible tracks with
    // hidden tracks inserted at their anchors.
    final visibleEntries = [
      for (final track in snapshot.tracks) _entry(track),
    ];
    final hiddenEntries = [
      for (final hidden in snapshot.hiddenTracks) _entry(hidden.track),
    ];
    final fullPlay = <_QueueEntry>[];
    void addHiddenAnchored(int visibleIndex) {
      for (var i = 0; i < hiddenEntries.length; i++) {
        if (snapshot.hiddenTracks[i].playAfterVisible == visibleIndex) {
          fullPlay.add(hiddenEntries[i]);
        }
      }
    }

    addHiddenAnchored(-1);
    for (var i = 0; i < visibleEntries.length; i++) {
      fullPlay.add(visibleEntries[i]);
      addHiddenAnchored(i);
    }
    final placed = {for (final entry in fullPlay) entry.id};
    for (final entry in hiddenEntries) {
      if (!placed.contains(entry.id)) fullPlay.add(entry);
    }
    // Full source order: visible source order with hidden
    // entries inserted at their source anchors.
    final visibleSource = _validSourceOrder(
      snapshot.sourceOrder,
      visibleEntries.length,
    );
    final hiddenSource = _validSourceOrder(
      snapshot.hiddenSourceOrder,
      hiddenEntries.length,
    );
    final fullSource = <int>[];
    void addHiddenSourceAnchored(int visibleIndex) {
      for (final hiddenIndex in hiddenSource) {
        if (snapshot.hiddenTracks[hiddenIndex].sourceAfterVisible ==
            visibleIndex) {
          fullSource.add(hiddenEntries[hiddenIndex].id);
        }
      }
    }

    addHiddenSourceAnchored(-1);
    for (final visibleIndex in visibleSource) {
      fullSource.add(visibleEntries[visibleIndex].id);
      addHiddenSourceAnchored(visibleIndex);
    }
    final sourcePlaced = fullSource.toSet();
    for (final entry in fullPlay) {
      if (!sourcePlaced.contains(entry.id)) fullSource.add(entry.id);
    }
    // Landing entry: the snapshot index in visible terms,
    // mapped into the full order for capping.
    final landingVisible = visibleEntries.isEmpty
        ? null
        : visibleEntries[snapshot.index.clamp(
            0,
            visibleEntries.length - 1,
          )];
    var cappedPlay = fullPlay;
    var cappedSource = fullSource;
    if (fullPlay.length > echoMaxQueueTracks) {
      final landingAt = landingVisible == null
          ? 0
          : fullPlay.indexWhere((e) => e.id == landingVisible.id);
      final start = (landingAt - echoMaxQueueTracks ~/ 2).clamp(
        0,
        fullPlay.length - echoMaxQueueTracks,
      );
      cappedPlay = fullPlay.sublist(start, start + echoMaxQueueTracks);
      final kept = {for (final entry in cappedPlay) entry.id};
      cappedSource = [
        for (final id in fullSource)
          if (kept.contains(id)) id,
      ];
    }
    _installFullQueue(
      cappedPlay,
      cappedSource,
      landingId: landingVisible?.id,
    );
    _shuffle = snapshot.shuffle;
    _repeat = snapshot.repeat;
    _profileId = _manager.currentProfileId;
    _viewerIdentity = _manager.currentViewerIdentity;
    activeInstance = this;
    _position = Duration.zero;
    _duration = Duration.zero;
    if (_entries.isEmpty) {
      // All gated: old queue cleared above by installation,
      // hidden entries retained for gate reopen.
      _needsResolve = true;
      _transportDesiredPlaying = null;
      _setState(EchoPlaybackState.idle);
    } else {
      _needsResolve = true;
      _transportDesiredPlaying = false;
      _setState(EchoPlaybackState.paused);
    }
  }

  List<int> _validSourceOrder(List<int> order, int length) {
    if (order.length == length &&
        order.toSet().length == length &&
        order.every((at) => at >= 0 && at < length)) {
      return order;
    }
    return [for (var i = 0; i < length; i++) i];
  }

  /// Splits a full play/source order into visible entries
  /// and hidden gated entries with anchors, landing on
  /// [landingId] when visible, else the first visible entry
  /// after it in play order, else the last before it.
  void _installFullQueue(
    List<_QueueEntry> fullPlay,
    List<int> fullSource, {
    int? landingId,
  }) {
    final visible = <_QueueEntry>[];
    final hidden = <_HiddenEntry>[];
    int? lastVisibleId;
    for (final entry in fullPlay) {
      if (_gated(entry.track)) {
        hidden.add(_HiddenEntry(entry, playAfterId: lastVisibleId));
      } else {
        visible.add(entry);
        lastVisibleId = entry.id;
      }
    }
    final visibleIds = {for (final entry in visible) entry.id};
    final byId = {for (final entry in fullPlay) entry.id: entry};
    int? lastSourceVisibleId;
    final hiddenSourceOrder = <int>[];
    for (final id in fullSource) {
      if (visibleIds.contains(id)) {
        lastSourceVisibleId = id;
      } else if (byId.containsKey(id)) {
        hiddenSourceOrder.add(id);
        for (final entry in hidden) {
          if (entry.entry.id == id) {
            entry.sourceAfterId = lastSourceVisibleId;
          }
        }
      }
    }
    _entries = List.unmodifiable(visible);
    _sourceOrder = [
      for (final id in fullSource)
        if (visibleIds.contains(id)) id,
    ];
    _hidden = hidden;
    _hiddenSourceOrder = hiddenSourceOrder;
    if (visible.isEmpty) {
      _index = -1;
      return;
    }
    var index = visible.indexWhere((e) => e.id == landingId);
    if (index < 0 && landingId != null) {
      final landingAt = fullPlay.indexWhere((e) => e.id == landingId);
      for (var i = landingAt + 1; i < fullPlay.length; i++) {
        final at = visible.indexWhere((e) => e.id == fullPlay[i].id);
        if (at >= 0) {
          index = at;
          break;
        }
      }
      if (index < 0) {
        for (var i = landingAt - 1; i >= 0; i--) {
          final at = visible.indexWhere((e) => e.id == fullPlay[i].id);
          if (at >= 0) {
            index = at;
            break;
          }
        }
      }
    }
    _index = index < 0 ? 0 : index;
  }

  void _clearLiveQueue() {
    _disarmSleepTimer();
    _resumeEntryId = null;
    _resumePosition = Duration.zero;
    final owner = _invalidateBackend();
    _entries = const [];
    _sourceOrder = const [];
    _hidden = const [];
    _hiddenSourceOrder = const [];
    _index = -1;
    _needsResolve = false;
    _profileId = null;
    if (activeInstance == this) activeInstance = null;
    unawaited(_stopBackend(owner: owner));
    _setState(EchoPlaybackState.idle);
    _ensureRateForIdentity();
  }

  void setShuffle(bool enabled) {
    if (_shuffle == enabled) return;
    // Upcoming order is about to change under the overlap.
    _abortCrossfade();
    _shuffle = enabled;
    if (_entries.length > 1 && _index >= 0) {
      final played = _entries.sublist(0, _index + 1);
      final upcoming = _entries.sublist(_index + 1);
      if (enabled) {
        upcoming.shuffle(_random);
      } else {
        // Restore the handed-over (and listener-arranged)
        // order for what has not played yet; played history
        // keeps its actual order. Entry ids make duplicates
        // exact instead of collapsing by track identity.
        final rank = <int, int>{
          for (var i = 0; i < _sourceOrder.length; i++) _sourceOrder[i]: i,
        };
        upcoming.sort(
          (a, b) => (rank[a.id] ?? 1 << 30).compareTo(rank[b.id] ?? 1 << 30),
        );
      }
      _entries = List.unmodifiable([...played, ...upcoming]);
    }
    _queueChanged();
    _publish();
    notifyListeners();
  }

  /// Smart queue: reorder only the upcoming entries with
  /// the deterministic local ordering (favorites and
  /// often-played rise, same-artist runs and duplicates of
  /// the current track sink). Played history and the
  /// current track never move, no track is added or
  /// dropped, hidden gated entries keep their anchors, and
  /// the source order is untouched so unshuffle restores
  /// exactly what the listener queued. Returns false when
  /// there is nothing upcoming to arrange.
  bool smartShuffleUpcoming({
    Set<String> favoriteIdentities = const {},
    Map<String, int> playCounts = const {},
  }) {
    if (_index < 0 || _entries.length - _index < 3) return false;
    _abortCrossfade();
    final upcoming = _entries.sublist(_index + 1);
    final order = echoSmartQueueOrder(
      [for (final entry in upcoming) entry.track],
      current: current,
      favoriteIdentities: favoriteIdentities,
      playCounts: playCounts,
    );
    _shuffle = true;
    _entries = List.unmodifiable([
      ..._entries.sublist(0, _index + 1),
      for (final index in order) upcoming[index],
    ]);
    _queueChanged();
    notifyListeners();
    return true;
  }

  void setRepeat(EchoRepeatMode mode) {
    if (_repeat == mode) return;
    _abortCrossfade();
    _repeat = mode;
    _queueChanged();
    _publish();
    notifyListeners();
  }

  void cycleRepeat() => setRepeat(switch (_repeat) {
    EchoRepeatMode.off => EchoRepeatMode.all,
    EchoRepeatMode.all => EchoRepeatMode.one,
    EchoRepeatMode.one => EchoRepeatMode.off,
  });

  /// Inserts [track] right after the current one, in both the
  /// play order and the source order (after the current
  /// entry), so unshuffling keeps it where the listener put
  /// it. With no queue it simply starts playing, like tapping
  /// the track. A gated explicit track is refused (MEDIUM-5).
  Future<void> playNext(EchoTrack track) async {
    if (_gated(track)) return;
    // The inserted track becomes the next entry.
    _abortCrossfade();
    if (_entries.isEmpty || _index < 0) {
      if (_hidden.isNotEmpty) {
        await _startPreservingHidden(track);
      } else {
        await playQueue([track], 0);
      }
      return;
    }
    if (_entries.length + _hidden.length >= echoMaxQueueTracks) return;
    final entry = _entry(track);
    final entries = [..._entries]..insert(_index + 1, entry);
    _entries = List.unmodifiable(entries);
    final source = [..._sourceOrder];
    final currentSourceAt = source.indexOf(_entries[_index].id);
    source.insert(
      currentSourceAt < 0 ? source.length : currentSourceAt + 1,
      entry.id,
    );
    _sourceOrder = source;
    _queueChanged();
    _publish();
    notifyListeners();
  }

  /// Appends [track] to the end of the queue. With no queue
  /// it starts playing, so an added track is never stranded
  /// in a silent idle queue. A gated explicit track is
  /// refused (MEDIUM-5).
  Future<void> addToQueue(EchoTrack track) async {
    if (_gated(track)) return;
    _abortCrossfade();
    if (_entries.isEmpty || _index < 0) {
      if (_hidden.isNotEmpty) {
        await _startPreservingHidden(track);
      } else {
        await playQueue([track], 0);
      }
      return;
    }
    if (_entries.length + _hidden.length >= echoMaxQueueTracks) return;
    final entry = _entry(track);
    _entries = List.unmodifiable([..._entries, entry]);
    _sourceOrder = [..._sourceOrder, entry.id];
    _queueChanged();
    _publish();
    notifyListeners();
  }

  /// Jumps to a queue entry and plays it — including from
  /// paused (R79 review LOW, decided): a jump is the
  /// listener explicitly choosing that track, like tapping
  /// it in search, unlike remove-current which lands paused
  /// because nobody chose the track it lands on.
  Future<void> jumpTo(int index) async {
    // A manual jump is instant, never overlapped.
    _abortCrossfade();
    if (index < 0 || index >= _entries.length || index == _index) return;
    if (_gated(_entries[index].track)) return;
    _index = index;
    _needsResolve = false;
    _queueChanged();
    await _playCurrent();
  }

  /// Removes one queue entry — exactly that occurrence, even
  /// when the same track object is queued twice. Removing the
  /// current track while playing moves to the next one
  /// (wrapping under repeat-all) or stops when nothing
  /// remains; removing it while paused lands paused on the
  /// next entry and never autoplays (MEDIUM-2).
  Future<void> removeFromQueue(int index) async {
    if (index < 0 || index >= _entries.length) return;
    _abortCrossfade();
    final removed = _entries[index];
    final oldEntries = _entries;
    final oldSource = _sourceOrder;
    final entries = [..._entries]..removeAt(index);
    _sourceOrder = [
      for (final id in _sourceOrder)
        if (id != removed.id) id,
    ];
    _entries = List.unmodifiable(entries);
    _reanchorHidden(oldEntries: oldEntries, oldSource: oldSource);
    if (entries.isEmpty) {
      if (_hidden.isEmpty) {
        await stop();
      } else {
        // Last visible entry removed while gated tracks are
        // hidden: they stay preserved in the snapshot (and
        // for gate reopen) instead of being erased with it.
        final owner = _invalidateBackend();
        _index = -1;
        _needsResolve = true;
        _position = Duration.zero;
        _duration = Duration.zero;
        _queueChanged();
        _setState(EchoPlaybackState.idle);
        await _stopBackend(owner: owner);
      }
      return;
    }
    if (index < _index) {
      _index--;
      _entries = List.unmodifiable(entries);
      _queueChanged();
      _publish();
      notifyListeners();
      return;
    }
    if (index > _index) {
      _entries = List.unmodifiable(entries);
      _queueChanged();
      _publish();
      notifyListeners();
      return;
    }
    // Removed the current track.
    final wasPlaying =
        _state == EchoPlaybackState.playing ||
        _state == EchoPlaybackState.resolving;
    _entries = List.unmodifiable(entries);
    var landPaused = !wasPlaying;
    if (_index >= entries.length) {
      if (_repeat == EchoRepeatMode.all) {
        _index = 0;
      } else if (wasPlaying && _hidden.isEmpty) {
        await stop();
        return;
      } else {
        // Paused at the end — or playing at the end while
        // hidden gated entries exist (fix4 MEDIUM-5): land
        // on the new last entry, paused, instead of
        // discarding the queue and the hidden tracks with
        // it through stop().
        _index = entries.length - 1;
        landPaused = true;
      }
    }
    _queueChanged();
    if (wasPlaying && !landPaused) {
      _needsResolve = false;
      await _playCurrent();
    } else {
      // Paused/error/restored: the backend may still hold the
      // removed track, so resume must resolve the new current
      // fresh — and nothing starts playing on its own.
      final owner = _invalidateBackend();
      _needsResolve = true;
      _position = Duration.zero;
      _duration = Duration.zero;
      _transportDesiredPlaying = false;
      _setState(EchoPlaybackState.paused);
      await _stopBackend(owner: owner);
    }
  }

  /// Reorders the queue, keeping the current track current.
  /// An explicit reorder is the listener's arrangement, so
  /// it becomes the source order itself: unshuffling after
  /// a reorder — for every shuffle seed and every move —
  /// keeps exactly the order the listener arranged instead
  /// of partially undoing it (fix2 MEDIUM-3; inserting the
  /// moved entry beside its new neighbour in the old source
  /// order still let inverted neighbours flip it back).
  /// Hidden gated entries keep their anchors and merge at
  /// the same places.
  void moveInQueue(int from, int to) {
    _abortCrossfade();
    if (from < 0 ||
        from >= _entries.length ||
        to < 0 ||
        to >= _entries.length ||
        from == to) {
      return;
    }
    final entries = [..._entries];
    final moved = entries.removeAt(from);
    entries.insert(to, moved);
    _entries = List.unmodifiable(entries);
    _sourceOrder = [for (final entry in entries) entry.id];
    if (from == _index) {
      _index = to;
    } else if (from < _index && to >= _index) {
      _index--;
    } else if (from > _index && to <= _index) {
      _index++;
    }
    _queueChanged();
    _publish();
    notifyListeners();
  }

  /// Drops everything after the current track, from both the
  /// play order and the source order, so cleared tracks
  /// cannot reappear on unshuffle.
  void clearUpcoming() {
    if (_index < 0) return;
    _abortCrossfade();
    final hasHiddenUpcoming = _hidden.any((hidden) {
      if (hidden.playAfterId == null) return false;
      final anchorAt = _entries.indexWhere(
        (e) => e.id == hidden.playAfterId,
      );
      return anchorAt >= _index;
    });
    if (_index + 1 >= _entries.length && !hasHiddenUpcoming) return;
    _entries = List.unmodifiable(_entries.sublist(0, _index + 1));
    final kept = {for (final entry in _entries) entry.id};
    _sourceOrder = [
      for (final id in _sourceOrder)
        if (kept.contains(id)) id,
    ];
    // Hidden gated entries after the current track are
    // upcoming too: clearing upcoming clears them, while
    // hidden entries in the played region are preserved.
    _hidden = [
      for (final hidden in _hidden)
        if (hidden.playAfterId == null ||
            kept.contains(hidden.playAfterId) &&
                hidden.playAfterId != _entries[_index].id)
          hidden,
    ];
    final hiddenKept = {for (final hidden in _hidden) hidden.entry.id};
    _hiddenSourceOrder = [
      for (final id in _hiddenSourceOrder)
        if (hiddenKept.contains(id)) id,
    ];
    _queueChanged();
    _publish();
    notifyListeners();
  }

  Future<void> _playCurrent() async {
    // Every fresh play path lands here (playQueue, resume,
    // next, previous, jump, retry, advance): the current
    // identity's rate loads first, so a profile/account
    // switch under incognito — or an identity that only
    // loaded after restore — never inherits the previous
    // identity's rate. Incognito still reads nothing.
    _ensureRateForIdentity(applyToBackend: false);
    _ensureCrossfadeForIdentity();
    _ensureGaplessForIdentity();
    // No live apply here: the base factor lands on the
    // fresh open below, before the play press.
    _ensureReplayGainForIdentity(applyLive: false);
    final track = current;
    if (track == null) return;
    if (_gated(track)) {
      // The gate closed under this queue: purge gated
      // entries to hidden, preserving the persisted queue
      // whole (MEDIUM-5). Advancing onto a gated track
      // lands with no current track published (R78): the
      // gated title never surfaces, and the previous
      // track is not re-published as if still playing.
      _handleAdultGateClosed(landOnVisible: false);
      return;
    }
    // Next/previous/advance land here with the index
    // already moved: re-check the full gate (profile,
    // viewer identity, catalog, extension) before the
    // resolving state publishes the new track anywhere.
    if (!_playable(track)) {
      await stop(clearPersistedQueue: false);
      return;
    }
    // A sleep-expired queue resumes where it paused: the
    // kept position applies only to the same queue entry
    // occurrence; any other track start discards it. For
    // the same entry it is NOT consumed here: a pause-
    // cancel mid-resolve, a failed resolve awaiting Retry
    // or another sleep expiry must all still find it. It
    // is consumed only when this play actually publishes
    // below.
    final resumePosition =
        (_resumeEntryId != null && _resumeEntryId == currentEntryId)
        ? _resumePosition
        : Duration.zero;
    if (_resumeEntryId != currentEntryId) {
      _resumeEntryId = null;
      _resumePosition = Duration.zero;
    }
    final generation = _invalidateBackend();
    _transportDesiredPlaying = true;
    _needsResolve = false;
    _isLive = false;
    _position = resumePosition;
    _duration = Duration.zero;
    _backendSeekTarget = Duration.zero;
    _setState(EchoPlaybackState.resolving);
    try {
      // Arbitration: TTS/video yield before music starts, so
      // two audio surfaces never play at once.
      await _onBeforePlay?.call();
      if (generation != _generation || _disposed) return;
      final streams = await _manager.resolveStreams(
        track,
        profileId: _profileId,
        viewerIdentity: _viewerIdentity,
      );
      if (generation != _generation || _disposed) return;
      // Re-check the gate after resolve, before anything
      // is opened: a toggle/profile/guest/viewer change
      // during resolve must not let the track start under
      // the new context (HIGH-1).
      if (!_playable(track)) {
        _handleAdultGateClosed();
        return;
      }
      // Try each resolved stream in order (R59 review
      // LOW-3): one dead mirror must not fail the track.
      Object? lastError;
      var opened = false;
      for (final stream in streams) {
        try {
          if (!_playable(track)) {
            _handleAdultGateClosed();
            return;
          }
          await _backend.open(stream).timeout(_openTimeout);
          _isLive = stream.isLive;
          opened = true;
          break;
        } catch (e) {
          lastError = e;
          if (generation != _generation || _disposed) return;
          if (e is TimeoutException) {
            // The open may still land natively later; it
            // loads paused (open never autoplays), and this
            // owner stop clears it so it cannot sit loaded
            // under the next stream. A newer generation's
            // backend is never stopped from here.
            await _stopBackend(owner: generation);
            if (generation != _generation || _disposed) return;
            if (!_playable(track)) {
              _handleAdultGateClosed();
              return;
            }
          }
        }
      }
      if (!opened) throw lastError ?? StateError('no stream opened');
      if (generation != _generation || _disposed) {
        // Stale open landed late: it loaded paused, and the
        // backend belongs to the newer generation now —
        // stopping it here would kill the new track.
        await _stopBackend(owner: generation);
        return;
      }
      // Re-check playability immediately before the explicit
      // play press: gate close / profile switch / extension
      // stop during the open must not start sounding.
      if (!_playable(track)) {
        _handleAdultGateClosed();
        return;
      }
      // Re-apply the EQ chain on the fresh open (mpv may
      // reset `af`); flat clears, a refused chain disables
      // EQ for the session inside _applyEq.
      _ensureEqForIdentity();
      await _applyEq();
      // Land this track's replay-gain base on the fresh
      // open before the play press (mpv may reset volume
      // on open, like the EQ chain); a plain 1.0 on a
      // backend already at 1.0 never touches volume, and
      // a previous track's factor is always restored.
      await _applyBaseVolume(force: true);
      if (generation != _generation || _disposed) {
        await _stopBackend(owner: generation);
        return;
      }
      // The open has landed: an unconfirmed rate is
      // confirmable on this backend now, and a stale rate
      // landing from here re-asserts instead of being held.
      _adoptAwaitingOpen = false;
      _protectedAwaitingOpen = false;
      if (_protectedSessionRate != null ||
          (_adoptPendingRate != null &&
              !(_rateStore?.incognitoOn ?? false))) {
        // Unconfirmed rate: confirmation is not a
        // preference that may be swallowed (review 21:15
        // R2, re-review-4). Refused or timed out after the
        // open, the track does not sound at the stale rate
        // and the label does not revert to it: land paused
        // needs-resolve with the rate still pending, and
        // resume/next/retry re-open and retry it. The
        // sleep-kept position is not consumed.
        final confirmed = await _confirmUnconfirmedRate();
        if (generation != _generation || _disposed) {
          await _stopBackend(owner: generation);
          return;
        }
        if (!_playable(track)) {
          _handleAdultGateClosed();
          return;
        }
        if (!confirmed) {
          await _pauseForUnconfirmedRate(generation: generation);
          return;
        }
      } else {
        // Re-apply the newest rate intent after the fresh
        // open (mpv may reset it, and a rate set while
        // resolving must land on this stream, LOW): through
        // the same tracked path as a user setRate, so a
        // slower older rate call landing afterwards
        // re-asserts this intent instead of overwriting it.
        final desiredRate = _pendingRateTarget ?? _rate;
        if (desiredRate != 1.0 || desiredRate != _backendRate) {
          final rateIntent = _rateIntent;
          final applied =
              await _applyRate(desiredRate, rateIntent) ==
                  _RateApplyOutcome.landed &&
              rateIntent == _rateIntent;
          if (!applied &&
              rateIntent == _rateIntent &&
              _pendingRateTarget == null &&
              desiredRate != 1.0) {
            // Rate is a preference, never a reason to fail
            // the track; the fresh open is at 1x, so say so.
            _rate = 1.0;
            _backendRate = 1.0;
          }
          if (generation != _generation || _disposed) {
            await _stopBackend(owner: generation);
            return;
          }
          if (!_manager.isTrackPlayable(track, _profileId)) {
            _handleAdultGateClosed();
            return;
          }
        }
      }
      if (generation != _generation || _disposed) {
        await _stopBackend(owner: generation);
        return;
      }
      // Seek back to the sleep-kept position on the fresh
      // stream, through the tracked seek path: a stale
      // landing after a pause-cancel/next re-asserts the
      // newest seek intent instead of dragging that track.
      // A refused/timed-out seek never fails the track; it
      // plays from the start and says so. Either way the
      // saved position stays until the play publishes, so
      // a pause-cancel between seek and play loses nothing.
      if (resumePosition > Duration.zero) {
        var target = resumePosition;
        if (_duration > Duration.zero && target > _duration) {
          target = _duration;
        }
        final seekIntent = ++_seekIntent;
        _pendingSeekTarget = target;
        final sought = await _applySeek(target, seekIntent, generation);
        if (generation != _generation || _disposed) {
          await _stopBackend(owner: generation);
          return;
        }
        if (!_manager.isTrackPlayable(track, _profileId)) {
          _handleAdultGateClosed();
          return;
        }
        _position = sought ? target : Duration.zero;
        if (_seekInFlight == 0) _pendingSeekTarget = null;
      }
      // This generation still owns the surface, so it
      // re-asserts its own intent before the play press:
      // nothing that settled during the resolve/open — a
      // failed or timed-out correction call above all —
      // may leave wants-playing or needs-resolve pointing
      // at a pause this generation never asked for, or
      // the playing surface below would sit over a paused
      // backend with seek dead (re-review 19:15 MEDIUM).
      _transportDesiredPlaying = true;
      _needsResolve = false;
      // The explicit play press is tracked like any
      // transport call: if it lands late, after a
      // pause-cancel/stop/next, its settle re-asserts the
      // newest transport intent instead of sounding over
      // it (MEDIUM-2).
      final played = await _applyTransport(
        playing: true,
        intent: _transportIntent,
        generation: generation,
        primary: false,
      );
      if (generation != _generation || _disposed) {
        await _stopBackend(owner: generation);
        return;
      }
      if (!played) throw StateError('play failed');
      // Same re-assertion at the playing publish: a
      // correction settling during the play press must
      // not leave this generation wanting paused or
      // needing resolve under a playing state.
      _transportDesiredPlaying = true;
      _needsResolve = false;
      // The play published: the sleep-kept position has
      // been applied (or honestly refused) and is consumed
      // now, never earlier.
      if (_resumeEntryId == currentEntryId) {
        _resumeEntryId = null;
        _resumePosition = Duration.zero;
      }
      _setState(EchoPlaybackState.playing);
      _onTrackStarted?.call(track, _profileId);
    } catch (_) {
      if (generation != _generation || _disposed) return;
      // A timed-out or failed play may still start natively;
      // error means silence. Publish the honest error first,
      // then stop as owner — a hung stop must not pin the
      // surface in resolving (MEDIUM-1).
      _transportDesiredPlaying = null;
      _setState(EchoPlaybackState.error);
      await _stopBackend(owner: generation);
    }
  }

  /// One tracked backend rate call. The raw call is
  /// tracked until it truly settles — past the caller
  /// timeout too — so a stale landing re-asserts the
  /// newest intent on the backend itself, not just in a
  /// Dart field (re-review MEDIUM-1).
  Future<_RateApplyOutcome> _applyRate(
    double target,
    int intent,
  ) async {
    _rateInFlight++;
    final callId = ++_rateCallSeq;
    _rateBoundPending[callId] = intent;
    _rateCallsInFlight[callId] = intent;
    final raw = Future<void>.sync(() => _backend.setRate(target));
    unawaited(
      raw.then(
        (_) => _rateBackendSettled(
          callId,
          target,
          intent,
          success: true,
        ),
        onError: (Object _) => _rateBackendSettled(
          callId,
          target,
          intent,
          success: false,
        ),
      ),
    );
    try {
      await raw.timeout(_playTimeout);
    } on TimeoutException {
      // Unknown, not refused: the call may still land. The
      // pending target and the in-flight count stay alive
      // until the raw call settles; its settle handler
      // then confirms or re-asserts the newest intent. The
      // bound itself has passed, though: a stale landing
      // from here must be evaluated, not early-returned
      // past (re-review-6 MEDIUM-2).
      _rateBoundPending.remove(callId);
      return _RateApplyOutcome.timedOut;
    } catch (_) {
      _rateBoundPending.remove(callId);
      return _RateApplyOutcome.refused;
    }
    _rateBoundPending.remove(callId);
    return _RateApplyOutcome.landed;
  }

  void _rateBackendSettled(
    int callId,
    double target,
    int intent, {
    required bool success,
  }) {
    _rateInFlight--;
    _rateCallsInFlight.remove(callId);
    if (_disposed) return;
    if (success) _backendRate = target;
    if (intent == _rateIntent) {
      if (success) {
        _rate = target;
        if (intent == _userRateIntent) {
          _confirmedUserRateIntent = intent;
          _confirmedUserRate = target;
        }
        if (_rateInFlight == 0) {
          _pendingRateTarget = null;
          // Confirmed with nothing stale still able to
          // overwrite it: the pending rate is done. While
          // an older call is still in flight it stays
          // pending, so its stale landing re-asserts (or,
          // refused, pauses honestly) instead of silently
          // winning.
          _adoptPendingRate = null;
          _adoptAwaitingOpen = false;
          _protectedSessionRate = null;
          _protectedAwaitingOpen = false;
        } else if (intent == _userRateIntent) {
          // A confirmed listener choice moves the protected
          // and adopt-pending desired rates with it while
          // stale calls drain: the choice superseded the
          // adopt, so the stale adopt landing must hold or
          // re-assert the confirmed rate, never revert the
          // label, the persisted choice, or the resume
          // confirm to the adopt rate (re-review-6
          // MEDIUM-1).
          if (_protectedSessionRate != null) {
            _protectedSessionRate = target;
          }
          if (_adoptPendingRate != null) {
            _adoptPendingRate = target;
          }
        }
        _persistConfirmedRate(target);
      } else if (_rateCallsInFlight.values.contains(intent) ||
          _backendRate ==
              (_pendingRateTarget ??
                  _protectedSessionRate ??
                  _adoptPendingRate ??
                  _rate)) {
        // Duplicate failure for the newest intent
        // (re-review-7): another call for the same
        // intent/desired rate is still draining, or the
        // backend already landed the desired rate through
        // a duplicate call (the listener's own call, a
        // resume confirm). This refusal changed nothing
        // and is not the last word, so it must not pause,
        // fall back to the adopt/protected rate, or delete
        // the pending desired rate, its persist identity,
        // or the loaded flag — the remaining drain, or
        // the already-confirmed backend rate, owns the
        // outcome. Only the last failure falls through to
        // the honest fallback/pause below.
        final desired =
            _pendingRateTarget ??
            _protectedSessionRate ??
            _adoptPendingRate ??
            _rate;
        _rate = desired;
        final awaitingOpen =
            (_adoptPendingRate != null &&
                (_adoptAwaitingOpen || _needsResolve)) ||
            (_protectedSessionRate != null &&
                (_protectedAwaitingOpen || _needsResolve));
        if (_rateInFlight == 0 &&
            _backendRate == desired &&
            !awaitingOpen) {
          // Nothing left draining and the backend already
          // sounds the desired rate: confirmed, like a
          // success settle with nothing stale in flight.
          _pendingRateTarget = null;
          _adoptPendingRate = null;
          _adoptAwaitingOpen = false;
          _protectedSessionRate = null;
          _protectedAwaitingOpen = false;
        } else {
          _pendingRateTarget = desired;
        }
        if (_rateCallsInFlight.values.contains(intent) &&
            _backendRate != desired) {
          // Deferred to a drain that may already be past
          // its own bound and may hang forever sounding
          // the stale rate: bound the deferral itself
          // (re-review-8). A drain settling inside the new
          // bound keeps the P8 outcome untouched.
          _armDeferredRateFailureBound(intent, desired);
        }
        notifyListeners();
        return;
      } else if (_protectedSessionRate != null ||
          (_adoptPendingRate != null &&
              !(_rateStore?.incognitoOn ?? false))) {
        // An unconfirmed rate (adopt-pending identity rate,
        // discard-protected session rate, or a user override
        // of either) was refused: never revert to the stale
        // landed rate or swallow to 1x. The pending rate
        // stays the desired for the next open/resume/next
        // retry; a failed user override is not persisted.
        // If the track is already sounding at the stale
        // rate, pause honestly with the position kept.
        final pending =
            _protectedSessionRate ?? _adoptPendingRate!;
        _rate = pending;
        _pendingRateTarget = pending;
        if (_protectedSessionRate == null) _rateLoaded = false;
        _ratePersistIdentity = null;
        notifyListeners();
        if (_state == EchoPlaybackState.playing &&
            _rateConfirmInFlight == 0) {
          final entryId = currentEntryId;
          if (entryId != null && _position > Duration.zero) {
            _resumeEntryId = entryId;
            _resumePosition = _position;
          }
          unawaited(
            _pauseForUnconfirmedRate(generation: _generation),
          );
        }
        return;
      } else {
        // The newest intent was refused: revert honestly
        // to the rate the backend last actually landed.
        // While an older call is still in flight the
        // reverted target stays pending, so its stale
        // landing re-asserts the honest rate.
        _rate = _backendRate;
        _pendingRateTarget = _rateInFlight == 0 ? null : _rate;
      }
      notifyListeners();
      return;
    }
    // Stale landing. A refused stale call changed nothing
    // on the backend. A landed one overwrote the newest
    // intent — unless a newer call is still in flight and
    // will land after it. Re-assert the newest intent on
    // the backend until it is the last thing applied.
    if (!success) {
      if (_rateInFlight == 0) {
        if (_confirmedUserRateIntent == _rateIntent &&
            _adoptPendingRate != null) {
          // The refused stale call was the adopt confirm
          // a confirmed listener choice already superseded:
          // it changed nothing, and the adopt it belonged
          // to must not be resurrected over that choice.
          _adoptPendingRate = null;
          _adoptAwaitingOpen = false;
          _rate = _confirmedUserRate;
          _pendingRateTarget = null;
          notifyListeners();
        } else if (_protectedSessionRate != null) {
          // The refused stale call changed nothing; the
          // protected session rate stays desired for the
          // next open/resume/next confirm.
          _rate = _protectedSessionRate!;
          _pendingRateTarget = _protectedSessionRate;
          notifyListeners();
        } else if (_adoptPendingRate != null &&
            !(_rateStore?.incognitoOn ?? false)) {
          _rate = _adoptPendingRate!;
          _pendingRateTarget = _adoptPendingRate;
        } else {
          _pendingRateTarget = null;
        }
      }
      return;
    }
    if (_rateInFlight > 0 &&
        _rateBoundPending.values.contains(_rateIntent)) {
      // A call for the newest intent is still inside its
      // bound and will land after this stale one or time
      // out and evaluate it. Past that bound (the newest
      // intent already timed out, or already settled while
      // other stale calls drain) this landing is evaluated
      // below instead of sounding stale without a bound.
      return;
    }
    final desired =
        _pendingRateTarget ??
        _protectedSessionRate ??
        _adoptPendingRate ??
        _rate;
    if (desired == target) {
      _rate = target;
      if ((_adoptPendingRate != null &&
              (_adoptAwaitingOpen || _needsResolve)) ||
          (_protectedSessionRate != null &&
              (_protectedAwaitingOpen || _needsResolve))) {
        // Landed on the stopped/outgoing backend before
        // the open: not confirmation for the fresh stream,
        // which may reset the rate. Keep the rate pending
        // for the after-open confirm.
        _pendingRateTarget = desired;
      } else if (_rateInFlight > 0) {
        // Landed on the desired rate, but other calls still
        // drain past their bound: keep the desired rate
        // pending so their stale landings are evaluated
        // against it instead of winning silently.
        _pendingRateTarget = desired;
      } else {
        _pendingRateTarget = null;
        _adoptPendingRate = null;
        _adoptAwaitingOpen = false;
        _protectedSessionRate = null;
        _protectedAwaitingOpen = false;
      }
      notifyListeners();
      return;
    }
    if ((_adoptPendingRate != null &&
            !(_rateStore?.incognitoOn ?? false) &&
            (_adoptAwaitingOpen || _needsResolve)) ||
        (_protectedSessionRate != null &&
            (_protectedAwaitingOpen || _needsResolve))) {
      // R1: the stale call landed while the pending rate
      // is still awaiting its fresh open. Hold the
      // re-assertion until that open lands — poking the
      // stopped backend now can only be refused, and the
      // refusal must not revert the desired rate to this
      // stale one. The after-open confirm applies the
      // desired rate over whatever landed here. The held
      // rate is that desired rate itself — a confirmed
      // listener choice above all — never the superseded
      // adopt rate it replaced (re-review-6 MEDIUM-1).
      _rate = desired;
      _pendingRateTarget = desired;
      notifyListeners();
      return;
    }
    if (_needsResolve ||
        _state == EchoPlaybackState.idle ||
        _state == EchoPlaybackState.error) {
      // Nothing loaded: the next fresh open re-applies the
      // desired rate; poking a stopped backend is noise.
      // Keep the intent as the session preference, and an
      // adopt-pending rate awaiting that open.
      _rate = desired;
      _pendingRateTarget =
          (_protectedSessionRate != null ||
                  _adoptPendingRate != null)
              ? desired
              : null;
      if (_adoptPendingRate != null) _adoptAwaitingOpen = true;
      if (_protectedSessionRate != null) {
        _protectedAwaitingOpen = true;
      }
      notifyListeners();
      return;
    }
    _reassertRateIntent(desired);
  }

  /// One rate call whose timeout carries the honest-pause
  /// duty (re-review-5): a re-assertion, and equally a
  /// listener setRate/cycleRate that superseded a hanging
  /// re-assertion — superseding it must not shed the duty
  /// with the old intent. A refused call settles through
  /// [_rateBackendSettled] (which already pauses or falls
  /// back to the pending rate), but a hung one only returns
  /// false at the bound while the raw call stays tracked:
  /// if an unconfirmed rate (adopt-pending or
  /// discard-protected) is still pending and the track is
  /// sounding at the stale rate under the desired label,
  /// that must not outlive the bound — pause honestly with
  /// the position kept, exactly like the settle-failure
  /// landing, and let the late landing settle for the
  /// resume retry. Only the newest rate intent on the same
  /// generation/entry and the same transport intent may
  /// pause: a replacement track, a newer rate intent, or
  /// an explicit pause/resume owns the surface instead —
  /// the resume confirms the desired rate itself, so the
  /// older call timing out afterwards must not pause the
  /// track the listener just resumed, above all once the
  /// backend already landed the pending/desired rate.
  Future<bool> _applyRateGuarded(double desired, int intent) async {
    final generation = _generation;
    final entryId = currentEntryId;
    final transportIntent = _transportIntent;
    final outcome = await _applyRate(desired, intent);
    final applied =
        outcome == _RateApplyOutcome.landed &&
        !_disposed &&
        intent == _rateIntent;
    if (applied || _disposed || intent != _rateIntent) {
      return applied;
    }
    if (outcome == _RateApplyOutcome.refused &&
        (_backendRate == desired ||
            _rateCallsInFlight.values.contains(intent))) {
      // Refused duplicate (re-review-7): the settle
      // handler already kept the pending desired rate
      // because a call for the same intent is still
      // draining or the backend already sounds the
      // desired rate. This continuation must not undo
      // that with its own pause, fallback, persist or
      // loaded-flag deletion. A timeout is different: it
      // keeps the honest-pause duty below, with the
      // backend==desired skip intact.
      return false;
    }
    if (_protectedSessionRate == null &&
        (_adoptPendingRate == null ||
            (_rateStore?.incognitoOn ?? false))) {
      return applied;
    }
    if (_rateConfirmInFlight > 0) return applied;
    if (_state != EchoPlaybackState.playing ||
        _transportDesiredPlaying != true ||
        generation != _generation ||
        entryId != currentEntryId ||
        transportIntent != _transportIntent) {
      return applied;
    }
    final pending = _protectedSessionRate ?? _adoptPendingRate!;
    if (_backendRate == desired || _backendRate == pending) {
      // Already sounding at the desired (or the protected /
      // adopt-pending) rate: not the stale rate, no pause.
      return applied;
    }
    _rate = desired;
    _pendingRateTarget = desired;
    if (_protectedSessionRate == null) _rateLoaded = false;
    // A listener choice that lands late (or confirms on
    // the resume retry) still persists exactly once for
    // the identity it was chosen under; a re-assertion of
    // an adopted/protected rate never writes.
    if (intent != _userRateIntent) _ratePersistIdentity = null;
    // Keep the listener's newest position intent: a seek
    // still in flight at the bound is the position the
    // resume must seek back to, not the pre-seek display.
    final keptPosition = _pendingSeekTarget ?? _position;
    _position = keptPosition;
    notifyListeners();
    if (entryId != null && keptPosition > Duration.zero) {
      _resumeEntryId = entryId;
      _resumePosition = keptPosition;
    }
    unawaited(_pauseForUnconfirmedRate(generation: generation));
    return applied;
  }

  /// Arms the fresh bound described on
  /// [_deferredRateFailureTimer]. Only a sounding track
  /// whose backend is off the desired rate, with a
  /// same-intent call still draining, needs it: a paused
  /// surface confirms the rate before it sounds again,
  /// and a backend already at the desired rate is not
  /// sounding stale.
  void _armDeferredRateFailureBound(int intent, double desired) {
    _deferredRateFailureTimer?.cancel();
    _deferredRateFailureTimer = null;
    if (_disposed ||
        intent != _rateIntent ||
        _backendRate == desired ||
        _state != EchoPlaybackState.playing ||
        _transportDesiredPlaying != true ||
        !_rateCallsInFlight.values.contains(intent)) {
      return;
    }
    final generation = _generation;
    final entryId = currentEntryId;
    final transportIntent = _transportIntent;
    _deferredRateFailureTimer = Timer(_playTimeout, () {
      _deferredRateFailureTimer = null;
      if (_disposed ||
          intent != _rateIntent ||
          generation != _generation ||
          entryId != currentEntryId ||
          transportIntent != _transportIntent) {
        // A replacement track, a newer rate intent, a
        // gate/sleep close, or an explicit pause/resume
        // owns the surface now; the resume/next confirm
        // applies the desired rate itself, so this bound
        // must not pause that surface.
        return;
      }
      if (_state != EchoPlaybackState.playing ||
          _transportDesiredPlaying != true ||
          _backendRate == desired ||
          !_rateCallsInFlight.values.contains(intent)) {
        // Settled inside the bound (the P8 outcome), no
        // longer sounding, or already at the desired
        // rate: nothing stale is sounding unbounded.
        return;
      }
      final currentDesired =
          _pendingRateTarget ??
          _protectedSessionRate ??
          _adoptPendingRate ??
          _rate;
      if (currentDesired != desired) return;
      if (_rateConfirmInFlight > 0 ||
          _rateBoundPending.values.contains(intent)) {
        // A fresher call for this intent — a confirm or a
        // re-assertion issued after this bound was armed —
        // is still inside its own bound and will land the
        // desired rate or time out into its caller's
        // honest pause. Give that call its bound instead
        // of pausing under it; a hung call leaves the
        // bound-pending set at its timeout, so the
        // re-armed bound still pauses a drain that never
        // settles.
        _armDeferredRateFailureBound(intent, desired);
        return;
      }
      // The drain never settled and the backend still
      // sounds the stale rate under the desired label:
      // pause honestly, needs-resolve, position kept —
      // the listener's newest seek intent above all. The
      // pending desired rate and, for a listener choice,
      // its persist identity stay alive, so the late
      // landing settles for the resume, persists once,
      // and the resume seeks back at the desired rate.
      _rate = desired;
      _pendingRateTarget = desired;
      if (_protectedSessionRate == null &&
          _adoptPendingRate != null &&
          !(_rateStore?.incognitoOn ?? false)) {
        _rateLoaded = false;
      }
      if (intent != _userRateIntent) _ratePersistIdentity = null;
      final keptPosition = _pendingSeekTarget ?? _position;
      _position = keptPosition;
      notifyListeners();
      if (entryId != null && keptPosition > Duration.zero) {
        _resumeEntryId = entryId;
        _resumePosition = keptPosition;
      }
      unawaited(_pauseForUnconfirmedRate(generation: generation));
    });
  }

  /// Re-asserts the newest rate intent after a stale call
  /// landed over it, through the guarded path above.
  void _reassertRateIntent(double desired) {
    _pendingRateTarget = desired;
    unawaited(_applyRateGuarded(desired, _rateIntent));
  }

  /// Sets the playback rate to one of [echoPlaybackRates].
  /// Anything else (including NaN/infinity) is refused and
  /// the current rate kept. A backend failure likewise
  /// reverts to the rate actually playing instead of
  /// claiming one that is not; the track itself never
  /// fails for a rate change — except that a hung call
  /// over a still-unconfirmed adopt/protected rate pauses
  /// honestly at the bound instead of sounding at the
  /// stale rate (see [_applyRateGuarded]). While resolving
  /// the rate is applied to the backend at once and
  /// re-applied after the open lands, so the label never
  /// claims a rate the stream will not play at (LOW).
  Future<bool> setRate(double rate) async {
    if (!echoPlaybackRates.contains(rate)) return false;
    _abortCrossfade();
    _ensureRateForIdentity();
    _captureRatePersist();
    // A direct set supersedes any coalesced cycle batch
    // still waiting to apply.
    _cycleTarget = null;
    final intent = ++_rateIntent;
    _userRateIntent = intent;
    _pendingRateTarget = rate;
    _publish();
    notifyListeners();
    final loaded =
        !_needsResolve &&
        (_state == EchoPlaybackState.playing ||
            _state == EchoPlaybackState.paused ||
            _state == EchoPlaybackState.resolving);
    if (!loaded) {
      // Nothing loaded yet (idle/error/restored): the rate
      // applies on the fresh resolve, so recording it now
      // is exact, and the explicit choice supersedes an
      // adopt-pending identity rate. A stale call still in
      // flight keeps the pending target alive until it
      // settles.
      _rate = rate;
      _adoptPendingRate = null;
      _adoptAwaitingOpen = false;
      if (_protectedSessionRate != null) {
        // The explicit choice moves the protected desired
        // rate; it still confirms on the fresh open before
        // anything sounds at a stale landed rate.
        _protectedSessionRate = rate;
        _protectedAwaitingOpen = true;
      } else if (_rateInFlight == 0) {
        _pendingRateTarget = null;
      }
      _confirmedUserRateIntent = intent;
      _confirmedUserRate = rate;
      _persistConfirmedRate(rate);
      notifyListeners();
      return true;
    }
    if (rate == _rate &&
        _rateInFlight == 0 &&
        _adoptPendingRate == null &&
        _protectedSessionRate == null) {
      _pendingRateTarget = null;
      _confirmedUserRateIntent = intent;
      _confirmedUserRate = rate;
      _persistConfirmedRate(rate);
      notifyListeners();
      return true;
    }
    return _applyRateGuarded(rate, intent);
  }

  /// Cycles to the next offered rate, wrapping to the
  /// slowest. Taps inside one microtask coalesce to one
  /// backend call at the final rate; taps a frame apart —
  /// while the previous backend call is still in flight —
  /// accumulate from the pending intent, which stays alive
  /// until the backend settles, instead of every tap
  /// reading the same not-yet-updated rate and landing on
  /// the same next step (re-review MEDIUM-1).
  Future<bool> cycleRate() {
    _abortCrossfade();
    _ensureRateForIdentity();
    _captureRatePersist();
    final base = _pendingRateTarget ?? _rate;
    // Next offered step above the current rate, wrapping:
    // a restored in-range rate between steps (1.1x) cycles
    // up to the next step instead of collapsing to 0.5x.
    var target = echoPlaybackRates.first;
    for (final step in echoPlaybackRates) {
      if (step > base + 0.0001) {
        target = step;
        break;
      }
    }
    if (_cycleTarget == null) _cycleIntent = ++_rateIntent;
    _userRateIntent = _cycleIntent;
    _cycleTarget = target;
    _pendingRateTarget = target;
    _publish();
    notifyListeners();
    return _cycleFuture ??= Future.microtask(() async {
      _cycleFuture = null;
      final batch = _cycleTarget;
      _cycleTarget = null;
      if (batch == null) return false;
      final loaded =
          !_needsResolve &&
          (_state == EchoPlaybackState.playing ||
              _state == EchoPlaybackState.paused ||
              _state == EchoPlaybackState.resolving);
      if (!loaded) {
        _rate = batch;
        _adoptPendingRate = null;
        _adoptAwaitingOpen = false;
        if (_protectedSessionRate != null) {
          _protectedSessionRate = batch;
          _protectedAwaitingOpen = true;
        } else if (_rateInFlight == 0) {
          _pendingRateTarget = null;
        }
        _confirmedUserRateIntent = _cycleIntent;
        _confirmedUserRate = batch;
        _persistConfirmedRate(batch);
        notifyListeners();
        return true;
      }
      if (batch == _rate &&
          _rateInFlight == 0 &&
          _adoptPendingRate == null &&
          _protectedSessionRate == null) {
        _pendingRateTarget = null;
        _confirmedUserRateIntent = _cycleIntent;
        _confirmedUserRate = batch;
        _persistConfirmedRate(batch);
        notifyListeners();
        return true;
      }
      return _applyRateGuarded(batch, _cycleIntent);
    });
  }

  /// Re-resolves the current track after an error (ronde 79):
  /// a fresh resolve through the extension with every gate
  /// re-checked, never a replay of the dead stream. A track
  /// that is no longer playable stops with the persisted
  /// queue preserved, like a gate closing under it.
  Future<void> retry() async {
    if (_state != EchoPlaybackState.error) return;
    final track = current;
    if (track == null) return;
    if (!_playable(track)) {
      await stop(clearPersistedQueue: false);
      return;
    }
    _needsResolve = false;
    await _playCurrent();
  }

  /// One tracked backend transport call (play or pause).
  /// Returns true only when the backend confirmed within
  /// the bound. Like rate/seek, the raw call is tracked
  /// until it truly settles: a stale landing — a hung
  /// pause landing after resume, a resume play landing
  /// after pause — re-asserts the newest transport intent
  /// on the backend instead of silently winning
  /// (re-review MEDIUM-2). A primary call's failure or
  /// timeout applies the honest failure state only while
  /// its intent is still the newest; a stale failure never
  /// stops or errors the newer intent.
  Future<bool> _applyTransport({
    required bool playing,
    required int intent,
    required int generation,
    required bool primary,
  }) async {
    _transportInFlight++;
    final raw = Future<void>.sync(
      () => playing ? _backend.play() : _backend.pause(),
    );
    unawaited(
      raw.then(
        (_) => _transportBackendSettled(
          playing: playing,
          intent: intent,
          generation: generation,
          success: true,
        ),
        onError: (Object _) => _transportBackendSettled(
          playing: playing,
          intent: intent,
          generation: generation,
          success: false,
        ),
      ),
    );
    try {
      await raw.timeout(_playTimeout);
      return true;
    } catch (_) {
      if (primary) {
        await _transportFailed(
          playing: playing,
          intent: intent,
          generation: generation,
        );
      }
      return false;
    }
  }

  /// Honest failure state for a transport intent that is
  /// still the newest: an unconfirmed pause silences via
  /// stop and makes resume resolve fresh; an unconfirmed
  /// resume lands in error with the backend stopped. A
  /// stale intent's failure touches nothing.
  Future<void> _transportFailed({
    required bool playing,
    required int intent,
    required int generation,
  }) async {
    if (_disposed || intent != _transportIntent) return;
    if (playing) {
      _transportDesiredPlaying = null;
      _setState(EchoPlaybackState.error);
    } else {
      _transportDesiredPlaying = false;
      _needsResolve = true;
      _setState(EchoPlaybackState.paused);
    }
    await _stopBackend(owner: generation);
  }

  void _transportBackendSettled({
    required bool playing,
    required int intent,
    required int generation,
    required bool success,
  }) {
    _transportInFlight--;
    if (_disposed || !success) return;
    final wanted = _transportDesiredPlaying ?? false;
    if (playing == wanted) {
      // A stale play landing while a newer track is still
      // resolving could sound the old loaded stream before
      // the open lands: silence it; the fresh play press
      // after the open starts the new track, and if this
      // correction lands after that press its own settle
      // re-asserts playing. The correction is NOT primary
      // over the resolving generation's intent: it borrows
      // that intent token, so a primary failure/timeout
      // would apply user-pause failure semantics (wants
      // paused, needs-resolve, stop) to a generation that
      // never paused, corrupting it under the playing
      // state _playCurrent then publishes (re-review
      // 19:15 MEDIUM). Non-primary, its failure changes
      // nothing and its late landing re-asserts playing.
      if (playing &&
          generation != _generation &&
          _state == EchoPlaybackState.resolving &&
          _transportInFlight == 0) {
        unawaited(
          _applyTransport(
            playing: false,
            intent: _transportIntent,
            generation: _generation,
            primary: false,
          ),
        );
      }
      return;
    }
    // The backend now sits in the stale state. A newer
    // transport call still in flight lands after this one
    // and its settle re-evaluates; otherwise re-assert the
    // newest intent on the backend now. These corrections
    // stay primary, unlike the resolving correction above:
    // the published state already matches the newest
    // intent (playing, resp. paused), so a correction
    // failure honestly errors, resp. pauses + needs-resolve
    // + stops, instead of corrupting a live generation.
    // A correction-play is never issued while resolving —
    // the wanted-playing branch returns there and lets the
    // fresh play press land — and one issued while playing
    // is disowned by the intent bump of any next/stop, so
    // its late failure cannot touch a newer generation.
    if (_transportInFlight > 0) return;
    if (wanted) {
      if (_state == EchoPlaybackState.resolving) {
        // The fresh play press after the open lands after
        // this stale pause and starts the track.
        return;
      }
      if (_state != EchoPlaybackState.playing) return;
      final track = current;
      if (track == null ||
          !_playable(track)) {
        return;
      }
      unawaited(
        _applyTransport(
          playing: true,
          intent: _transportIntent,
          generation: _generation,
          primary: true,
        ),
      );
    } else if (_state == EchoPlaybackState.paused) {
      unawaited(
        _applyTransport(
          playing: false,
          intent: _transportIntent,
          generation: _generation,
          primary: true,
        ),
      );
    } else if (_state == EchoPlaybackState.idle ||
        _state == EchoPlaybackState.error) {
      // A stale play landing over a stopped surface must
      // not sound: stop the backend again as its owner.
      unawaited(_stopBackend(owner: _backendOwner));
    }
  }

  Future<void> pause() async {
    // Pause aborts the overlap first: secondary stopped,
    // primary volume restored, then the primary pauses.
    _abortCrossfade();
    if (_state == EchoPlaybackState.resolving) {
      // A pause tap while resolving cancels the resolve and
      // keeps the queue paused (LOW): the track must not
      // start a moment later, and the queue is not discarded
      // for a pause. Resume resolves fresh. Ownership moves
      // to the new generation, so the cancelled open landing
      // late loads paused and never stops a later track.
      final owner = _invalidateBackend();
      _needsResolve = true;
      _transportDesiredPlaying = false;
      _setState(EchoPlaybackState.paused);
      await _stopBackend(owner: owner);
      return;
    }
    // Pause is honoured from playing and from an in-flight
    // resume (published state still paused, intent wants
    // playing); a duplicate pause is a no-op.
    if (_transportDesiredPlaying == false &&
        _state == EchoPlaybackState.paused) {
      return;
    }
    if (_state != EchoPlaybackState.playing &&
        !(_state == EchoPlaybackState.paused &&
            _transportDesiredPlaying == true)) {
      return;
    }
    final intent = ++_transportIntent;
    _transportDesiredPlaying = false;
    final generation = _generation;
    // Publish the listener's intent before awaiting the
    // backend; a hung pause must not keep the surface
    // claiming to play.
    _setState(EchoPlaybackState.paused);
    await _applyTransport(
      playing: false,
      intent: intent,
      generation: generation,
      primary: true,
    );
  }

  Future<void> resume() async {
    // Resume is honoured from paused — including while a
    // pause is still in flight (intent wants paused) — and
    // a duplicate resume while one is in flight is a
    // no-op, never a second play press.
    if (_state != EchoPlaybackState.paused) return;
    if (_transportDesiredPlaying == true) return;
    final track = current;
    if (track == null || !_playable(track)) {
      // Profile switched, extension disabled, or the 18+
      // gate closed while paused: resume is a new play and
      // honours the same gates (HIGH-1/HIGH-2).
      await stop();
      return;
    }
    final intent = ++_transportIntent;
    _transportDesiredPlaying = true;
    notifyListeners();
    if (_needsResolve) {
      // Restored queue: nothing is loaded in the backend, so
      // resume is a fresh resolve, never a bare play press.
      _needsResolve = false;
      await _playCurrent();
      return;
    }
    final generation = _generation;
    await _onBeforePlay?.call();
    if (_disposed ||
        intent != _transportIntent ||
        generation != _generation ||
        _state != EchoPlaybackState.paused) {
      // A pause (or stop/next) superseded this resume
      // during arbitration: its intent owns the backend.
      return;
    }
    // The yield above is an await: the gate may have
    // closed (or the profile/viewer switched) while TTS
    // was yielding.
    if (!_playable(track)) {
      await stop(clearPersistedQueue: false);
      return;
    }
    // A bare play press is a play path too: an identity
    // that loaded (or switched under incognito, since
    // left) while this track sat paused must not resume
    // at the previous identity's rate. The adopted rate
    // is confirmed on the loaded backend, awaited, before
    // the play press; refused, the track stays paused
    // loaded with the adopt pending for the next resume
    // instead of sounding at the old rate (R3).
    _ensureRateForIdentity(applyToBackend: false);
    final rateConfirmed = await _confirmUnconfirmedRate();
    if (_disposed ||
        intent != _transportIntent ||
        generation != _generation ||
        _state != EchoPlaybackState.paused) {
      return;
    }
    if (!_manager.isTrackPlayable(track, _profileId)) {
      await stop(clearPersistedQueue: false);
      return;
    }
    if (!rateConfirmed) {
      _transportDesiredPlaying = false;
      notifyListeners();
      return;
    }
    final played = await _applyTransport(
      playing: true,
      intent: intent,
      generation: generation,
      primary: true,
    );
    if (!played || _disposed || intent != _transportIntent) return;
    _setState(EchoPlaybackState.playing);
  }

  /// Toggle decides from the newest transport intent, so
  /// tapping during an in-flight resume pauses and tapping
  /// during an in-flight pause resumes — the button never
  /// repeats the intent already on its way to the backend.
  Future<void> toggle() {
    if (_state == EchoPlaybackState.resolving ||
        _transportDesiredPlaying == true ||
        isPlaying) {
      return pause();
    }
    return switch (_state) {
      EchoPlaybackState.paused => resume(),
      // The play button in the error state is a retry,
      // not a dead press (ronde 79).
      EchoPlaybackState.error => retry(),
      _ => Future.value(),
    };
  }

  /// One tracked backend seek call, tracked until it truly
  /// settles like rate/transport: a stale seek landing
  /// after the newest intent re-asserts the newest target
  /// on the backend, and the pending target stays alive
  /// while any seek is in flight so seekBy keeps
  /// accumulating (re-review MEDIUM-1).
  /// Returns true only when the backend confirmed the seek
  /// within the bound; a timeout is unknown, not refused —
  /// the raw call stays tracked and its settle re-evaluates.
  Future<bool> _applySeek(
    Duration target,
    int intent,
    int generation, {
    bool reassert = false,
  }) async {
    _seekInFlight++;
    final raw = Future<void>.sync(() => _backend.seek(target));
    unawaited(
      raw.then(
        (_) => _seekBackendSettled(
          target,
          intent,
          generation,
          success: true,
          reassert: reassert,
        ),
        onError: (Object _) => _seekBackendSettled(
          target,
          intent,
          generation,
          success: false,
          reassert: reassert,
        ),
      ),
    );
    try {
      await raw.timeout(_playTimeout);
      return true;
    } catch (_) {
      // Explicit failure or timeout: the settle handler
      // owns the honest position/pending bookkeeping; a
      // timed-out call may still land and is re-evaluated
      // when it does. A failed seek never throws into the
      // surface and never changes the playing state.
      return false;
    }
  }

  void _seekBackendSettled(
    Duration target,
    int intent,
    int generation, {
    required bool success,
    bool reassert = false,
  }) {
    _seekInFlight--;
    if (_disposed) return;
    if (success) _backendSeekTarget = target;
    if (intent == _seekIntent && generation == _generation) {
      if (success) {
        if (_state == EchoPlaybackState.playing ||
            _state == EchoPlaybackState.paused) {
          _position = target;
          if (_seekInFlight == 0) _pendingSeekTarget = null;
          // Re-publish so the media session position
          // follows a seek while paused (R59 review LOW-3).
          _setState(_state);
        } else if (_seekInFlight == 0) {
          _pendingSeekTarget = null;
        }
      } else {
        // The newest seek was refused: keep the honest
        // position. While an older seek is still in flight
        // the honest position stays pending, so its stale
        // landing re-asserts it instead of dragging the
        // backend to the old target. A refused re-assertion
        // leaves the backend at the stale target that
        // landed, so say that position instead.
        if (reassert) _position = _backendSeekTarget;
        _pendingSeekTarget = _seekInFlight == 0 ? null : _position;
        if (reassert) _setState(_state);
      }
      return;
    }
    // Stale landing: a refused stale seek changed nothing;
    // a landed one dragged the backend to the old target.
    if (!success) {
      if (_seekInFlight == 0) _pendingSeekTarget = null;
      return;
    }
    if (_seekInFlight > 0) return;
    if (_state == EchoPlaybackState.resolving) {
      // The fresh track starts at zero; a stale seek
      // landing over its open must not drag it.
      unawaited(
        _applySeek(Duration.zero, _seekIntent, _generation, reassert: true),
      );
      return;
    }
    if ((_state != EchoPlaybackState.playing &&
            _state != EchoPlaybackState.paused) ||
        _needsResolve) {
      _pendingSeekTarget = null;
      return;
    }
    var desired = _pendingSeekTarget ?? _position;
    // While playing the honest position only advances; a
    // reverted pending target from before the stale
    // landing must not drag playback backwards.
    if (_state == EchoPlaybackState.playing &&
        _position > desired) {
      desired = _position;
    }
    if (desired == target) {
      _position = target;
      _pendingSeekTarget = null;
      _setState(_state);
      return;
    }
    _pendingSeekTarget = desired;
    unawaited(
      _applySeek(desired, _seekIntent, _generation, reassert: true),
    );
  }

  Future<void> seek(Duration position) async {
    // Live radio has no seekable position: inert, including
    // the media-session seek and previous-track rewind.
    if (_isLive) return;
    _abortCrossfade();
    _xfFailedPrimaryEntryId = null;
    _xfFailedNextEntryId = null;
    if (_state != EchoPlaybackState.playing &&
        _state != EchoPlaybackState.paused) {
      return;
    }
    // Seek is playback control for the claiming viewer:
    // in the switch window it must not move the previous
    // viewer's track under the new one (alias bucket,
    // R78 review LOW).
    final track = current;
    if (track == null || !_playable(track)) {
      await stop(clearPersistedQueue: false);
      return;
    }
    if (_needsResolve) return;
    // Clamp into the track: a slider drag or a seek-by
    // past either end lands on the boundary, never
    // negative and never past a known duration.
    var target = position < Duration.zero ? Duration.zero : position;
    if (_duration > Duration.zero && target > _duration) {
      target = _duration;
    }
    final generation = _generation;
    final intent = ++_seekIntent;
    _pendingSeekTarget = target;
    await _applySeek(target, intent, generation);
    // EA3: the lockscreen extrapolates from the last
    // published position+speed; a seek must republish or
    // it keeps counting from the pre-seek place.
    _publish();
  }

  /// Relative seek for the full player's -10s/+10s controls;
  /// clamping and failure isolation are [seek]'s. Presses
  /// accumulate from the pending seek intent, which stays
  /// alive while any seek is in flight, so quick presses
  /// land summed, not repeated.
  Future<void> seekBy(Duration delta) =>
      seek((_pendingSeekTarget ?? _position) + delta);

  Future<void> next() async {
    // Manual next is instant, never overlapped, and
    // cancels a running overlap.
    _abortCrossfade();
    if (_entries.isEmpty) return;
    if (_index + 1 >= _entries.length) {
      if (_repeat == EchoRepeatMode.all && _entries.length > 1) {
        _index = 0;
        _needsResolve = false;
        _queueChanged();
        await _playCurrent();
      } else if (_repeat == EchoRepeatMode.all) {
        await _playCurrent();
      } else if (_preserveHiddenAtEnd) {
        await _endVisiblePreservingHidden();
      } else {
        await stop();
      }
      return;
    }
    _index++;
    _needsResolve = false;
    _queueChanged();
    await _playCurrent();
  }

  /// Previous-restart gate: confirm the adopt-pending
  /// identity rate on the loaded backend before the
  /// seek-to-zero; refused, pause honestly in place
  /// without seeking at the old rate, and the retry
  /// confirms first (R3). The confirm is awaited, so the
  /// restart's identity is captured before it: a next /
  /// jump / pause-resume / seek / profile switch /
  /// stopForExtension landing during the confirm
  /// supersedes this restart, and neither its seek nor
  /// its honest pause may land on the replacement.
  /// Returns true only when the seek may proceed.
  Future<bool> _confirmRateForPreviousRestart() async {
    _ensureRateForIdentity(applyToBackend: false);
    if (_state != EchoPlaybackState.playing &&
        _state != EchoPlaybackState.paused) {
      // While resolving, the fresh open confirms the rate
      // and the seek is already a no-op.
      return true;
    }
    final generation = _generation;
    final entryId = currentEntryId;
    final transportIntent = _transportIntent;
    final seekIntent = _seekIntent;
    final confirmed = await _confirmUnconfirmedRate();
    if (_disposed ||
        generation != _generation ||
        entryId != currentEntryId ||
        transportIntent != _transportIntent ||
        seekIntent != _seekIntent) {
      return false;
    }
    if (!confirmed) {
      await _pauseLoadedForUnconfirmedRate();
      return false;
    }
    return true;
  }

  Future<void> previous() async {
    _abortCrossfade();
    if (_entries.isEmpty) return;
    if (_position > const Duration(seconds: 3) && !_needsResolve) {
      // Restart is a sounding path too (see
      // _confirmRateForPreviousRestart).
      if (!await _confirmRateForPreviousRestart()) return;
      await seek(Duration.zero);
      return;
    }
    if (_index <= 0) {
      if (_repeat == EchoRepeatMode.all && _entries.length > 1) {
        _index = _entries.length - 1;
        _needsResolve = false;
        _queueChanged();
        await _playCurrent();
      } else {
        // Seek-to-zero at the queue head: same confirm
        // before the seek when a track is loaded.
        if (!_needsResolve &&
            !await _confirmRateForPreviousRestart()) {
          return;
        }
        await seek(Duration.zero);
      }
      return;
    }
    _index--;
    _needsResolve = false;
    _queueChanged();
    await _playCurrent();
  }

  Future<void> _advance() async {
    if (_state != EchoPlaybackState.playing) return;
    if (_sleepAtEndOfTrack) {
      // Sleep at end of track: stop here, paused on the
      // finished entry with the queue whole, instead of
      // advancing or repeating. Resume replays this track
      // from the start through a fresh resolve; next is
      // the listener's explicit choice.
      _disarmSleepTimer();
      _resumeEntryId = null;
      _resumePosition = Duration.zero;
      final owner = _invalidateBackend();
      _needsResolve = true;
      _position = Duration.zero;
      _duration = Duration.zero;
      _transportDesiredPlaying = false;
      _setState(EchoPlaybackState.paused);
      await _stopBackend(owner: owner);
      return;
    }
    if (_repeat == EchoRepeatMode.one) {
      // Resolve fresh on every repeat; a stream URL is never
      // replayed from memory past its own lifetime.
      await _playCurrent();
      return;
    }
    if (_index + 1 >= _entries.length) {
      if (_repeat != EchoRepeatMode.all) {
        if (_preserveHiddenAtEnd) {
          await _endVisiblePreservingHidden();
        } else {
          await stop();
        }
        return;
      }
      if (_shuffle && _entries.length > 1) {
        // Reshuffle for the next lap, never opening with the
        // track that just finished.
        final last = current;
        final entries = [..._entries]..shuffle(_random);
        if (last != null &&
            echoTrackIdentity(entries.first.track) ==
                echoTrackIdentity(last)) {
          entries.add(entries.removeAt(0));
        }
        _entries = List.unmodifiable(entries);
      }
      _index = 0;
    } else {
      _index++;
    }
    _needsResolve = false;
    _queueChanged();
    await _playCurrent();
  }

  /// Stop means stop: generation invalidated, stream closed,
  /// queue cleared, idle published. Nothing seeds, buffers
  /// or resumes afterwards.
  Future<void> stop({bool clearPersistedQueue = true}) async {
    if (activeInstance == this) activeInstance = null;
    // A manual stop (and every stop routed through here:
    // profile switch, gate, extension) disarms the sleep
    // timer with the queue it was armed over.
    _disarmSleepTimer();
    _resumeEntryId = null;
    _resumePosition = Duration.zero;
    final owner = _invalidateBackend();
    _entries = const [];
    _sourceOrder = const [];
    _hidden = const [];
    _hiddenSourceOrder = const [];
    _isLive = false;
    _index = -1;
    _needsResolve = false;
    // Publish the cleared queue under the profile it belonged
    // to, before forgetting that profile.
    if (clearPersistedQueue) _queueChanged();
    _profileId = null;
    _viewerIdentity = null;
    _position = Duration.zero;
    _duration = Duration.zero;
    // Idle with no metadata is published before the backend
    // is awaited (MEDIUM-1): a hung native stop — e.g. on a
    // profile switch — never keeps the old profile's track
    // on screen, and the stop itself is bounded.
    _setState(EchoPlaybackState.idle);
    // The identity may have switched under this stop; the
    // new profile's rate loads now (session-only under
    // incognito), never the old profile's.
    _ensureRateForIdentity();
    _ensureCrossfadeForIdentity();
    _ensureGaplessForIdentity();
    _ensureReplayGainForIdentity();
    await _stopBackend(owner: owner);
  }

  /// Disable/master-off/remove of an extension: its entries
  /// — visible and hidden gated alike — are purged so a
  /// later next cannot resolve through a dead extension or
  /// keep showing its tracks, while every other extension's
  /// entries stay in the live queue and in the persisted
  /// snapshot (fix2 LOW: stopping one extension must not
  /// erase the rest of the saved queue). When it owned the
  /// current track, playback stops and the queue lands
  /// paused on the next surviving entry, never autoplaying.
  void stopForExtension(String artifactKey) {
    final visibleHit = _entries.any(
      (e) => e.track.extensionKey == artifactKey,
    );
    final hiddenHit = _hidden.any(
      (h) => h.entry.track.extensionKey == artifactKey,
    );
    if (!visibleHit && !hiddenHit) return;
    // The incoming track may belong to the stopped
    // extension; abort before entries move.
    _abortCrossfade();
    final oldEntries = _entries;
    final oldSource = _sourceOrder;
    final currentEntry =
        _index >= 0 && _index < _entries.length ? _entries[_index] : null;
    final currentHit = currentEntry?.track.extensionKey == artifactKey;
    _hidden = [
      for (final hidden in _hidden)
        if (hidden.entry.track.extensionKey != artifactKey) hidden,
    ];
    final hiddenKept = {for (final hidden in _hidden) hidden.entry.id};
    _hiddenSourceOrder = [
      for (final id in _hiddenSourceOrder)
        if (hiddenKept.contains(id)) id,
    ];
    _entries = List.unmodifiable([
      for (final entry in _entries)
        if (entry.track.extensionKey != artifactKey) entry,
    ]);
    final kept = {for (final entry in _entries) entry.id};
    _sourceOrder = [
      for (final id in _sourceOrder)
        if (kept.contains(id)) id,
    ];
    _reanchorHidden(oldEntries: oldEntries, oldSource: oldSource);
    if (!currentHit) {
      _index = currentEntry == null
          ? -1
          : _entries.indexWhere((e) => e.id == currentEntry.id);
      _queueChanged();
      notifyListeners();
      return;
    }
    // Current track's extension stopped: land paused on the
    // next surviving entry after it, else the previous one.
    // The running context ends here, so its sleep timer is
    // disarmed with it — an inherited timer must never
    // fire into whatever queue plays next — and a sleep-
    // kept position for the purged entry is dropped.
    _disarmSleepTimer();
    _resumeEntryId = null;
    _resumePosition = Duration.zero;
    final owner = _invalidateBackend();
    var landing = -1;
    final currentAt = oldEntries.indexWhere(
      (e) => e.id == currentEntry!.id,
    );
    for (var i = currentAt + 1; i < oldEntries.length; i++) {
      final at = _entries.indexWhere((e) => e.id == oldEntries[i].id);
      if (at >= 0) {
        landing = at;
        break;
      }
    }
    if (landing < 0) {
      for (var i = currentAt - 1; i >= 0; i--) {
        final at = _entries.indexWhere((e) => e.id == oldEntries[i].id);
        if (at >= 0) {
          landing = at;
          break;
        }
      }
    }
    _index = landing;
    _needsResolve = true;
    _position = Duration.zero;
    _duration = Duration.zero;
    _queueChanged();
    unawaited(_stopBackend(owner: owner));
    _transportDesiredPlaying = _entries.isEmpty ? null : false;
    _setState(
      _entries.isEmpty
          ? EchoPlaybackState.idle
          : EchoPlaybackState.paused,
    );
  }

  /// 18+ gate closed (MEDIUM-5): gated explicit entries move
  /// to hidden with exact anchors — titles leave the queue
  /// UI and next cannot reach them — while the persisted
  /// snapshot keeps them merged whole, so any later queue
  /// mutation preserves them and reopening the gate
  /// restores them in place. A gated current track lands
  /// paused on the next visible entry instead of discarding
  /// the whole queue. A current track unplayable for a
  /// non-explicit reason (adult-flagged extension, profile)
  /// still stops with the persisted queue preserved.
  void _handleAdultGateClosed({bool landOnVisible = true}) {
    // Gate closing aborts any overlap: the incoming track
    // may be the gated one even when the current is not.
    _abortCrossfade();
    // Gate closing cancels the sleep timer with the
    // playback it was armed over.
    cancelSleepTimer();
    final track = current;
    final hasGated = _entries.any((e) => _gated(e.track));
    if (!hasGated) {
      if (track != null && !_playable(track)) {
        unawaited(stop(clearPersistedQueue: false));
      }
      return;
    }
    final currentEntry =
        _index >= 0 && _index < _entries.length ? _entries[_index] : null;
    final currentGated = currentEntry != null && _gated(currentEntry.track);
    final fullPlay = _mergedEntries();
    final fullSource = _mergedSourceIds();
    _installFullQueue(fullPlay, fullSource, landingId: currentEntry?.id);
    if (currentGated) {
      if (!landOnVisible) _index = -1;
      final owner = _invalidateBackend();
      _needsResolve = true;
      _position = Duration.zero;
      _duration = Duration.zero;
      _queueChanged();
      unawaited(_stopBackend(owner: owner));
      _transportDesiredPlaying = _entries.isEmpty ? null : false;
      _setState(
        _entries.isEmpty
            ? EchoPlaybackState.idle
            : EchoPlaybackState.paused,
      );
      return;
    }
    if (track != null && !_playable(track)) {
      unawaited(stop(clearPersistedQueue: false));
      return;
    }
    // Upcoming gated entries purged to hidden; publishing
    // the merged queue proves the snapshot keeps them.
    _queueChanged();
    notifyListeners();
  }

  /// 18+ gate reopened (fix2 LOW): hidden entries return to
  /// the live queue at their exact play/source places. A
  /// queue that was all gated restores paused on its first
  /// track; a playing/paused queue keeps its current track
  /// and state. Nothing autoplays or resolves.
  void _handleAdultGateReopened() {
    if (_gateClosed || _hidden.isEmpty) return;
    final currentEntry =
        _index >= 0 && _index < _entries.length ? _entries[_index] : null;
    final fullPlay = _mergedEntries();
    final fullSource = _mergedSourceIds();
    _installFullQueue(fullPlay, fullSource, landingId: currentEntry?.id);
    if (currentEntry == null) {
      _needsResolve = true;
      _position = Duration.zero;
      _duration = Duration.zero;
      _queueChanged();
      _transportDesiredPlaying = false;
      _setState(EchoPlaybackState.paused);
      return;
    }
    _queueChanged();
    notifyListeners();
  }

  @override
  void dispose() {
    if (activeInstance == this) activeInstance = null;
    _manager.removeExtensionStoppedListener(stopForExtension);
    _manager.removePlaybackMustStopListener(_onPlaybackMustStop);
    _manager.removeAdultGateClosedListener(_handleAdultGateClosed);
    if (_manager.onAdultGateReopened == _handleAdultGateReopened) {
      _manager.onAdultGateReopened = null;
    }
    IncognitoMode.notifier.removeListener(_onIncognitoChanged);
    if (_manager.onSleepTimerMustCancel == cancelSleepTimer) {
      _manager.onSleepTimerMustCancel = null;
    }
    _disarmSleepTimer();
    // Abort the overlap without a volume restore: the
    // primary is disposed right below.
    _abortCrossfade(restoreVolume: false);
    _disposed = true;
    _invalidateBackend();
    unawaited(_completedSub?.cancel());
    unawaited(_positionSub?.cancel());
    unawaited(_durationSub?.cancel());
    unawaited(_backend.dispose());
    super.dispose();
  }
}
