import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/download/download_record.dart';
import 'package:hutatsu/core/live_activity/local_live_activity.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

DownloadActivityItem item(
  DownloadStatus status, {
  double progress = 0,
  int bytesTotal = 0,
  bool isHls = false,
  String showTitle = 'Secret Show',
}) => DownloadActivityItem(
  status: status,
  progress: progress,
  bytesTotal: bytesTotal,
  isHls: isHls,
  showTitle: showTitle,
);

Map<String, dynamic>? build({
  List<DownloadActivityItem> downloads = const [],
  PlaybackActivityInput? playback,
  LocalActivityPrivacy privacy = const LocalActivityPrivacy(),
}) => buildLocalActivitySnapshot(
  downloads: downloads,
  playback: playback,
  privacy: privacy,
  labels: LocalActivityLabels.english,
);

void main() {
  group('download aggregate', () {
    test('no active downloads -> no activity', () {
      expect(build(), isNull);
      expect(build(downloads: [item(DownloadStatus.done, progress: 1)]), isNull);
      expect(build(downloads: [item(DownloadStatus.canceled)]), isNull);
      expect(build(downloads: [item(DownloadStatus.failed)]), isNull);
    });

    test('finalizing stays until ready, indeterminate, never 100%', () {
      final s = build(
        downloads: [item(DownloadStatus.finalizing, progress: 1)],
      )!;
      expect(s['progress'], -1);
      expect(s['subtitle'], 'Processing…');
      // Mixed with a measurable download the aggregate is ambiguous:
      // count only, no percent.
      final mixed = build(
        downloads: [
          item(DownloadStatus.downloading, progress: 0.5),
          item(DownloadStatus.finalizing, progress: 1),
        ],
      )!;
      expect(mixed['progress'], -1);
      expect(mixed['subtitle'], '2 downloads');
    });

    test('queued/resolving are indeterminate, never a fake percent', () {
      final s = build(downloads: [item(DownloadStatus.queued)])!;
      expect(s['progress'], -1);
      expect(s['subtitle'], 'Waiting to download');
      final mixed = build(
        downloads: [
          item(DownloadStatus.downloading, progress: 0.5),
          item(DownloadStatus.resolving),
        ],
      )!;
      expect(mixed['progress'], -1);
      expect(mixed['subtitle'], '2 downloads');
    });

    test('just-started download (progress 0) is indeterminate', () {
      final s = build(downloads: [item(DownloadStatus.downloading)])!;
      expect(s['progress'], -1);
    });

    test('weighted progress when all sizes known', () {
      final s = build(
        downloads: [
          item(DownloadStatus.downloading, progress: 0.5, bytesTotal: 300),
          item(DownloadStatus.downloading, progress: 1, bytesTotal: 100),
        ],
      )!;
      expect(s['progress'], closeTo(0.625, 1e-9));
      expect(s['subtitle'], '2 downloads · 63%');
    });

    test('mean progress when sizes unknown; all-paused label', () {
      final s = build(
        downloads: [
          item(DownloadStatus.paused, progress: 0.4),
          item(DownloadStatus.paused, progress: 0.6),
        ],
      )!;
      expect(s['progress'], closeTo(0.5, 1e-9));
      expect(s['subtitle'], 'Paused');
    });

    test('stale window: HLS sooner than MP4/torrent, no ETA anywhere', () {
      final mp4 = build(
        downloads: [item(DownloadStatus.downloading, progress: 0.5)],
      )!;
      final hls = build(
        downloads: [item(DownloadStatus.downloading, progress: 0.5, isHls: true)],
      )!;
      expect(mp4['staleSeconds'], 900);
      expect(hls['staleSeconds'], 180);
      expect(mp4.keys, isNot(contains('eta')));
    });
  });

  group('privacy gate', () {
    test('download title never reaches the snapshot, even opted in', () {
      final s = build(
        downloads: [item(DownloadStatus.downloading, progress: 0.5)],
        privacy: const LocalActivityPrivacy(showTitlesOptIn: true),
      )!;
      expect(s['title'], 'Downloading');
      expect(s.values.join(' '), isNot(contains('Secret Show')));
    });

    test('incognito kills the activity entirely', () {
      expect(
        build(
          downloads: [item(DownloadStatus.downloading, progress: 0.5)],
          privacy: const LocalActivityPrivacy(incognito: true),
        ),
        isNull,
      );
      expect(
        build(
          playback: const PlaybackActivityInput(title: 'X', provenSafe: true),
          privacy: const LocalActivityPrivacy(
            incognito: true,
            showTitlesOptIn: true,
          ),
        ),
        isNull,
      );
    });

    test('playback title needs proven-safe AND opt-in AND not incognito', () {
      const pb = PlaybackActivityInput(
        title: 'Safe Show',
        episodeLabel: 'E3',
        positionMs: 30000,
        durationMs: 60000,
        provenSafe: true,
      );
      expect(build(playback: pb)!['title'], 'Now playing');
      expect(
        build(
          playback: pb,
          privacy: const LocalActivityPrivacy(
            incognito: true,
            showTitlesOptIn: true,
          ),
        ),
        isNull,
      );
      expect(
        build(
          playback: pb,
          privacy: const LocalActivityPrivacy(showTitlesOptIn: false),
        )!['title'],
        'Now playing',
      );
      final shown = build(
        playback: pb,
        privacy: const LocalActivityPrivacy(showTitlesOptIn: true),
      )!;
      expect(shown['title'], 'Safe Show');
      expect(shown['subtitle'], 'E3');
      expect(shown['progress'], 0.5);
      // Unproven title stays generic even opted in.
      expect(
        build(
          playback: const PlaybackActivityInput(title: 'Unknown Show'),
          privacy: const LocalActivityPrivacy(showTitlesOptIn: true),
        )!['title'],
        'Now playing',
      );
    });

    test('playback wins over downloads; unknown duration indeterminate', () {
      final s = build(
        downloads: [item(DownloadStatus.downloading, progress: 0.5)],
        playback: const PlaybackActivityInput(title: 'X', playing: false),
      )!;
      expect(s['kind'], 'playback');
      expect(s['progress'], -1);
      expect(s['subtitle'], 'Paused');
    });

    test('snapshot carries no cover/url/token keys', () {
      final s = build(
        downloads: [item(DownloadStatus.downloading, progress: 0.5)],
      )!;
      for (final k in s.keys) {
        expect(k.toLowerCase(), isNot(anyOf(contains('url'), contains('cover'), contains('token'))));
      }
    });
  });

  group('service transport', () {
    test('unsupported platform is a silent no-op', () async {
      final sent = <Map<String, dynamic>>[];
      final svc = LocalLiveActivity(
        sender: (s) async => sent.add(s),
        supported: () => false,
        labels: () => LocalActivityLabels.english,
      );
      svc.onPlaybackChanged(const PlaybackActivityInput(title: 'X'));
      await svc.endNow();
      expect(sent, isEmpty);
      svc.dispose();
    });

    test('endNow sends inactive immediately and forgets inputs', () async {
      final sent = <Map<String, dynamic>>[];
      final svc = LocalLiveActivity(
        sender: (s) async => sent.add(s),
        supported: () => true,
        labels: () => LocalActivityLabels.english,
      );
      svc.onPlaybackChanged(const PlaybackActivityInput(title: 'X'));
      await Future<void>.delayed(Duration.zero);
      expect(sent.last['active'], true);
      await svc.endNow();
      expect(sent.last, {'active': false});
      // A later refresh must not resurrect the forgotten playback.
      svc.refresh();
      await Future<void>.delayed(Duration.zero);
      expect(sent.last, {'active': false});
      svc.dispose();
    });

    test('progress ticks coalesce; structural change is immediate', () async {
      final sent = <Map<String, dynamic>>[];
      final svc = LocalLiveActivity(
        sender: (s) async => sent.add(s),
        supported: () => true,
        labels: () => LocalActivityLabels.english,
        minInterval: const Duration(milliseconds: 60),
      );
      svc.onPlaybackChanged(
        const PlaybackActivityInput(title: 'X', positionMs: 1000, durationMs: 100000),
      );
      await Future<void>.delayed(Duration.zero);
      final afterFirst = sent.length;
      for (var i = 2; i <= 5; i++) {
        svc.onPlaybackChanged(
          PlaybackActivityInput(title: 'X', positionMs: i * 1000, durationMs: 100000),
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(sent.length, afterFirst, reason: 'ticks within interval coalesce');
      await Future<void>.delayed(const Duration(milliseconds: 90));
      expect(sent.length, afterFirst + 1, reason: 'one coalesced send');
      expect(sent.last['progress'], closeTo(0.05, 1e-9), reason: 'latest wins');
      svc.dispose();
    });
  });

  group('review fix ronde 72', () {
    test('incognito suppresses rebuilds, not just ends once', () async {
      final sent = <Map<String, dynamic>>[];
      var incognito = false;
      final svc = LocalLiveActivity(
        sender: (s) async => sent.add(s),
        supported: () => true,
        privacy: () => LocalActivityPrivacy(incognito: incognito),
        labels: () => LocalActivityLabels.english,
      );
      svc.onPlaybackChanged(const PlaybackActivityInput(title: 'X'));
      await Future<void>.delayed(Duration.zero);
      expect(sent.last['active'], true);
      incognito = true;
      svc.onPlaybackChanged(const PlaybackActivityInput(title: 'X'));
      svc.onDownloadsChanged(const []);
      svc.refresh();
      await Future<void>.delayed(Duration.zero);
      // Exactly one end; later feeds under incognito send nothing.
      expect(sent.where((m) => m['active'] == false).length, 1);
      final count = sent.length;
      svc.onPlaybackChanged(const PlaybackActivityInput(title: 'Y'));
      await Future<void>.delayed(Duration.zero);
      expect(sent.length, count);
      // Incognito off: the dropped playback does not resurrect; a fresh
      // feed rebuilds.
      incognito = false;
      svc.refresh();
      await Future<void>.delayed(Duration.zero);
      expect(sent.last['active'], isNot(true));
      svc.onPlaybackChanged(const PlaybackActivityInput(title: 'Z'));
      await Future<void>.delayed(Duration.zero);
      expect(sent.last['active'], true);
      svc.dispose();
    });

    test('tick in flight cannot resurrect after endNow', () async {
      final sent = <Map<String, dynamic>>[];
      var release = false;
      final svc = LocalLiveActivity(
        sender: (s) async {
          while (!release) {
            await Future<void>.delayed(const Duration(milliseconds: 1));
          }
          sent.add(s);
        },
        supported: () => true,
        labels: () => LocalActivityLabels.english,
      );
      svc.onPlaybackChanged(const PlaybackActivityInput(title: 'X'));
      final ending = svc.endNow();
      release = true;
      await ending;
      await Future<void>.delayed(Duration.zero);
      expect(sent.last, {'active': false});
      svc.dispose();
    });

    test('provenSafe needs real genre data and no adult evidence', () {
      expect(provenSafeTitle(genres: const [], isAdult: false), isFalse);
      expect(
        provenSafeTitle(genres: const ['Action', 'Drama'], isAdult: false),
        isTrue,
      );
      expect(
        provenSafeTitle(genres: const ['Action'], isAdult: true),
        isFalse,
      );
      expect(
        provenSafeTitle(genres: const ['Hentai'], isAdult: false),
        isFalse,
      );
      expect(
        provenSafeTitle(genres: const ['Young Adult'], isAdult: false),
        isTrue,
      );
      expect(
        provenSafeTitle(genres: const ['Ecchi'], isAdult: false),
        isFalse,
      );
      expect(
        provenSafeTitle(genres: const ['18+'], isAdult: false),
        isFalse,
      );
    });

    test('remote TV title redacts under Kids/incognito/NSFW gate', () {
      final state = <String, dynamic>{
        'active': true,
        'playerForeground': true,
        'title': 'Secret Show',
        'episodeLabel': 'Episode 3 · Secret',
        'playing': true,
      };
      final redacted = gateRemoteActivitySnapshot(
        state,
        redact: true,
        labels: LocalActivityLabels.english,
      );
      expect(redacted['title'], 'Now playing');
      expect(redacted['episodeLabel'], 'TV remote');
      expect(redacted.values.join(' '), isNot(contains('Secret')));
      expect(redacted['staleLabel'], 'Open Hutatsu to reconnect');
      final open = gateRemoteActivitySnapshot(
        state,
        redact: false,
        labels: LocalActivityLabels.english,
      );
      expect(open['title'], 'Secret Show');
      expect(open['staleLabel'], isNotEmpty);
    });

    test('percent clamps 0..100; sentinel stays -1', () {
      expect(activityPercent(1.4), 100);
      expect(activityPercent(-0.2), 0);
      expect(clampActivityProgress(double.nan), -1);
      expect(clampActivityProgress(double.infinity), -1);
      final over = build(
        downloads: [item(DownloadStatus.downloading, progress: 1.4)],
      )!;
      expect(over['progress'], 1);
      expect(over['subtitle'], '100%');
      final pb = build(
        playback: const PlaybackActivityInput(
          title: 'X',
          positionMs: 90000,
          durationMs: 60000,
        ),
      )!;
      expect(pb['progress'], 1);
      expect(pb['staleLabel'], 'Open Hutatsu to refresh');
    });
  });

  group('record + l10n', () {
    test('isHls round-trips; legacy map without it reads false', () {
      final rec = DownloadRecord.fromMap({
        'id': 'a',
        'status': 'downloading',
        'isHls': true,
      });
      expect(rec.isHls, isTrue);
      expect(rec.toMap()['isHls'], isTrue);
      final legacy = DownloadRecord.fromMap({'id': 'b', 'status': 'queued'});
      expect(legacy.isHls, isFalse);
    });

    test('labels exist in all 12 locales', () {
      const locales = [
        Locale('en'), Locale('id'), Locale('ja'), Locale('zh'),
        Locale.fromSubtags(languageCode: 'zh', countryCode: 'TW'),
        Locale('es'), Locale('de'), Locale('fr'), Locale('it'),
        Locale('pt'), Locale('tr'), Locale('ar'),
      ];
      for (final locale in locales) {
        final l10n = lookupAppLocalizations(locale);
        expect(l10n.liveActivityDownloading, isNotEmpty, reason: '$locale');
        expect(l10n.liveActivityNowPlaying, isNotEmpty, reason: '$locale');
        expect(l10n.liveActivityDownloadsCount(3), contains('3'), reason: '$locale');
        expect(l10n.liveActivityShowTitles, isNotEmpty, reason: '$locale');
        expect(l10n.liveActivityStale, isNotEmpty, reason: '$locale');
        expect(l10n.liveActivityReconnect, isNotEmpty, reason: '$locale');
        expect(l10n.liveActivityTvRemote, isNotEmpty, reason: '$locale');
        expect(l10n.liveActivityFinalizing, isNotEmpty, reason: '$locale');
      }
    });
  });
}
