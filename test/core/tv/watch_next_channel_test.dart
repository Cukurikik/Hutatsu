import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/playback/watch_history.dart';
import 'package:hutatsu/core/tv/watch_next_channel.dart';
import 'package:hutatsu/core/tv/watch_next_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

HistoryEntry entry({
  String source = 'src-a',
  String show = 'show-1',
  String title = 'Clean Show',
  String category = 'anime',
  double? episode = 3,
  int positionMin = 5,
  int durationMin = 24,
  int updatedAt = 1000,
  String? cover = 'https://img.example/c.jpg',
}) => HistoryEntry(
  sourceId: SourceId(source),
  showId: ShowId(show),
  showTitle: title,
  showUrl: ShowUrl('https://example.com/$show'),
  category: category,
  episodeId: EpisodeId('ep-$show'),
  episodeNumber: episode,
  episodeUrl: EpisodeUrl('https://example.com/$show/ep'),
  position: Duration(minutes: positionMin),
  duration: Duration(minutes: durationMin),
  updatedAt: updatedAt,
  cover: cover == null ? null : ImageUrl(cover),
);

const openGate = WatchNextGate(identityLoaded: true, isKids: false, incognito: false);

WatchNextPlan plan(List<HistoryEntry> entries, [WatchNextGate gate = openGate]) =>
    buildWatchNextPlan(
      entries,
      gate: gate,
      episodeLabel: (n) => n == null ? 'Episode' : 'Episode ${n.toInt()}',
    );

void main() {
  group('gate fail-closed', () {
    test('identity not loaded purges', () {
      final p = plan([entry()], const WatchNextGate(isKids: false, incognito: false));
      expect(p.purge, isTrue);
      expect(p.programs, isEmpty);
    });
    test('kids purges even with clean entries', () {
      final p = plan(
        [entry()],
        const WatchNextGate(identityLoaded: true, isKids: true, incognito: false),
      );
      expect(p.purge, isTrue);
    });
    test('incognito purges', () {
      final p = plan(
        [entry()],
        const WatchNextGate(identityLoaded: true, isKids: false, incognito: true),
      );
      expect(p.purge, isTrue);
    });
    test('default gate purges (host forgetting fields stays closed)', () {
      expect(plan([entry()], const WatchNextGate()).purge, isTrue);
    });
  });

  group('adult / NSFW', () {
    test('adult-marked title never publishes, toggle on or off', () {
      for (final toggle in [false, true]) {
        final p = plan(
          [entry(title: 'Hentai Nights')],
          WatchNextGate(
            identityLoaded: true,
            isKids: false,
            incognito: false,
            adultToggleEnabled: toggle,
          ),
        );
        expect(p.purge, isFalse);
        expect(p.programs, isEmpty, reason: 'toggle=$toggle');
      }
    });
    test('NSFW source excluded without toggle, allowed clean with toggle', () {
      final gate = WatchNextGate(
        identityLoaded: true,
        isKids: false,
        incognito: false,
        nsfwSourceIds: {SourceId('src-a')},
      );
      expect(plan([entry()], gate).programs, isEmpty);
      final on = WatchNextGate(
        identityLoaded: true,
        isKids: false,
        incognito: false,
        adultToggleEnabled: true,
        nsfwSourceIds: {SourceId('src-a')},
      );
      expect(plan([entry()], on).programs, hasLength(1));
    });
    test('NSFW source with adult title stays out even with toggle', () {
      final on = WatchNextGate(
        identityLoaded: true,
        isKids: false,
        incognito: false,
        adultToggleEnabled: true,
        nsfwSourceIds: {SourceId('src-a')},
      );
      expect(plan([entry(title: 'Adult Tales')], on).programs, isEmpty);
    });
  });

  group('program building', () {
    test('clean entry publishes hutatsu://open program with progress', () {
      final p = plan([entry()]);
      expect(p.programs, hasLength(1));
      final program = p.programs.single;
      expect(program.internalId, 'src-a|show-1');
      expect(program.title, 'Clean Show');
      expect(program.episodeTitle, 'Episode 3');
      expect(program.intentUri, startsWith('hutatsu://open?'));
      final uri = Uri.parse(program.intentUri);
      expect(uri.queryParameters['s'], 'src-a');
      expect(uri.queryParameters['u'], 'https://example.com/show-1');
      expect(program.durationMillis, const Duration(minutes: 24).inMilliseconds);
      expect(
        program.playbackPositionMillis,
        const Duration(minutes: 5).inMilliseconds,
      );
      expect(program.posterUri, 'https://img.example/c.jpg');
    });
    test('finished and duplicate entries are dropped', () {
      final p = plan([
        entry(show: 'done', positionMin: 24),
        entry(),
        entry(),
      ]);
      expect(p.programs.map((e) => e.internalId), ['src-a|show-1']);
    });
    test('non-http poster is dropped, program still publishes', () {
      final p = plan([entry(cover: 'file:///etc/passwd')]);
      expect(p.programs.single.posterUri, isNull);
    });
    test('cap holds at 20', () {
      final p = plan([
        for (var i = 0; i < 30; i++) entry(show: 'show-$i', updatedAt: i),
      ]);
      expect(p.programs, hasLength(watchNextProgramCap));
    });
    test('control characters stripped from title', () {
      final p = plan([entry(title: 'Clean\nShow\tX')]);
      expect(p.programs.single.title, 'Clean Show X');
    });
  });

  group('service queue', () {
    WatchNextService service({
      required WatchNextGate Function() gate,
      required List<Map<String, Object?>> sent,
      bool tv = true,
    }) => WatchNextService(
      gate: gate,
      entries: () => [entry()],
      channelName: () => 'Continue Watching',
      episodeLabel: (n) => 'Episode ${n?.toInt()}',
      sender: (payload) async => sent.add(payload),
      platform: const PlatformInfo.android(),
      isTv: () => tv,
      debounceDuration: Duration.zero,
    );

    test('purge after sync wins; queued stale sync dropped', () async {
      final sent = <Map<String, Object?>>[];
      var gate = openGate;
      final s = service(gate: () => gate, sent: sent);
      s.refresh();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      gate = const WatchNextGate(identityLoaded: true, isKids: true, incognito: false);
      await s.purgeNow();
      expect(sent.map((e) => e['kind']), ['sync', 'purge']);
    });

    test('non-TV never sends', () async {
      final sent = <Map<String, Object?>>[];
      final s = service(gate: () => openGate, sent: sent, tv: false);
      s.refresh();
      await s.purgeNow();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(sent, isEmpty);
    });

    test('identical plan deduped by signature', () async {
      final sent = <Map<String, Object?>>[];
      final s = service(gate: () => openGate, sent: sent);
      s.refresh();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      s.refresh();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(sent, hasLength(1));
    });
  });
}
