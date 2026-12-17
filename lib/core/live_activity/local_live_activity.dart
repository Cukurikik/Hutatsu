import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show Locale, WidgetsBinding;

import '../../l10n/app_localizations.dart';
import '../../l10n/app_localizations_en.dart';
import '../download/download_record.dart';
import '../locale/locale_controller.dart';
import '../platform/apple_tv.dart';

/// Ronde 72: iOS Live Activity / Dynamic Island for LOCAL downloads and
/// local playback, extending the existing RemoteActivity WidgetKit target.
///
/// Privacy is the design centre, because a Lock Screen is readable by anyone
/// holding the phone:
/// - Download records carry no genre/rating, so a download title can never
///   be proven safe; the headline is therefore always the generic localized
///   "Downloading" label, even when the user opted in to showing titles.
/// - Playback titles show only when the caller proves the title safe
///   ([PlaybackActivityInput.provenSafe]) AND the user opted in
///   (PlaybackPrefs.liveActivityShowTitles, default off).
/// - Incognito ends the activity immediately; a Kids profile only ever gets
///   the generic label. Profile switch / logout call [endNow].
/// - No cover URL, stream URL or token ever enters the snapshot.
///
/// Degradation is honest: Android, tvOS and non-iOS are a no-op here, and
/// iOS < 16.2 is a no-op in the native bridge (`#available` guard). Updates
/// are local only (native `pushType: nil`, no APNs), so a snapshot can go
/// stale; staleSeconds says when the widget must label itself stale instead
/// of inventing an ETA. HLS downloads (foreground-service isolate) go stale
/// sooner than MP4/torrent downloads the OS keeps moving.

/// Localized labels, resolved in Dart (single source: the 12 ARB files) and
/// passed to the widget as plain strings, so the extension needs no
/// Localizable.strings copy that could drift from the app.
class LocalActivityLabels {
  const LocalActivityLabels({
    required this.downloading,
    required this.nowPlaying,
    required this.paused,
    required this.queued,
    required this.downloadsCount,
  });

  final String downloading;
  final String nowPlaying;
  final String paused;
  final String queued;
  final String Function(int count) downloadsCount;

  /// Labels in the app's chosen (else device) locale, English on failure.
  factory LocalActivityLabels.current() {
    try {
      final locale =
          LocaleController.locale ??
          WidgetsBinding.instance.platformDispatcher.locale;
      return LocalActivityLabels.fromL10n(lookupAppLocalizations(locale));
    } catch (_) {
      return LocalActivityLabels.fromL10n(AppLocalizationsEn());
    }
  }

  factory LocalActivityLabels.fromL10n(AppLocalizations l10n) =>
      LocalActivityLabels(
        downloading: l10n.liveActivityDownloading,
        nowPlaying: l10n.liveActivityNowPlaying,
        paused: l10n.liveActivityPaused,
        queued: l10n.liveActivityQueued,
        downloadsCount: l10n.liveActivityDownloadsCount,
      );

  /// English fallback for tests / pre-l10n states.
  static const english = LocalActivityLabels(
    downloading: 'Downloading',
    nowPlaying: 'Now playing',
    paused: 'Paused',
    queued: 'Waiting to download',
    downloadsCount: _englishCount,
  );

  static String _englishCount(int count) => '$count downloads';
}

/// Privacy context at snapshot time.
class LocalActivityPrivacy {
  const LocalActivityPrivacy({
    this.incognito = false,
    this.isKids = false,
    this.showTitlesOptIn = false,
  });

  final bool incognito;
  final bool isKids;
  final bool showTitlesOptIn;

  /// A real title may reach the Lock Screen only under all three gates.
  bool titleAllowed({required bool provenSafe}) =>
      provenSafe && showTitlesOptIn && !incognito && !isKids;
}

/// One download as the aggregate sees it (mapped from [DownloadRecord]).
class DownloadActivityItem {
  const DownloadActivityItem({
    required this.status,
    this.progress = 0,
    this.bytesTotal = 0,
    this.isHls = false,
    this.showTitle = '',
  });

  factory DownloadActivityItem.fromRecord(DownloadRecord rec) =>
      DownloadActivityItem(
        status: rec.status,
        progress: rec.progress,
        bytesTotal: rec.bytesTotal,
        isHls: rec.isHls,
        showTitle: rec.showTitle,
      );

  final DownloadStatus status;
  final double progress;
  final int bytesTotal;
  final bool isHls;
  final String showTitle;

  /// Mirrors DownloadRecord.isActive: finalizing is NOT active, so a
  /// download that is only being remuxed/moved ends the activity instead
  /// of sitting at a fake 100%.
  bool get isActive =>
      status == DownloadStatus.queued ||
      status == DownloadStatus.resolving ||
      status == DownloadStatus.downloading ||
      status == DownloadStatus.paused;
}

