import 'dart:async';

import 'danmaku_overlay.dart';
import 'danmaku_provider.dart';

/// Danmaku overlay session for native player surfaces with no Flutter
/// layer above the video: AVPlayer (Apple TV / tvOS) and the Android
/// TV native ExoPlayer activity (`nativeExo`).
///
/// Dart stays the gate authority, exactly as on the phone and the
/// ExoPlayer platform-view TV surfaces: a provider is queried only
/// after an explicit opt-in AND the fail-closed [DanmakuGateContext]
/// is open (loaded identity, non-Kids profile, incognito off, and a
/// proven-safe title or the 18+ toggle). The loaded, normalised items
/// are then handed to the native renderer in one payload; the native
/// side only schedules them against the player clock and draws them. Closing
/// the gate (Kids switch, incognito on, opt-in off, 18+ toggle off)
/// pushes a clear payload, invalidates any in-flight load, and drops
/// the feed — reopening reloads instead of resurrecting comments
/// fetched under an older identity/profile state.
///
/// The production registry is read, never written, here: it stays
/// empty until a real source is chosen, so display-allowed still
/// means an honest empty overlay. Item text is never logged.

/// Pushes one overlay payload to the native renderer. The payload is
/// `displayAllowed` (bool), `episodeIndex` (int), and `items` (list of
/// `offsetMs`/`text`/`type`/`color` maps). A clear payload has
/// `displayAllowed: false` and no items.
typedef NativeDanmakuSend = Future<void> Function(
  Map<String, Object?> payload,
);

/// AVPlayer-era name for [NativeDanmakuSend], kept for the tvOS wiring.
typedef AvPlayerDanmakuSend = NativeDanmakuSend;

/// Encodes normalised timed items for the native renderer, applying
/// the same caps/sanitisation as the Flutter overlay one more time at
/// the trust boundary (the channel payload is what native draws, so it
/// must be safe even if a future caller bypasses the registry).
List<Map<String, Object?>> encodeNativeDanmakuItems(
  Iterable<DanmakuTimedItem> raw,
) {
  final out = <Map<String, Object?>>[];
  for (final timed in raw) {
    if (out.length >= kDanmakuMaxTimedItems) break;
    if (timed.offset.isNegative) continue;
    final text = sanitizeDanmakuText(timed.item.text);
    if (text == null) continue;
    out.add({
      'offsetMs': timed.offset.inMilliseconds,
      'text': text,
      'type': timed.item.type.name,
      'color': timed.item.color.toARGB32(),
    });
  }
  out.sort(
    (a, b) => (a['offsetMs']! as int).compareTo(b['offsetMs']! as int),
  );
  return out;
}

/// AVPlayer-era name for [encodeNativeDanmakuItems].
List<Map<String, Object?>> encodeAvPlayerDanmakuItems(
  Iterable<DanmakuTimedItem> raw,
) => encodeNativeDanmakuItems(raw);

/// One native-surface danmaku session: gate/opt-in/request state in, native
/// payloads out. The host calls [update] whenever the episode, opt-in,
/// or gate changes, and [dispose] when the native player closes.
class NativeDanmakuSession {
  NativeDanmakuSession({required this.registry, required this.send});

  final DanmakuProviderRegistry registry;
  final NativeDanmakuSend send;

  DanmakuRequest? _request;
  int _episodeIndex = -1;
  bool _enabled = false;
  bool _disposed = false;
  int _generation = 0;
  String? _loadedKey;
  String? _loadingKey;
  Future<void>? _loadFuture;
  List<Map<String, Object?>> _items = const [];

  /// Whether danmaku may display right now (opt-in + gate open).
  bool get displayAllowed => _enabled;

  /// Items currently held for the native renderer (diagnostics/tests).
  int get itemCount => _items.length;

  Map<String, Object?> _payload({required bool allowed}) => {
    'displayAllowed': allowed,
    'episodeIndex': _episodeIndex,
    'items': allowed ? _items : const <Map<String, Object?>>[],
  };

  void _push({required bool allowed}) {
    // Decorative surface: a channel failure (player already gone)
    // must never disturb playback or surface as an unhandled error.
    unawaited(send(_payload(allowed: allowed)).catchError((Object _) {}));
  }

  /// Re-evaluates the session against fresh host state. A provider
  /// load starts only in the enabled state; closing the gate clears
  /// the native overlay immediately.
  void update({
    required DanmakuRequest request,
    required int episodeIndex,
    required bool optIn,
    required DanmakuGateContext gate,
  }) {
    if (_disposed) return;
    final enabled = optIn && gate.canShow;
    final requestChanged = _request?.key != request.key;
    _request = request;
    _episodeIndex = episodeIndex;

    if (!enabled) {
      if (_enabled || _items.isNotEmpty || _loadingKey != null) {
        _generation++;
        _items = const [];
        _loadedKey = null;
        _loadingKey = null;
        _loadFuture = null;
        _push(allowed: false);
      }
      _enabled = false;
      return;
    }

    final wasEnabled = _enabled;
    _enabled = true;
    if (requestChanged &&
        (wasEnabled || _items.isNotEmpty || _loadingKey != null)) {
      // Episode/category changed under an open gate: clear the old
      // episode's comments from the native layer before loading the
      // new feed, so they can never render over the wrong episode.
      _generation++;
      _items = const [];
      _loadedKey = null;
      _loadingKey = null;
      _loadFuture = null;
      _push(allowed: false);
    }
    if ((!wasEnabled || requestChanged) && _loadingKey != request.key) {
      _loadFuture = _load(request);
      unawaited(_loadFuture);
    }
  }

  Future<void> _load(DanmakuRequest request) async {
    final generation = _generation;
    _loadingKey = request.key;
    final items = await registry.load(request);
    if (_disposed ||
        generation != _generation ||
        !_enabled ||
        _request?.key != request.key) {
      // Gate closed, episode changed, or session ended while loading:
      // the result is dropped, never pushed to the native layer.
      return;
    }
    _loadingKey = null;
    _loadedKey = request.key;
    _items = encodeNativeDanmakuItems(items);
    _push(allowed: true);
  }

  /// The payload a freshly presented native player should render,
  /// waiting for an in-flight load so the initial pull is not an
  /// empty overlay that only fills in on the next gate flip. Returns
  /// the clear payload whenever the gate is closed.
  Future<Map<String, Object?>> currentPayload() async {
    if (_disposed || !_enabled) return _payload(allowed: false);
    final pending = _loadFuture;
    if (pending != null && _loadedKey != _request?.key) {
      await pending;
    }
    if (_disposed || !_enabled) return _payload(allowed: false);
    return _payload(allowed: true);
  }

  /// Ends the session: invalidates any load and clears the native
  /// overlay (best effort — the player may already be gone).
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _generation++;
    _items = const [];
    _loadedKey = null;
    _loadingKey = null;
    _loadFuture = null;
    if (_enabled) _push(allowed: false);
    _enabled = false;
  }
}

/// AVPlayer-era name for [NativeDanmakuSession], kept for the tvOS wiring.
typedef AvPlayerDanmakuSession = NativeDanmakuSession;
