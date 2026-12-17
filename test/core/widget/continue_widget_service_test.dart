import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/playback/watch_history.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/widget/continue_widget_service.dart';
import 'package:hutatsu/core/widget/continue_widget_snapshot.dart';

HistoryEntry entry({int positionMinutes = 11}) => HistoryEntry(
  sourceId: const SourceId('src1'),
  showId: const ShowId('show1'),
  showTitle: 'Frieren',
  cover: ImageUrl.fromNullable('https://img.example/cover.jpg'),
  showUrl: const ShowUrl('https://example.com/show1'),
  category: 'anime',
  episodeId: const EpisodeId('ep1'),
  episodeNumber: 12,
  episodeUrl: const EpisodeUrl('https://example.com/ep1'),
  position: Duration(minutes: positionMinutes),
  duration: const Duration(minutes: 20),
  updatedAt: 1,
);

const titledGate = ContinueWidgetGate(
  identityLoaded: true,
  showTitlesOptIn: true,
  provenSafeSourceIds: {SourceId('src1')},
);
const genericGate = ContinueWidgetGate(
  identityLoaded: true,
  provenSafeSourceIds: {SourceId('src1')},
);

void main() {
  group('continue widget service (ronde 75 fix)', () {
    late List<Map<String, Object?>> sent;
    late ContinueWidgetGate gate;
    late HistoryEntry current;
    late DateTime now;
    late int coverFetches;
    Future<List<int>?> Function(ImageUrl, Map<String, String>?)? fetcher;

    ContinueWidgetService service() => ContinueWidgetService(
      gate: () => gate,
      entry: () => current,
      labels: () => ContinueWidgetLabels.english,
      androidSender: (_) async {},
      iosSender: (payload) async => sent.add(payload),
      platform: const PlatformInfo.ios(),
      coverFetcher: (url, headers) =>
          fetcher?.call(url, headers) ?? Future.value([1, 2, 3]),
      now: () => now,
      debounceDuration: const Duration(milliseconds: 10),
    );

    setUp(() {
      sent = [];
      gate = titledGate;
      current = entry();
      now = DateTime(2026, 12, 18);
      coverFetches = 0;
      fetcher = null;
    });

    test('fix H1: titled->generic downgrade bypasses throttle, '
        'forces reload', () async {
      final s = service();
      await s.pushNow();
      expect(sent.single['kind'], 'titled');
      // One second later: inside the 10 s throttle window.
      now = now.add(const Duration(seconds: 1));
      gate = genericGate;
      await s.pushNow();
      expect(sent.length, 2, reason: 'downgrade must not wait out throttle');
      expect(sent.last['kind'], 'generic');
      expect(sent.last['forceReload'], isTrue);
      expect(sent.last['coverBase64'], isNull);
      await s.clearNow();
    });

    test('fix H1: throttled ordinary change lands trailing', () async {
      final s = service();
      await s.pushNow();
      expect(sent.length, 1);
      now = now.add(const Duration(seconds: 1));
      current = entry(positionMinutes: 12);
      await s.pushNow();
      expect(sent.length, 1, reason: 'ordinary change is throttled');
      now = now.add(const Duration(seconds: 11));
      // The trailing refresh (10 ms debounce in this test) fires
      // the coalesced final state.
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(sent.length, 2);
      expect(sent.last['progress'], 60);
      await s.clearNow();
    });

    test('fix H3: pushes serialize, stale queued push dropped, '
        'clear lands last', () async {
      final coverGate = Completer<List<int>?>();
      fetcher = (url, headers) {
        coverFetches++;
        return coverGate.future;
      };
      final s = service();
      final first = s.pushNow(); // in flight, waiting on cover
      await Future<void>.delayed(Duration.zero);
      expect(coverFetches, 1, reason: 'first push reached cover fetch');
      final stale = s.pushNow(); // queued behind it
      final clear = s.clearNow(); // invalidates both generations
      coverGate.complete([9, 9, 9]);
      await Future.wait([first, stale, clear]);
      // The in-flight push re-checks its generation after the
      // cover fetch and drops itself, the queued stale push
      // never starts, and the clear is the only/final word —
      // nothing resurrects after it.
      expect(sent.map((p) => p['kind']), ['clear']);
      expect(coverFetches, 1);
    });

    test('fix M2: cover stream cap cancels past the cap', () async {
      var cancelled = false;
      final controller = StreamController<List<int>>(
        onCancel: () => cancelled = true,
      );
      final result = collectCappedBytes(controller.stream, 10);
      controller.add([1, 2, 3, 4, 5, 6]);
      controller.add([7, 8, 9, 10, 11]);
      expect(await result, isNull);
      await Future<void>.delayed(Duration.zero);
      expect(cancelled, isTrue);
      await controller.close();
      // Under the cap collects whole.
      expect(
        await collectCappedBytes(
          Stream.fromIterable([
            [1, 2],
            [3],
          ]),
          10,
        ),
        [1, 2, 3],
      );
    });

    test('fix M2: failed cover is negative-cached, retried after '
        'cooldown', () async {
      fetcher = (url, headers) async {
        coverFetches++;
        return null;
      };
      final s = service();
      await s.pushNow();
      expect(coverFetches, 1);
      expect(sent.single['coverBase64'], isNull);
      // Progress change past the throttle: no refetch inside the
      // negative-cache cooldown.
      now = now.add(const Duration(seconds: 11));
      current = entry(positionMinutes: 12);
      await s.pushNow();
      expect(coverFetches, 1);
      // Past the cooldown the same signature retries the cover
      // instead of being signature-deduped forever.
      now = now.add(const Duration(hours: 2));
      await s.pushNow();
      expect(coverFetches, 2);
      await s.clearNow(); // cancels the trailing retry timer
    });

    test('fix M6: cover stamp distinguishes same-length covers', () {
      expect(
        continueWidgetCoverStamp([1, 2, 3]),
        isNot(continueWidgetCoverStamp([3, 2, 1])),
      );
      expect(
        continueWidgetCoverStamp([1, 2, 3]),
        continueWidgetCoverStamp([1, 2, 3]),
      );
    });
  });
}
