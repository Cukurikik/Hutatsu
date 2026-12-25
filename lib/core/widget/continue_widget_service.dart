import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:hutatsu/core/network/network_client.dart';
import 'package:path_provider/path_provider.dart';

import '../platform/platform_info.dart';
import '../playback/watch_history.dart';
import '../privacy/incognito_mode.dart';
import 'continue_widget_snapshot.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// "Episode 12 · 9 min left" — the widget's second line. Without a known
/// duration there is no time left to show, so it is just the episode.
String continueLine({
  double? number,
  required Duration duration,
  required Duration position,
}) => continueEpisodeLine(
  number: number,
  duration: duration,
  position: position,
  labels: ContinueWidgetLabels.english,
);

/// Fetches cover bytes for a titled snapshot, or null on any
/// failure. Injectable so tests never touch the network.
typedef ContinueWidgetCoverFetcher =
    Future<List<int>?> Function(ImageUrl url, Map<String, String>? headers);

/// Longest cover body the widget will accept (fix M2: enforced
/// while streaming, not after the whole body is in memory).
const int continueWidgetCoverCapBytes = 1500000;

/// Collects [stream] up to [cap] bytes; the moment the cap is
/// exceeded the subscription is cancelled and null returns, so
/// a hostile/huge cover body never sits fully in memory (M2).
Future<List<int>?> collectCappedBytes(
  Stream<List<int>> stream,
  int cap,
) async {
  final bytes = <int>[];
  await for (final chunk in stream) {
    if (bytes.length + chunk.length > cap) return null;
    bytes.addAll(chunk);
  }
  return bytes.isEmpty ? null : bytes;
}