/// Local playback as the snapshot sees it.
class PlaybackActivityInput {
  const PlaybackActivityInput({
    required this.title,
    this.episodeLabel = '',
    this.playing = true,
    this.positionMs = 0,
    this.durationMs = 0,
    this.provenSafe = false,
  });

  final String title;
  final String episodeLabel;
  final bool playing;
  final int positionMs;
  final int durationMs;

  /// True only when the caller has positive evidence the title is not
  /// adult/sensitive. Unknown is false; there is no guessing here.
  final bool provenSafe;
}

/// Builds the wire snapshot, or null when no activity should exist.
/// Pure and unit-tested; [LocalLiveActivity] owns transport + throttling.
///
/// One activity total: local playback wins over downloads while it runs
/// (the download aggregate returns when playback clears).
Map<String, dynamic>? buildLocalActivitySnapshot({
  required List<DownloadActivityItem> downloads,
  required PlaybackActivityInput? playback,
  required LocalActivityPrivacy privacy,
  required LocalActivityLabels labels,
}) {
  if (privacy.incognito) return null;
  if (playback != null) {
    final showTitle = privacy.titleAllowed(provenSafe: playback.provenSafe);
    final progress = playback.durationMs > 0
        ? (playback.positionMs / playback.durationMs).clamp(0.0, 1.0)
        : -1.0;
    return {
      'active': true,
      'kind': 'playback',
      'title': showTitle && playback.title.isNotEmpty
          ? playback.title
          : labels.nowPlaying,
      'subtitle': showTitle
          ? playback.episodeLabel
          : (playback.playing ? labels.nowPlaying : labels.paused),
      'progress': progress,
      'playing': playback.playing,
      'staleSeconds': 120,
    };
  }
  final active = downloads.where((d) => d.isActive).toList();
  if (active.isEmpty) return null;
  // Honest progress: determinate only when EVERY active item is measurably
  // transferring (downloading/paused with progress > 0). Queued, resolving
  // or just-started items make the aggregate indeterminate (-1), never a
  // made-up percentage. Weighted by size when all sizes are known.
  final measurable = active.every(
    (d) =>
        (d.status == DownloadStatus.downloading ||
            d.status == DownloadStatus.paused) &&
        d.progress > 0,
  );
  double progress = -1;
  if (measurable) {
    if (active.every((d) => d.bytesTotal > 0)) {
      var done = 0.0;
      var total = 0;
      for (final d in active) {
        done += d.progress.clamp(0.0, 1.0) * d.bytesTotal;
        total += d.bytesTotal;
      }
      progress = total > 0 ? (done / total).clamp(0.0, 1.0) : -1;
    } else {
      progress =
          (active.fold<double>(
                    0,
                    (sum, d) => sum + d.progress.clamp(0.0, 1.0),
                  ) /
                  active.length)
              .clamp(0.0, 1.0);
    }
  }
  final allPaused = active.every((d) => d.status == DownloadStatus.paused);
  final noneTransferring = active.every(
    (d) =>
        d.status == DownloadStatus.queued ||
        d.status == DownloadStatus.resolving,
  );
  final String subtitle;
  if (allPaused) {
    subtitle = labels.paused;
  } else if (noneTransferring) {
    subtitle = labels.queued;
  } else if (active.length > 1) {
    subtitle = progress >= 0
        ? '${labels.downloadsCount(active.length)} · ${(progress * 100).round()}%'
        : labels.downloadsCount(active.length);
  } else {
    subtitle = progress >= 0
        ? '${(progress * 100).round()}%'
        : labels.downloading;
  }
  return {
    'active': true,
    'kind': 'download',
    // Download records have no genre/rating, so no download title is ever
    // proven safe: generic headline unconditionally (see file doc).
    'title': labels.downloading,
    'subtitle': subtitle,
    'progress': progress,
    'playing': false,
    // HLS runs in a foreground-service isolate that iOS may suspend;
    // MP4 (background_downloader) and torrent transfers keep moving at OS
    // level, so their snapshot stays believable longer. Neither gets an ETA.
    'staleSeconds': active.any((d) => d.isHls) ? 180 : 900,
  };
}

/// Transport + throttle/coalesce around [buildLocalActivitySnapshot].
class LocalLiveActivity {
  LocalLiveActivity({
    Future<void> Function(Map<String, dynamic> snapshot)? sender,
    bool Function()? supported,
    LocalActivityPrivacy Function()? privacy,
    LocalActivityLabels Function()? labels,
    Duration minInterval = const Duration(seconds: 4),
  }) : _sender = sender ?? _nativeSend,
       _supported = supported ?? _defaultSupported,
       _privacy = privacy ?? (() => const LocalActivityPrivacy()),
       _labels = labels ?? LocalActivityLabels.current,
       _minInterval = minInterval;

