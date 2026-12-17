import 'dart:async';

import 'package:flutter/widgets.dart' show Locale, WidgetsBinding;

import '../../l10n/app_localizations.dart';
import '../../l10n/app_localizations_en.dart';
import '../download/download_record.dart';
import '../locale/locale_controller.dart';
import '../privacy/adult_genre.dart';
import '../platform/apple_tv.dart';
import '../platform/platform_info.dart';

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
/// - Incognito ends the activity immediately AND suppresses every rebuild
///   while it stays on (feeds are dropped, not just ended once); a Kids
///   profile only ever gets the generic label. Profile switch / logout
///   call [endNow]. Sends are serialized behind a generation counter so a
///   progress tick already in flight can never resurrect an activity an
///   [endNow] just ended.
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
    required this.finalizing,
    required this.stale,
    required this.reconnect,
    required this.tvRemote,
    required this.downloadsCount,
  });

  final String downloading;
  final String nowPlaying;
  final String paused;
  final String queued;
  final String finalizing;

  /// Shown by the widget itself once the snapshot is stale; travels in
  /// ContentState so the extension needs no strings of its own.
  final String stale;

  /// Stale label for the TV-remote activity (same ContentState route).
  final String reconnect;

  /// Generic episode line for a redacted TV-remote activity.
  final String tvRemote;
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
        finalizing: l10n.liveActivityFinalizing,
        stale: l10n.liveActivityStale,
        reconnect: l10n.liveActivityReconnect,
        tvRemote: l10n.liveActivityTvRemote,
        downloadsCount: l10n.liveActivityDownloadsCount,
      );

  /// English fallback for tests / pre-l10n states.
  static const english = LocalActivityLabels(
    downloading: 'Downloading',
    nowPlaying: 'Now playing',
    paused: 'Paused',
    queued: 'Waiting to download',
    finalizing: 'Processing…',
    stale: 'Open Hutatsu to refresh',
    reconnect: 'Open Hutatsu to reconnect',
    tvRemote: 'TV remote',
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

/// Positive evidence a playback title is safe for the Lock Screen:
/// genre/rating data must actually exist (non-empty [genres]), no genre
/// may name adult content (the shared ronde-71 rule, plus Ecchi — a
/// non-adult genre for recommendations, still not proven-safe for a
/// Lock Screen anyone can read), and the catalogue must not flag the
/// title adult. Unknown is false; there is no guessing here.
bool provenSafeTitle({required List<String> genres, required bool isAdult}) {
  if (isAdult || genres.isEmpty) return false;
  return genres.every(
    (g) => g.trim().isNotEmpty && !isAdultGenreName(g) && !_isEcchi(g),
  );
}

bool _isEcchi(String genre) =>
    genre.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '').contains('ecchi');

/// Whether this device can show the local Live Activity at all (iOS
/// phone; Android and tvOS have no such surface, so the settings toggle
/// and its search leaf hide there instead of misleading).
bool get localLiveActivityPlatformSupported =>
    PlatformInfo.system().isIos && !isAppleTv;

