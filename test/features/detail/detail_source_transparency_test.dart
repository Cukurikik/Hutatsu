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
  identityKey: 'owner:default',
);

Widget harness({
  required SourceTransparencyContext context,
  required Future<List<VideoSource>> Function(EntityId) resolve,
  Stream<SourceProbeEvent> Function()? probe,
  bool isTv = false,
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
          candidatesOverride: const [
            (id: EntityId('src-a'), name: 'Source A'),
            (id: EntityId('src-b'), name: 'Source B'),
          ],
          autoSourceOverride: EntityId('src-a'),
          resolveOverride: resolve,
          probeOverride: probe,
          gateOverride: SourceProbeGate(),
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
          (id: EntityId('src-a'), checking: false, skipped: false, hasEpisode: true),
          (id: EntityId('src-b'), checking: false, skipped: false, hasEpisode: false),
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
}