  final Future<void> Function(Map<String, dynamic>) _sender;
  final bool Function() _supported;
  final LocalActivityPrivacy Function() _privacy;
  final LocalActivityLabels Function() _labels;
  final Duration _minInterval;

  static const _channel = MethodChannel('zangetsu/apple_companion');

  static bool _defaultSupported() => Platform.isIOS && !isAppleTv;

  static Future<void> _nativeSend(Map<String, dynamic> snapshot) async {
    try {
      await _channel.invokeMethod<void>('localActivity', snapshot);
    } catch (_) {
      /* Optional OS surface; never interrupt downloads/playback. */
    }
  }

  List<DownloadActivityItem> _downloads = const [];
  PlaybackActivityInput? _playback;
  Timer? _coalesce;
  DateTime _lastSentAt = DateTime.fromMillisecondsSinceEpoch(0);
  String _lastKey = '';
  String _lastStructuralKey = '';

  /// Feed the current download records (DownloadManager listener).
  void onDownloadsChanged(List<DownloadRecord> records) {
    _downloads = records.map(DownloadActivityItem.fromRecord).toList();
    _schedule();
  }

  /// Feed local playback state; null clears it (player closed/finished).
  void onPlaybackChanged(PlaybackActivityInput? playback) {
    final wasActive = _playback != null;
    _playback = playback;
    // Starting/stopping playback is a state change, not a progress tick:
    // send immediately so the island never lags the player.
    _schedule(immediate: wasActive != (playback != null));
  }

  /// End the activity right now (incognito on, profile switch, logout).
  /// Also forgets cached inputs so nothing stale is re-sent afterwards;
  /// fresh download/playback feeds rebuild it under the new context.
  Future<void> endNow() async {
    _coalesce?.cancel();
    _coalesce = null;
    _downloads = const [];
    _playback = null;
    _lastKey = '';
    _lastStructuralKey = '';
    if (!_supported()) return;
    await _sender(const {'active': false});
  }

  /// Re-evaluate under a changed privacy context (e.g. incognito off,
  /// opt-in toggled, Kids profile entered) without waiting for a tick.
  void refresh() => _schedule(immediate: true);

  void _schedule({bool immediate = false}) {
    if (!_supported()) return;
    final snapshot = buildLocalActivitySnapshot(
      downloads: _downloads,
      playback: _playback,
      privacy: _privacy(),
      labels: _labels(),
    );
    // Ending (null) and kind/title/subtitle changes are immediate; pure
    // progress ticks (same structural key, new percent) coalesce to at
    // most one send per [_minInterval].
    final key = _keyOf(snapshot);
    final structuralKey = _structuralKeyOf(snapshot);
    final structural = structuralKey != _lastStructuralKey;
    if (immediate || snapshot == null || structural) {
      _coalesce?.cancel();
      _coalesce = null;
      unawaited(_send(snapshot, key, structuralKey));
      return;
    }
    if (key == _lastKey) return;
    final wait = _minInterval - DateTime.now().difference(_lastSentAt);
    if (wait <= Duration.zero) {
      unawaited(_send(snapshot, key, structuralKey));
      return;
    }
    _coalesce?.cancel();
    _coalesce = Timer(wait, () {
      _coalesce = null;
      // Rebuild at fire time so the coalesced send carries the latest
      // progress/privacy, not the snapshot from when the timer was set.
      final latest = buildLocalActivitySnapshot(
        downloads: _downloads,
        playback: _playback,
        privacy: _privacy(),
        labels: _labels(),
      );
      unawaited(_send(latest, _keyOf(latest), _structuralKeyOf(latest)));
    });
  }

  static String _structuralKeyOf(Map<String, dynamic>? snapshot) =>
      snapshot == null
      ? 'inactive'
      : '${snapshot['kind']}|${snapshot['title']}|${snapshot['subtitle']}';

  static String _keyOf(Map<String, dynamic>? snapshot) {
    if (snapshot == null) return 'inactive';
    final progress = (snapshot['progress'] as num?)?.toDouble() ?? -1;
    final bucket = progress < 0 ? -1 : (progress * 100).round();
    return '${_structuralKeyOf(snapshot)}|$bucket';
  }

  Future<void> _send(
    Map<String, dynamic>? snapshot,
    String key,
    String structuralKey,
  ) async {
    _lastKey = key;
    _lastStructuralKey = structuralKey;
    _lastSentAt = DateTime.now();
    await _sender(snapshot ?? const {'active': false});
  }

  /// Test hook: cancel any pending coalesced send.
  void dispose() {
    _coalesce?.cancel();
    _coalesce = null;
  }

  /// Locale used for labels; exposed for tests of the fallback chain.
  static Locale get debugLocale =>
      LocaleController.locale ?? const Locale('en');
}