/// Privacy gate for the TV-remote Live Activity snapshot on its way to
/// the native bridge. The TV reports the real title; when [redact]
/// (Kids profile, incognito, or any NSFW switch on) the Lock Screen
/// only ever gets the generic labels. The localized stale label rides
/// along either way so the widget renders it in the app's language.
Map<String, dynamic> gateRemoteActivitySnapshot(
  Map<String, dynamic> state, {
  required bool redact,
  required LocalActivityLabels labels,
}) {
  final out = Map<String, dynamic>.of(state);
  out['staleLabel'] = labels.reconnect;
  out['tvRemoteLabel'] = labels.tvRemote;
  if (redact && out['active'] == true) {
    out['title'] = labels.nowPlaying;
    out['episodeLabel'] = labels.tvRemote;
  }
  return out;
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

  /// Finalizing IS active work: bytes are fetched but the file is still
  /// being joined/remuxed/moved, so ending the activity there would
  /// claim "done" before the download is ready. It stays, labelled
  /// processing, indeterminate — never a fake 100%.
  bool get isActive =>
      status == DownloadStatus.queued ||
      status == DownloadStatus.resolving ||
      status == DownloadStatus.downloading ||
      status == DownloadStatus.finalizing ||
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
        ? clampActivityProgress(playback.positionMs / playback.durationMs)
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
      'staleLabel': labels.stale,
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
  final allFinalizing = active.every(
    (d) => d.status == DownloadStatus.finalizing,
  );
  final anyFinalizing = active.any(
    (d) => d.status == DownloadStatus.finalizing,
  );
  final allPaused = active.every((d) => d.status == DownloadStatus.paused);
  final noneTransferring = active.every(
    (d) =>
        d.status == DownloadStatus.queued ||
        d.status == DownloadStatus.resolving,
  );
  final String subtitle;
  if (allFinalizing) {
    subtitle = labels.finalizing;
  } else if (anyFinalizing) {
    // Mixed aggregate with a finalizing item: its share of the work is
    // unmeasurable, so count only — no percent that pretends otherwise.
    subtitle = labels.downloadsCount(active.length);
  } else if (allPaused) {
    subtitle = labels.paused;
  } else if (noneTransferring) {
    subtitle = labels.queued;
  } else if (active.length > 1) {
    subtitle = progress >= 0
        ? '${labels.downloadsCount(active.length)} · ${activityPercent(progress)}%'
        : labels.downloadsCount(active.length);
  } else {
    subtitle = progress >= 0
        ? '${activityPercent(progress)}%'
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
    'staleLabel': labels.stale,
  };
}

/// Clamp a progress fraction to 0..1; NaN/infinity read as the -1
/// indeterminate sentinel, which the widget must never hand to a
/// ProgressView (it branches on progress >= 0 first).
double clampActivityProgress(double value) {
  if (value.isNaN || value.isInfinite) return -1;
  return value.clamp(0.0, 1.0);
}

/// Percent text for a determinate fraction, clamped to 0..100.
int activityPercent(double progress) =>
    (clampActivityProgress(progress) * 100).round().clamp(0, 100);

/// Transport + throttle/coalesce around [buildLocalActivitySnapshot].
class LocalLiveActivity {
  LocalLiveActivity({
    Future<void> Function(Map<String, dynamic> snapshot)? sender,
    bool Function()? supported,
    LocalActivityPrivacy Function()? privacy,
    LocalActivityLabels Function()? labels,
    Duration minInterval = const Duration(seconds: 4),
  }) : _sender = sender ?? _noopSend,
       _supported = supported ?? _defaultSupported,
       _privacy = privacy ?? (() => const LocalActivityPrivacy()),
       _labels = labels ?? LocalActivityLabels.current,
       _minInterval = minInterval;

  final Future<void> Function(Map<String, dynamic>) _sender;
  final bool Function() _supported;
  final LocalActivityPrivacy Function() _privacy;
  final LocalActivityLabels Function() _labels;
  final Duration _minInterval;

  static bool _defaultSupported() => localLiveActivityPlatformSupported;

  /// Default sender is a no-op: production wiring in the injector injects
  /// the real one over the existing Apple companion channel, so this file
  /// carries no second copy of that channel name.
  static Future<void> _noopSend(Map<String, dynamic> snapshot) async {}

  List<DownloadActivityItem> _downloads = const [];
  PlaybackActivityInput? _playback;
  Timer? _coalesce;
  DateTime _lastSentAt = DateTime.fromMillisecondsSinceEpoch(0);
  String _lastKey = '';
  String _lastStructuralKey = '';

  /// Bumped by every end/suppress: sends queued under an older
  /// generation are dropped, so a tick racing [endNow] cannot
  /// resurrect the activity after it ended.
  int _generation = 0;

  /// Serializes sender calls: native Tasks are unordered, so an
  /// in-flight active snapshot must land before the inactive one.
  Future<void> _sendChain = Future<void>.value();

  /// True while an activity may exist natively (including an orphan
  /// from a previous run, until the first send reconciles it).
  bool _activityMayExist = true;

