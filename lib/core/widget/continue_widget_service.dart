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

/// Keeps the continue-watching widget current on Android and iOS
/// (ronde 75). Both surfaces render the same privacy-gated
/// [ContinueWidgetSnapshot]: real title/cover only on opt-in and
/// only for a non-Kids, non-NSFW-source, unmarked title; generic
/// otherwise; cleared totally on incognito or identity
/// transition. This closes the Android widget's old hole, which
/// printed the last title and cover for Kids/NSFW profiles too.
///
/// Sends are debounced, signature-deduped, throttled (a burst of
/// history writes cannot reload the widget timeline repeatedly;
/// native throttles reloads again), and generation-guarded: a
/// push that started before a clear can never land after it and
/// resurrect the previous identity's entry.
class ContinueWidgetService {
  ContinueWidgetService({
    required ContinueWidgetGate Function() gate,
    required HistoryEntry? Function() entry,
    required ContinueWidgetLabels Function() labels,
    required Future<void> Function(Map<String, Object?> payload) androidSender,
    required Future<void> Function(Map<String, Object?> payload) iosSender,
    PlatformInfo? platform,
    bool Function()? isTv,
  }) : _gate = gate,
       _entry = entry,
       _labels = labels,
       _androidSender = androidSender,
       _iosSender = iosSender,
       _platform = platform ?? PlatformInfo.system(),
       _isTv = isTv ?? (() => false);

  @visibleForTesting
  ContinueWidgetService.withPlatform(PlatformInfo platform)
    : _gate = (() => const ContinueWidgetGate()),
      _entry = (() => null),
      _labels = (() => ContinueWidgetLabels.english),
      _androidSender = ((_) async {}),
      _iosSender = ((_) async {}),
      _platform = platform,
      _isTv = (() => false);

  final ContinueWidgetGate Function() _gate;
  final HistoryEntry? Function() _entry;
  final ContinueWidgetLabels Function() _labels;
  final Future<void> Function(Map<String, Object?> payload) _androidSender;
  final Future<void> Function(Map<String, Object?> payload) _iosSender;
  final PlatformInfo _platform;
  final bool Function() _isTv;

  static const _channel = MethodChannel('zangetsu/widget');

  /// Default Android transport (the Kotlin widget channel).
  static Future<void> androidChannelSend(Map<String, Object?> payload) async {
    if (payload['kind'] == 'clear') {
      await _channel.invokeMethod('clear');
    } else {
      await _channel.invokeMethod('update', payload);
    }
  }

  bool get _supported =>
      (_platform.isAndroid || _platform.isIos) && !_isTv();

  Timer? _debounce;
  int _generation = 0;
  String? _lastSignature;
  DateTime? _lastSentAt;
  ImageUrl? _coverUrl;
  List<int>? _coverBytes;
  bool _initialized = false;

  Future<void> init() async {
    if (!_supported || _initialized) return;
    _initialized = true;
    if (Hive.isBoxOpen(WatchHistory.boxName)) {
      Hive.box<Map>(WatchHistory.boxName).watch().listen((_) => refresh());
    }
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

  /// Debounced rebuild (history/profile/prefs changed).
  void refresh() {
    if (!_supported) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), () => unawaited(_push()));
  }

  /// Immediate total clear (incognito on, identity transition).
  /// Also cancels any pending rebuild and invalidates in-flight
  /// pushes via the generation counter.
  Future<void> clearNow() async {
    if (!_supported) return;
    _debounce?.cancel();
    _generation++;
    _lastSignature = null;
    _coverUrl = null;
    _coverBytes = null;
    await _send(
      const ContinueWidgetSnapshot(
        kind: ContinueWidgetKind.clear,
        title: '',
        sub: '',
      ),
      generation: _generation,
    );
  }

  Future<void> _push() async {
    final generation = _generation;
    try {
      final snapshot = buildContinueWidgetSnapshot(
        _entry(),
        gate: _gate(),
        labels: _labels(),
      );
      if (snapshot.isClear) {
        await clearNow();
        return;
      }
      if (snapshot.signature == _lastSignature) return;
      // Throttle: at most one non-clear send per 10 seconds; a
      // burst coalesces into the trailing refresh instead.
      final last = _lastSentAt;
      if (last != null &&
          DateTime.now().difference(last) < const Duration(seconds: 10)) {
        refresh();
        return;
      }
      final cover = snapshot.kind == ContinueWidgetKind.titled
          ? await _cover(snapshot.coverUrl, snapshot.coverHeaders)
          : null;
      // A clear/transition landed while the cover downloaded:
      // this snapshot belongs to the previous identity.
      if (generation != _generation) return;
      _lastSignature = snapshot.signature;
      _lastSentAt = DateTime.now();
      await _send(snapshot, generation: generation, cover: cover);
    } catch (_) {
      // The widget is a nicety; never let it surface an error.
      _lastSignature = null;
    }
  }

  Future<void> _send(
    ContinueWidgetSnapshot snapshot, {
    required int generation,
    ({String? file, String? base64})? cover,
  }) async {
    if (generation != _generation) return;
    try {
      if (_platform.isAndroid &&
          snapshot.kind != ContinueWidgetKind.titled) {
        // A generic/empty/clear snapshot must not leave the
        // previous titled cover file on disk for a later read.
        try {
          final f = File(
            '${(await getApplicationSupportDirectory()).path}/widget_cover.img',
          );
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
      if (_platform.isAndroid) {
        await _androidSender({
          'kind': snapshot.kind.name,
          'title': snapshot.title,
          'sub': snapshot.sub,
          'progress': snapshot.progress,
          'cover': cover?.file,
          'source': snapshot.sourceId,
          'show': snapshot.showId,
        });
      } else if (_platform.isIos) {
        await _iosSender({
          'kind': snapshot.kind.name,
          'title': snapshot.title,
          'sub': snapshot.sub,
          'progress': snapshot.progress,
          'coverBase64': cover?.base64,
        });
      }
    } catch (_) {
      _lastSignature = null;
    }
  }

  /// Cover bytes for a titled snapshot, fetched with the source
  /// headers and capped; Android also gets a file (its widget
  /// reads a path), iOS gets base64 (native downscales/caps into
  /// the App Group). Re-downloaded only when the URL changes.
  Future<({String? file, String? base64})?> _cover(
    ImageUrl? url,
    Map<String, String>? headers,
  ) async {
    if (url == null || url.isEmpty) return null;
    try {
      if (_coverUrl != url || _coverBytes == null) {
        final response = await NetworkClientProfile.unbounded
            .create()
            .get<List<int>>(
              url,
              options: Options(
                headers: headers,
                responseType: ResponseType.bytes,
                receiveTimeout: const Duration(seconds: 8),
                sendTimeout: const Duration(seconds: 8),
              ),
            );
        final bytes = response.data;
        if (bytes == null || bytes.isEmpty || bytes.length > 1500000) {
          return null;
        }
        _coverUrl = url;
        _coverBytes = bytes;
      }
      final bytes = _coverBytes!;
      String? file;
      if (_platform.isAndroid) {
        final f = File(
          '${(await getApplicationSupportDirectory()).path}/widget_cover.img',
        );
        await f.writeAsBytes(bytes, flush: true);
        file = f.path;
      }
      return (file: file, base64: _platform.isIos ? base64Encode(bytes) : null);
    } catch (_) {
      return null;
    }
  }
}
