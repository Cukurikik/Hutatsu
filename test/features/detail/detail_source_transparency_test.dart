import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/media_detail.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/models/video_source.dart';
import 'package:hutatsu/core/playback/source_transparency.dart';
import 'package:hutatsu/core/tv/tv_focusable.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/detail/detail_source_transparency.dart';

SourceTransparencyContext ctx({
  String identityKey = 'owner:default',
  bool isKids = false,
  bool isGuest = false,
  bool isIncognito = false,
  bool identityLoaded = true,
  bool titleAdult = false,
  bool adultToggle18 = false,
}) => SourceTransparencyContext(
  identityLoaded: identityLoaded,
  isKids: isKids,
  isGuest: isGuest,
  isIncognito: isIncognito,
  adultToggle18: adultToggle18,
  titleAdult: titleAdult,
  profileId: const ProfileId('default'),
  identityKey: identityKey,
);

Widget harness({
  required SourceTransparencyContext context,
  required Future<List<VideoSource>> Function(EntityId) resolve,
  Stream<SourceProbeEvent> Function()? probe,
  bool isTv = false,
  bool detailAdult = false,
  List<String> genres = const [],
  Set<EntityId>? nsfwIds,
  List<({EntityId id, String name})>? candidates,
  SourceProbeGate? gate,
  EntityId? autoSource,
}) {
  final item = MediaItem(
    id: EntityId('show1'),
    title: 'Show',
    url: WebUrl('https://x.example/show'),
    type: ProviderType.anime,
    sourceId: SourceId('src-a'),
  );
  final ep = Episode(
    id: EntityId('ep1'),
    title: 'Episode 1',
    number: 1,
    url: WebUrl('https://x.example/show/ep1'),
  );
  final detail = MediaDetail(
    id: EntityId('show1'),
    title: 'Show',
    url: WebUrl('https://x.example/show'),
    type: ProviderType.anime,
    sourceId: SourceId('src-a'),
    episodes: [ep],
    isAdult: detailAdult,
    genres: genres,
  );
  return MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: DetailSourceTransparency(
          item: item,
          detail: detail,
          episode: ep,
          category: 'sub',
          isTv: isTv,
          contextOverride: context,
          candidatesOverride:
              candidates ??
              const [
                (id: EntityId('src-a'), name: 'Source A'),
                (id: EntityId('src-b'), name: 'Source B'),
              ],
          nsfwSourceIdsOverride: nsfwIds,
          autoSourceOverride: autoSource ?? EntityId('src-a'),
          resolveOverride: resolve,
          probeOverride: probe,
          gateOverride: gate ?? SourceProbeGate(),
          storeOverride: LastSuccessfulSourceStore(),
          autoDelay: Duration.zero,
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('shows sources, auto-checks current, quality/subtitles honest',
      (tester) async {
    var resolves = 0;
    await tester.pumpWidget(
      harness(
        context: ctx(),
        resolve: (id) async {
          resolves++;
          return [
            VideoSource(
              url: WebUrl('https://cdn.example/v.m3u8?token=secret'),
              quality: '1080p',
              subtitles: [
                Subtitle(
                  url: WebUrl('https://x/en.vtt'),
                  lang: 'en',
                  label: 'English',
                ),
              ],
            ),
          ];
        },
      ),
    );
    await tester.pump();
    expect(find.text('Sources & quality'), findsOneWidget);
    expect(find.textContaining('Source A'), findsWidgets);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump();
    expect(resolves, 1, reason: 'auto-check is one source only');
    expect(find.textContaining('Quality: 1080p'), findsOneWidget);
    expect(find.textContaining('Subtitles: English'), findsOneWidget);
    // The other source was not probed: unknown, not invented.
    expect(find.textContaining('Not checked yet'), findsOneWidget);
    expect(find.textContaining('secret'), findsNothing);
    expect(find.text('Check sources'), findsOneWidget);
  });

  testWidgets('check button sweeps candidates through the probe seam',
      (tester) async {
    await tester.pumpWidget(
      harness(
        context: ctx(),
        resolve: (id) async => [
          VideoSource(url: WebUrl('https://cdn.example/v.m3u8'), quality: '720p'),
        ],
        probe: () => Stream.fromIterable([
          (id: EntityId('src-a'), checking: false, skipped: false, hasEpisode: true, rateLimited: false, retryAfter: null),
          (id: EntityId('src-b'), checking: false, skipped: false, hasEpisode: false, rateLimited: false, retryAfter: null),
        ]),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('Check sources'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump();
    expect(find.textContaining('Not available'), findsOneWidget);
    expect(find.textContaining('Available'), findsWidgets);
  });

  for (final (name, context) in [
    ('kids', ctx(isKids: true)),
    ('guest', ctx(isGuest: true)),
    ('incognito', ctx(isIncognito: true)),
    ('unknown identity', ctx(identityLoaded: false)),
    ('adult title without toggle', ctx(titleAdult: true)),
  ]) {
    testWidgets('$name: renders nothing and probes nothing', (tester) async {
      var resolves = 0;
      await tester.pumpWidget(
        harness(
          context: context,
          resolve: (id) async {
            resolves++;
            return const [];
          },
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Sources & quality'), findsNothing);
      expect(find.textContaining('Source A'), findsNothing);
      expect(resolves, 0);
    });
  }

  testWidgets('TV rows and button are D-pad focusable', (tester) async {
    await tester.pumpWidget(
      harness(
        context: ctx(),
        isTv: true,
        resolve: (id) async => const [],
      ),
    );
    await tester.pump();
    // Two rows + the check button.
    expect(find.byType(TvFocusable), findsNWidgets(3));
  });

  testWidgets('M1: NSFW source filtered while toggle off, never resolved',
      (tester) async {
    final resolved = <String>[];
    await tester.pumpWidget(
      harness(
        context: ctx(),
        nsfwIds: {EntityId('cs:AdultPlug')},
        candidates: const [
          (id: EntityId('src-a'), name: 'Source A'),
          (id: EntityId('cs:AdultPlug'), name: 'AdultPlug'),
        ],
        resolve: (id) async {
          resolved.add(id);
          return const [];
        },
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('AdultPlug'), findsNothing);
    expect(resolved, ['src-a']);
  });

  testWidgets('M5: adult metadata arriving after mount closes section',
      (tester) async {
    var resolves = 0;
    Future<List<VideoSource>> resolve(EntityId id) async {
      resolves++;
      return [VideoSource(url: WebUrl('https://cdn.example/v.m3u8'), quality: '720p')];
    }

    await tester.pumpWidget(harness(context: ctx(), resolve: resolve));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Sources & quality'), findsOneWidget);
    // Same title, now adult-marked; toggle still off.
    await tester.pumpWidget(
      harness(context: ctx(titleAdult: true), resolve: resolve, detailAdult: true),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Sources & quality'), findsNothing);
    expect(find.textContaining('Source A'), findsNothing);
    expect(resolves, 1, reason: 'no probe after adult metadata');
  });

  testWidgets('M4: host-shaped candidate name/id never displayed',
      (tester) async {
    await tester.pumpWidget(
      harness(
        context: ctx(),
        candidates: const [
          (id: EntityId('cdn.example.net/hls/9f3a'), name: 'cdn.example.net/hls/9f3a'),
        ],
        autoSource: EntityId('cdn.example.net/hls/9f3a'),
        resolve: (_) async => const [],
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('cdn.example'), findsNothing);
    expect(find.textContaining('9f3a'), findsNothing);
  });

  testWidgets('M2: cache does not leak across accounts, same profile id',
      (tester) async {
    final gate = SourceProbeGate();
    var resolves = 0;
    Future<List<VideoSource>> resolve(EntityId id) async {
      resolves++;
      return [VideoSource(url: WebUrl('https://cdn.example/v.m3u8'), quality: '720p')];
    }

    await tester.pumpWidget(
      harness(context: ctx(identityKey: 'ownerA:default'), resolve: resolve, gate: gate),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(resolves, 1);
    await tester.pumpWidget(
      harness(context: ctx(identityKey: 'ownerB:default'), resolve: resolve, gate: gate),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(resolves, 2, reason: 'account B must not reuse A cache');
  });
}