  /// Feed the current download records (DownloadManager listener).
  /// While incognito is on the feed is dropped entirely: ending once
  /// is not enough, the next download tick must not rebuild anything.
  void onDownloadsChanged(List<DownloadRecord> records) {
    if (_privacy().incognito) {
      _suppress();
      return;
    }
    _downloads = records.map(DownloadActivityItem.fromRecord).toList();
    _schedule();
  }

  /// Feed local playback state; null clears it (player closed/finished).
  void onPlaybackChanged(PlaybackActivityInput? playback) {
    if (_privacy().incognito) {
      _suppress();
      return;
    }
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
    _generation++;
    _coalesce?.cancel();
    _coalesce = null;
    _downloads = const [];
    _playback = null;
    _lastKey = '';
    _lastStructuralKey = '';
    if (!_supported()) return;
    // Also the launch orphan cleanup: an activity left by a killed
    // previous run is ended even if nothing was ever sent this run.
    await _enqueueSend(null, 'inactive', 'inactive', _generation);
  }

  /// Incognito suppression: forget inputs, cancel any pending tick,
  /// and end whatever may exist — once. Later feeds while incognito
  /// stays on are no-ops, so nothing rebuilds under it.
  void _suppress() {
    _generation++;
    _coalesce?.cancel();
    _coalesce = null;
    _downloads = const [];
    _playback = null;
    _lastKey = 'inactive';
    _lastStructuralKey = 'inactive';
    if (!_supported() || !_activityMayExist) return;
    unawaited(_enqueueSend(null, 'inactive', 'inactive', _generation));
  }

  /// Re-evaluate under a changed privacy context (e.g. incognito off,
  /// opt-in toggled, Kids profile entered) without waiting for a tick.
  void refresh() => _schedule(immediate: true);

  void _schedule({bool immediate = false}) {
    if (!_supported()) return;
    if (_privacy().incognito) {
      _suppress();
      return;
    }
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
      unawaited(_enqueueSend(snapshot, key, structuralKey, _generation));
      return;
    }
    if (key == _lastKey) return;
    final wait = _minInterval - DateTime.now().difference(_lastSentAt);
    if (wait <= Duration.zero) {
      unawaited(_enqueueSend(snapshot, key, structuralKey, _generation));
      return;
    }
    final generation = _generation;
    _coalesce?.cancel();
    _coalesce = Timer(wait, () {
      _coalesce = null;
      // A tick that lost the race with endNow/incognito dies here.
      if (generation != _generation || _privacy().incognito) return;
      // Rebuild at fire time so the coalesced send carries the latest
      // progress/privacy, not the snapshot from when the timer was set.
      final latest = buildLocalActivitySnapshot(
        downloads: _downloads,
        playback: _playback,
        privacy: _privacy(),
        labels: _labels(),
      );
      unawaited(
        _enqueueSend(latest, _keyOf(latest), _structuralKeyOf(latest), generation),
      );
    });
  }

  static String _structuralKeyOf(Map<String, dynamic>? snapshot) =>
      snapshot == null
      ? 'inactive'
      : '${snapshot['kind']}|${snapshot['title']}|${snapshot['subtitle']}';

  static String _keyOf(Map<String, dynamic>? snapshot) {
    if (snapshot == null) return 'inactive';
    final progress = (snapshot['progress'] as num?)?.toDouble() ?? -1;
    final bucket = progress < 0 ? -1 : activityPercent(progress);
    return '${_structuralKeyOf(snapshot)}|$bucket';
  }

  /// Queue one send behind every earlier send. Key bookkeeping happens
  /// at queue time (throttle decisions read it); the sender itself runs
  /// in order, and a stale generation never reaches it.
  Future<void> _enqueueSend(
    Map<String, dynamic>? snapshot,
    String key,
    String structuralKey,
    int generation,
  ) {
    _lastKey = key;
    _lastStructuralKey = structuralKey;
    _lastSentAt = DateTime.now();
    if (snapshot != null) _activityMayExist = true;
    _sendChain = _sendChain.then((_) async {
      if (generation != _generation) return;
      try {
        await _sender(snapshot ?? const {'active': false});
      } catch (_) {
        /* Optional OS surface; never interrupt downloads/playback. */
      }
      if (snapshot == null && generation == _generation) {
        _activityMayExist = false;
      }
    });
    return _sendChain;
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
