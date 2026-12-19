/// Sequenced, host-authenticated playback sync for Watch Party (C2).
///
/// The room channel is a shared broadcast bus: before this layer, any
/// channel member could emit a `host_state` payload and every viewer
/// would apply it (spoofed play/pause/seek), and out-of-order or
/// replayed beats could yank viewers backwards. Events now carry the
/// host id plus a per-host monotonic sequence; receivers accept only
/// the current host's strictly newer events.
///
/// Position extrapolation is anchored on RECEIPT time, not the host's
/// wall clock, so clock skew between devices cannot inject drift:
/// expected = position + (localNow - receivedAt) * rate while playing.
/// The one-way network delay remains as a small constant lag, which
/// the heartbeat + drift policy below continuously absorbs.
library;

enum WatchSyncKind { heartbeat, play, pause, seek, rate }

extension WatchSyncKindWire on WatchSyncKind {
  String get wire => name;
  static WatchSyncKind? fromWire(Object? v) => switch (v) {
    'heartbeat' => WatchSyncKind.heartbeat,
    'play' => WatchSyncKind.play,
    'pause' => WatchSyncKind.pause,
    'seek' => WatchSyncKind.seek,
    'rate' => WatchSyncKind.rate,
    _ => null,
  };
}

/// One authoritative playback state emitted by the room host.
class WatchSyncEvent {
  const WatchSyncEvent({
    required this.seq,
    required this.hostId,
    required this.kind,
    required this.positionMs,
    required this.rate,
    required this.playing,
    required this.sentAtMs,
  });

  /// Per-host monotonic sequence (starts at 1 for each host tenure).
  final int seq;
  final String hostId;
  final WatchSyncKind kind;
  final int positionMs;
  final double rate;
  final bool playing;

  /// Host wall clock at send time. Diagnostic / staleness only; never
  /// used for extrapolation (receipt anchoring, see library doc).
  final int sentAtMs;

  static const int maxPositionMs = 24 * 60 * 60 * 1000;
  static const double minRate = 0.25;
  static const double maxRate = 4.0;

  Map<String, dynamic> toPayload() => {
    'v': 2,
    'seq': seq,
    'host': hostId,
    'kind': kind.wire,
    'pos': positionMs,
    'rate': rate,
    'playing': playing,
    'at': sentAtMs,
  };

  /// Strict parse: any malformed, out-of-range, or legacy (v1,
  /// unauthenticated) payload returns null and must be dropped.
  static WatchSyncEvent? fromPayload(Map<String, dynamic> p) {
    if (p['v'] != 2) return null;
    final seq = p['seq'];
    final host = p['host'];
    final kind = WatchSyncKindWire.fromWire(p['kind']);
    final pos = p['pos'];
    final rate = p['rate'];
    final playing = p['playing'];
    final at = p['at'];
    if (seq is! int || seq < 1) return null;
    if (host is! String || host.isEmpty || host.length > 128) return null;
    if (kind == null) return null;
    if (pos is! int || pos < 0 || pos > maxPositionMs) return null;
    if (rate is! num || !rate.isFinite) return null;
    final r = rate.toDouble();
    if (r < minRate || r > maxRate) return null;
    if (playing is! bool) return null;
    if (at is! int || at <= 0) return null;
    // Kind/state coherence: a pause event that claims playing (or a
    // play event that claims paused) is a spoof/bug, not a state.
    if (kind == WatchSyncKind.pause && playing) return null;
    if (kind == WatchSyncKind.play && !playing) return null;
    return WatchSyncEvent(
      seq: seq,
      hostId: host,
      kind: kind,
      positionMs: pos,
      rate: r,
      playing: playing,
      sentAtMs: at,
    );
  }

  /// Expected host position at local time [localNowMs], given this
  /// event was received at local time [receivedAtMs].
  int expectedPositionMs({required int receivedAtMs, required int localNowMs}) {
    if (!playing) return positionMs;
    final elapsed = localNowMs - receivedAtMs;
    if (elapsed <= 0) return positionMs;
    final ms = positionMs + (elapsed * rate).round();
    return ms > maxPositionMs ? maxPositionMs : ms;
  }
}

/// Receiver-side acceptance state for one room. A host change resets
/// the sequence window (the new host starts its own tenure at seq 1);
/// within a tenure, replays and out-of-order events are dropped.
class WatchSyncReceiver {
  String? _hostId;
  int _lastSeq = 0;

  int get lastSeq => _lastSeq;
  String? get hostId => _hostId;

  void reset() {
    _hostId = null;
    _lastSeq = 0;
  }

  /// True iff [event] is from the room's current host and strictly
  /// newer than everything accepted so far in this tenure.
  bool accept(WatchSyncEvent event, {required String currentHostId}) {
    if (currentHostId.isEmpty || event.hostId != currentHostId) return false;
    if (_hostId != currentHostId) {
      _hostId = currentHostId;
      _lastSeq = 0;
    }
    if (event.seq <= _lastSeq) return false;
    _lastSeq = event.seq;
    return true;
  }
}

/// What a viewer should do about the gap between its local position
/// and the host's expected position.
enum WatchDriftAction {
  /// Close enough; keep the exact host rate.
  none,

  /// Nudge playback rate (no seek) to converge smoothly.
  softRate,

  /// Drift too large; seek to the expected position.
  hardSeek,

  /// Explicit play/pause/seek/rate event: apply immediately.
  applyEvent,
}

class WatchDriftDecision {
  const WatchDriftDecision(this.action, this.rateFactor);
  final WatchDriftAction action;

  /// Multiplier on the host rate for [WatchDriftAction.softRate]
  /// (1.0 otherwise). Bounded so correction never feels like a
  /// speed change: at most +/-10%.
  final double rateFactor;
}

const int kWatchDriftIgnoreMs = 350;
const int kWatchDriftHardSeekMs = 2500;

/// Drift policy. Explicit transport events always apply at once;
/// heartbeats converge gently: ignore sub-350ms jitter, rate-nudge
/// up to 2.5s, hard-seek beyond that.
WatchDriftDecision decideWatchDrift({
  required WatchSyncKind kind,
  required int localMs,
  required int expectedMs,
}) {
  if (kind != WatchSyncKind.heartbeat) {
    return const WatchDriftDecision(WatchDriftAction.applyEvent, 1.0);
  }
  final drift = expectedMs - localMs; // >0: viewer behind host
  final abs = drift.abs();
  if (abs <= kWatchDriftIgnoreMs) {
    return const WatchDriftDecision(WatchDriftAction.none, 1.0);
  }
  if (abs > kWatchDriftHardSeekMs) {
    return const WatchDriftDecision(WatchDriftAction.hardSeek, 1.0);
  }
  // Linear nudge: 350ms -> ~1.4%, 2500ms -> 10% (clamped).
  final factor = (1.0 + drift / 25000.0).clamp(0.9, 1.1);
  return WatchDriftDecision(WatchDriftAction.softRate, factor);
}