/// FNV-1a hash of [bytes] as hex, with the length mixed in:
/// two covers of the same byte count hash differently, so a
/// stamp/filename built from this cannot confuse them (M6).
String continueWidgetCoverStamp(List<int> bytes) {
  var hash = 0xcbf29ce484222325;
  for (final b in bytes) {
    hash ^= b;
    hash = (hash * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
  }
  return '${bytes.length}-${hash.toRadixString(16)}';
}

/// Keeps the continue-watching widget current on Android and iOS
/// (ronde 75). Both surfaces render the same privacy-gated
/// [ContinueWidgetSnapshot]: real title/cover only on opt-in and
/// only for a non-Kids, proven-safe-source, unmarked title;
/// generic otherwise; cleared totally on incognito or identity
/// transition. This closes the Android widget's old hole, which
/// printed the last title and cover for Kids/NSFW profiles too.
///
/// Every push — rebuild or clear — runs through one serialized
/// queue (fix H3): a send already in flight finishes before the
/// clear behind it starts, and generation checks drop queued
/// pushes from a previous identity, so a titled snapshot can
/// never land after its clear and resurrect the old entry.
/// Sends are debounced, signature-deduped and throttled, except
/// a downgrade from titled to generic/empty, which bypasses the
/// throttle and forces a native reload (fix H1): the title the
/// user just revoked must not linger for a throttle window.
class ContinueWidgetService {
  ContinueWidgetService({
    required ContinueWidgetGate Function() gate,
    required HistoryEntry? Function() entry,
    required ContinueWidgetLabels Function() labels,
    required Future<void> Function(Map<String, Object?> payload) androidSender,
    required Future<void> Function(Map<String, Object?> payload) iosSender,
    PlatformInfo? platform,
    bool Function()? isTv,
    ContinueWidgetCoverFetcher? coverFetcher,
    DateTime Function()? now,
    Duration debounceDuration = const Duration(seconds: 2),
    Duration throttleDuration = const Duration(seconds: 10),
    Duration coverFailureCooldown = const Duration(hours: 1),
  }) : _gate = gate,
       _entry = entry,
       _labels = labels,
       _androidSender = androidSender,
       _iosSender = iosSender,
       _platform = platform ?? PlatformInfo.system(),
       _isTv = isTv ?? (() => false),
       _coverFetcher = coverFetcher ?? _streamingCoverFetch,
       _now = now ?? DateTime.now,
       _debounceDuration = debounceDuration,
       _throttleDuration = throttleDuration,
       _coverFailureCooldown = coverFailureCooldown;

  @visibleForTesting
  ContinueWidgetService.withPlatform(PlatformInfo platform)
    : _gate = (() => const ContinueWidgetGate()),
      _entry = (() => null),
      _labels = (() => ContinueWidgetLabels.english),
      _androidSender = ((_) async {}),
      _iosSender = ((_) async {}),
      _platform = platform,
      _isTv = (() => false),
      _coverFetcher = ((_, _) async => null),
      _now = DateTime.now,
      _debounceDuration = const Duration(seconds: 2),
      _throttleDuration = const Duration(seconds: 10),
      _coverFailureCooldown = const Duration(hours: 1);

  final ContinueWidgetGate Function() _gate;
  final HistoryEntry? Function() _entry;
  final ContinueWidgetLabels Function() _labels;
  final Future<void> Function(Map<String, Object?> payload) _androidSender;
  final Future<void> Function(Map<String, Object?> payload) _iosSender;
  final PlatformInfo _platform;
  final bool Function() _isTv;
  final ContinueWidgetCoverFetcher _coverFetcher;
  final DateTime Function() _now;
  final Duration _debounceDuration;
  final Duration _throttleDuration;
  final Duration _coverFailureCooldown;

  static const _channel = MethodChannel('hutatsu/widget');

  /// Default Android transport (the Kotlin widget channel).
  static Future<void> androidChannelSend(Map<String, Object?> payload) async {
    if (payload['kind'] == 'clear') {
      await _channel.invokeMethod('clear');
    } else {
      await _channel.invokeMethod('update', payload);
    }
  }

  /// Default cover fetch (fix M2): streamed with the cap
  /// enforced chunk by chunk, never buffered whole first.
  static Future<List<int>?> _streamingCoverFetch(
    ImageUrl url,
    Map<String, String>? headers,
  ) async {
    final response = await NetworkClientProfile.unbounded
        .create()
        .get<ResponseBody>(
          url,
          options: Options(
            headers: headers,
            responseType: ResponseType.stream,
            receiveTimeout: const Duration(seconds: 8),
            sendTimeout: const Duration(seconds: 8),
          ),
        );
    final body = response.data;
    if (body == null) return null;
    final declared = int.tryParse(
      response.headers.value(Headers.contentLengthHeader) ?? '',
    );
    if (declared != null && declared > continueWidgetCoverCapBytes) {
      await body.stream.listen(null).cancel();
      return null;
    }
    return collectCappedBytes(body.stream, continueWidgetCoverCapBytes);
  }

  bool get _supported =>
      (_platform.isAndroid || _platform.isIos) && !_isTv();

  Timer? _debounce;
  Timer? _coverRetry;
  int _generation = 0;
  String? _lastSignature;
  ContinueWidgetKind? _lastSentKind;
  bool _hasSent = false;
  DateTime? _lastSentAt;
  bool _lastCoverMissing = false;
  String? _coverKey;
  List<int>? _coverBytes;
  String? _coverFailedKey;
  DateTime? _coverFailedAt;
  bool _initialized = false;

  /// The one serialized push queue (fix H3). Tasks run in
  /// enqueue order; a failed task never poisons the chain.
  Future<void> _queue = Future<void>.value();

  Future<void> _enqueue(Future<void> Function() task) {
    final run = _queue.then((_) => task());
    _queue = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<void> init() async {
    if (!_supported || _initialized) return;
    _initialized = true;
    _watchHistory();
    IncognitoMode.notifier.addListener(() {
      // Incognito clears totally and immediately; leaving it
      // rebuilds under the live gate.
      if (IncognitoMode.on) {
        unawaited(clearNow());
      } else {
        refresh();
      }
    });
    refresh();
  }

  // The history box may already be open under a foreign value
  // type by another store; a plain Hive.box<Map> then throws in
  // init and the widget never starts. Only the shapes history
  // rows can live in are watched; anything else is left alone
  // and refresh still runs. A closed box is not reopened here.
  void _watchHistory() {
    if (!Hive.isBoxOpen(WatchHistory.boxName)) return;
    for (final watch in <Stream<dynamic> Function()>[
      () => Hive.box<Map>(WatchHistory.boxName).watch(),
      () => Hive.box<dynamic>(WatchHistory.boxName).watch(),
      () => Hive.box<Object?>(WatchHistory.boxName).watch(),
      () => Hive.box<Object>(WatchHistory.boxName).watch(),
    ]) {
      try {
        watch().listen((_) => refresh());
        return;
      } catch (_) {
        /* not this box type */
      }
    }
  }

  /// Debounced rebuild (history/profile/prefs changed).
  void refresh() {
    if (!_supported) return;
    _debounce?.cancel();
    _debounce = Timer(_debounceDuration, () {
      final generation = _generation;
      unawaited(_enqueue(() => _push(generation)));
    });
  }

  /// Immediate rebuild through the same queue (tests; production
  /// goes through [refresh]/[clearNow]).
  @visibleForTesting
  Future<void> pushNow() {
    if (!_supported) return Future<void>.value();
    final generation = _generation;
    return _enqueue(() => _push(generation));
  }

  /// Immediate total clear (incognito on, identity transition).
  /// Cancels any pending rebuild, invalidates queued/in-flight
  /// pushes via the generation counter, and queues behind any
  /// send already in flight so the clear lands last (H3).
  Future<void> clearNow() {
    if (!_supported) return Future<void>.value();
    _debounce?.cancel();
    _coverRetry?.cancel();
    _generation++;
    final generation = _generation;
    _lastSignature = null;
    _lastCoverMissing = false;
    _coverKey = null;
    _coverBytes = null;
    _coverFailedKey = null;
    _coverFailedAt = null;
    return _enqueue(() => _sendClear(generation));
  }

  Future<void> _sendClear(int generation) async {
    try {
      await _send(
        const ContinueWidgetSnapshot(
          kind: ContinueWidgetKind.clear,
          title: '',
          sub: '',
        ),
        generation: generation,
        forceReload: true,
      );
    } catch (_) {
      // Honest retry state (M6): signature already forgotten by
      // clearNow, throttle reset so the next refresh re-clears
      // instead of believing the cover/snapshot is gone.
      _lastSignature = null;
      _lastSentAt = null;
      return;
    }
    if (generation == _generation) {
      _lastSentKind = ContinueWidgetKind.clear;
      _hasSent = true;
      // A clear does not start the throttle window: the generic
      // rebuild right behind it (opt-out, identity switch) must
      // land promptly, not 10 s later.
      _lastSentAt = null;
    }
  }

  ContinueWidgetSnapshot _build() =>
      buildContinueWidgetSnapshot(_entry(), gate: _gate(), labels: _labels());

  Future<void> _push(int generation) async {
    if (generation != _generation) return;
    try {
      final snapshot = _build();
      if (snapshot.isClear) {
        // Already inside the queue: clear inline, never enqueue
        // from within a queued task (that would self-deadlock).
        _generation++;
        await _sendClear(_generation);
        return;
      }
      // Fix H1: leaving titled for generic/empty revokes a title
      // already on screen — never throttle that, and force the
      // native reload.
      final downgrade =
          _lastSentKind == ContinueWidgetKind.titled &&
          snapshot.kind != ContinueWidgetKind.titled;
      if (snapshot.signature == _lastSignature &&
          !(_lastCoverMissing && _coverRetryDue())) {
        return;
      }
      // Throttle: at most one ordinary send per window; a burst
      // coalesces into the trailing refresh instead, so the
      // final state always lands (H1 trailing).
      final last = _lastSentAt;
      if (!downgrade &&
          last != null &&
          _now().difference(last) < _throttleDuration) {
        refresh();
        return;
      }
      final cover = snapshot.kind == ContinueWidgetKind.titled
          ? await _cover(snapshot.coverUrl, snapshot.coverHeaders)
          : null;
      // A clear/transition landed while the cover downloaded:
      // this snapshot belongs to the previous identity (H3).
      if (generation != _generation) return;
      // Rebuild under the live gate/entry before sending: a
      // profile flip during the cover fetch that no clear
      // invalidated (adult A -> adult B) must not send A's
      // snapshot under B; rebuild trailing instead (H3/H4).
      final rebuilt = _build();
      if (rebuilt.isClear) {
        _generation++;
        await _sendClear(_generation);
        return;
      }
      if (rebuilt.signature != snapshot.signature) {
        refresh();
        return;
      }
      _lastSignature = snapshot.signature;
      _lastCoverMissing =
          snapshot.kind == ContinueWidgetKind.titled &&
          snapshot.coverUrl != null &&
          cover == null;
      _lastSentAt = _now();
      // Force the native reload on a downgrade, on the first
      // send after launch (a throttled change may have died
      // with the previous process before its trailing reload
      // fired, and native signature dedupe would otherwise
      // keep the stale timeline), and on the rebuild right
      // after a clear (fix H1).
      final forceReload =
          downgrade ||
          !_hasSent ||
          _lastSentKind == ContinueWidgetKind.clear;
      await _send(snapshot, generation: generation, cover: cover,
          forceReload: forceReload);
      if (generation == _generation) {
        _lastSentKind = snapshot.kind;
        _hasSent = true;
      }
    } catch (_) {
      // The widget is a nicety; never let it surface an error.
      // Forget the signature/throttle so the next refresh
      // retries honestly instead of believing it landed (M6).
      _lastSignature = null;
      _lastSentAt = null;
    }
  }

  bool _coverRetryDue() {
    final failedAt = _coverFailedAt;
    if (failedAt == null) return true;
    return _now().difference(failedAt) >= _coverFailureCooldown;
  }

  Future<void> _send(
    ContinueWidgetSnapshot snapshot, {
    required int generation,
    ({String? file, String? base64, bool cleanupFailed})? cover,
    bool forceReload = false,
  }) async {
    if (generation != _generation) return;
    if (_platform.isAndroid) {
      await _androidSender({
        'kind': snapshot.kind.name,
        'title': snapshot.title,
        'sub': snapshot.sub,
        'progress': snapshot.progress,
        'cover': cover?.file,
        'source': snapshot.sourceId,
        'show': snapshot.showId,
        'forceReload': forceReload,
      });
      // A generic/empty/clear snapshot must not leave the
      // previous titled cover file on disk for a later read.
      // Sent first (the downgrade/clear must land even if the
      // delete fails), then a failed delete throws so the
      // signature is forgotten and the retry really happens
      // instead of pretending the file is gone (fix M6).
      if (snapshot.kind != ContinueWidgetKind.titled &&
          !await _deleteCoverFiles()) {
        throw StateError('widget cover delete failed');
      }
      if (cover?.cleanupFailed ?? false) {
        throw StateError('stale widget cover delete failed');
      }
    } else if (_platform.isIos) {
      await _iosSender({
        'kind': snapshot.kind.name,
        'title': snapshot.title,
        'sub': snapshot.sub,
        'progress': snapshot.progress,
        'coverBase64': cover?.base64,
        'forceReload': forceReload,
      });
    }
  }

  /// Deletes Android cover files (legacy fixed name and hashed
  /// names), optionally keeping [keep]. False when any delete
  /// failed — the caller reports that honestly (M6).
  Future<bool> _deleteCoverFiles({String? keep}) async {
    try {
      final dir = await getApplicationSupportDirectory();
      var ok = true;
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        if (!name.startsWith('widget_cover') || !name.endsWith('.img')) {
          continue;
        }
        if (keep != null && entity.path == keep) continue;
        try {
          await entity.delete();
        } catch (_) {
          ok = false;
        }
      }
      return ok;
    } catch (_) {
      return false;
    }
  }

  /// Cover bytes for a titled snapshot, fetched with the source
  /// headers and stream-capped (M2); Android also gets a
  /// hash-named file (its widget reads a path, and a new cover
  /// can never alias the old file's stamp, M6), iOS gets base64
  /// (native downscales/caps into the App Group). Re-downloaded
  /// only when the URL/headers change; a failed URL is negative-
  /// cached for the cooldown instead of refetching on every
  /// history write, then retried once (M2).
  Future<({String? file, String? base64, bool cleanupFailed})?> _cover(
    ImageUrl? url,
    Map<String, String>? headers,
  ) async {
    if (url == null || url.isEmpty) return null;
    final key = '$url|${headers?.entries.map((e) => '${e.key}:${e.value}').join(',') ?? ''}';
    try {
      if (_coverKey != key || _coverBytes == null) {
        if (_coverFailedKey == key && !_coverRetryDue()) return null;
        final bytes = await _coverFetcher(url, headers);
        if (bytes == null ||
            bytes.isEmpty ||
            bytes.length > continueWidgetCoverCapBytes) {
          _rememberCoverFailure(key);
          return null;
        }
        _coverKey = key;
        _coverBytes = bytes;
        _coverFailedKey = null;
        _coverFailedAt = null;
      }
      final bytes = _coverBytes!;
      String? file;
      var cleanupFailed = false;
      if (_platform.isAndroid) {
        final dir = await getApplicationSupportDirectory();
        final f = File(
          '${dir.path}/widget_cover_${continueWidgetCoverStamp(bytes)}.img',
        );
        await f.writeAsBytes(bytes, flush: true);
        file = f.path;
        cleanupFailed = !await _deleteCoverFiles(keep: file);
      }
      return (
        file: file,
        base64: _platform.isIos ? base64Encode(bytes) : null,
        cleanupFailed: cleanupFailed,
      );
    } catch (_) {
      _rememberCoverFailure(key);
      return null;
    }
  }

  void _rememberCoverFailure(String key) {
    _coverFailedKey = key;
    _coverFailedAt = _now();
    _coverRetry?.cancel();
    // Trailing retry once the negative cache expires, so a
    // transient failure heals without waiting for a history
    // write; signature dedupe lets that push through (M2).
    _coverRetry = Timer(_coverFailureCooldown, refresh);
  }
}
