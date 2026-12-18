import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_provider.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_source_info.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/hayase/hayase_manager.dart';
import 'package:hutatsu/core/hayase/hayase_manifest.dart';
import 'package:hutatsu/core/hayase/hayase_ref.dart';
import 'package:hutatsu/core/lnreader/lnreader_extension_service.dart';
import 'package:hutatsu/core/provider/cloudstream_provider.dart';
import 'package:hutatsu/core/provider/provider_registry.dart';
import 'package:hutatsu/core/shosetsu/shosetsu_index.dart';
import 'package:hutatsu/core/shosetsu/shosetsu_manager.dart';
import 'package:hutatsu/core/shosetsu/shosetsu_repo_url.dart';
import 'package:hutatsu/core/zmode/playback_resolver.dart';
import 'package:hutatsu/core/profiles/profile_sources.dart';
import 'package:hutatsu/core/provider/provider_manager.dart';
import 'package:hutatsu/core/zmode/match_store.dart';
import 'package:hutatsu/core/zmode/zmode_ids.dart';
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
  List<String> itemGenres = const [],
  List<MediaTag> detailTags = const [],
  String itemTitle = 'Show',
  SourceId itemSourceId = const SourceId('src-a'),
  SourceId detailSourceId = const SourceId('src-a'),
  bool noCandidatesOverride = false,
  Set<EntityId>? nsfwIds,
  List<({EntityId id, String name})>? candidates,
  SourceProbeGate? gate,
  EntityId? autoSource,
}) {
  final item = MediaItem(
    id: EntityId('show1'),
    title: itemTitle,
    url: WebUrl('https://x.example/show'),
    type: ProviderType.anime,
    sourceId: itemSourceId,
    genres: itemGenres,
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
    sourceId: detailSourceId,
    episodes: [ep],
    isAdult: detailAdult,
    genres: genres,
    tags: detailTags,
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
          candidatesOverride: noCandidatesOverride
              ? null
              : candidates ??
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
  // Fixer-2 M-1: the global MatchStore (pin/last-played/any
  // match, no owner+profile scoping) must never pick this
  // context's direct candidate or auto-probe source — that
  // laundered account A's source into account B's recorded
  // last-successful. Only the current source, or this
  // context's own scoped last-successful, may auto-probe.
  group('M-1 global match never launders across accounts', () {
    late Directory dir;
    late MatchStore matchStore;

    Widget zmHarness({
      required Future<List<VideoSource>> Function(EntityId) resolve,
      LastSuccessfulSourceStore? store,
      List<({EntityId id, String name})>? candidates,
      String itemUrl = 'zm://anime/123',
      String epUrl = 'zm://anime/123/ep/1',
      SourceId sourceId = const SourceId('zm'),
    }) {
      final item = MediaItem(
        id: EntityId('show1'),
        title: 'Show',
        url: WebUrl(itemUrl),
        type: ProviderType.anime,
        sourceId: sourceId,
      );
      final ep = Episode(
        id: EntityId('ep1'),
        title: 'Episode 1',
        number: 1,
        url: WebUrl(epUrl),
      );
      final detail = MediaDetail(
        id: EntityId('show1'),
        title: 'Show',
        url: WebUrl(itemUrl),
        type: ProviderType.anime,
        sourceId: sourceId,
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
              contextOverride: ctx(identityKey: 'ownerB:default'),
              candidatesOverride: candidates,
              resolveOverride: resolve,
              gateOverride: SourceProbeGate(),
              storeOverride: store ?? LastSuccessfulSourceStore(),
              autoDelay: Duration.zero,
            ),
          ),
        ),
      );
    }

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('detail_transparency_m1');
      Hive.init(dir.path);
      matchStore = await MatchStore.open();
      // Account A played this title through src-x: the global
      // record bestFor would have handed to account B.
      const canonical = ZCanonical(ZKind.anime, EntityId('123'));
      await matchStore.save(
        canonical,
        const SourceMatch(
          sourceId: SourceId('src-x'),
          showUrl: ShowUrl('https://x.example/show'),
          showId: ShowId('x1'),
          showTitle: 'Show',
          pinned: false,
        ),
      );
      await matchStore.rememberLastPlayed(
        canonical,
        const SourceId('src-x'),
      );
      if (sl.isRegistered<MatchStore>()) sl.unregister<MatchStore>();
      sl.registerSingleton<MatchStore>(matchStore);
    });

    tearDown(() async {
      if (sl.isRegistered<MatchStore>()) sl.unregister<MatchStore>();
      await Hive.close();
      await dir.delete(recursive: true);
    });

    testWidgets('zm auto-check probes nothing without a scoped '
        'last-successful, despite global match', (tester) async {
      final resolved = <String>[];
      await tester.pumpWidget(
        zmHarness(
          candidates: const [
            (id: EntityId('src-x'), name: 'Source X'),
            (id: EntityId('src-y'), name: 'Source Y'),
          ],
          resolve: (id) async {
            resolved.add(id);
            return [VideoSource(url: WebUrl('https://cdn.example/v.m3u8'), quality: '720p')];
          },
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump();
      expect(resolved, isEmpty);
      expect(find.textContaining('Not checked yet'), findsWidgets);
    });

    testWidgets('zm auto-check probes only the scoped '
        'last-successful source', (tester) async {
      final resolved = <String>[];
      await tester.pumpWidget(
        zmHarness(
          candidates: const [
            (id: EntityId('src-x'), name: 'Source X'),
            (id: EntityId('src-y'), name: 'Source Y'),
          ],
          store: _ScopedStore(
            const LastSuccessfulSource(
              sourceId: EntityId('src-y'),
              name: 'Source Y',
            ),
          ),
          resolve: (id) async {
            resolved.add(id);
            return [VideoSource(url: WebUrl('https://cdn.example/v.m3u8'), quality: '720p')];
          },
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump();
      expect(resolved, ['src-y']);
    });

    testWidgets('direct candidate never comes from the global '
        'match', (tester) async {
      final resolved = <String>[];
      await tester.pumpWidget(
        zmHarness(
          // Metadata title, non-zm episode, no direct source:
          // candidates must be empty, not src-x from bestFor.
          itemUrl: 'zm://anime/123',
          epUrl: 'https://x.example/show/ep1',
          resolve: (id) async {
            resolved.add(id);
            return const [];
          },
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump();
      expect(resolved, isEmpty);
      expect(find.textContaining('src-x'), findsNothing);
      expect(find.textContaining('Source X'), findsNothing);
    });
  });

  testWidgets('LOW: check reconciles stale rows against current '
      'candidates', (tester) async {
    final gate = SourceProbeGate();
    Future<List<VideoSource>> resolve(EntityId id) async => [
      VideoSource(url: WebUrl('https://cdn.example/v.m3u8'), quality: '720p'),
    ];
    Stream<SourceProbeEvent> probe() => Stream.fromIterable([
      (id: EntityId('src-b'), checking: false, skipped: false, hasEpisode: true, rateLimited: false, retryAfter: null),
      (id: EntityId('src-c'), checking: false, skipped: false, hasEpisode: true, rateLimited: false, retryAfter: null),
    ]);
    await tester.pumpWidget(
      harness(context: ctx(), resolve: resolve, gate: gate),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('Source A'), findsWidgets);
    // Candidate set changes (src-a filtered out, src-c added)
    // without an item/episode change; the check must run on
    // the reconciled set, not the stale rows.
    await tester.pumpWidget(
      harness(
        context: ctx(),
        resolve: resolve,
        gate: gate,
        probe: probe,
        candidates: const [
          (id: EntityId('src-b'), name: 'Source B'),
          (id: EntityId('src-c'), name: 'Source C'),
        ],
        autoSource: EntityId('src-b'),
      ),
    );
    await tester.tap(find.text('Check sources'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Source C'), findsWidgets);
    // No stale src-a ROW (the last-successful banner naming it
    // is revalidated when the check finishes, separately).
    expect(find.text('Source A'), findsNothing);
  });

  group('fixer-4 regressions', () {
    testWidgets('M1: adult item genres/tags/title close the '
        'section without the toggle', (tester) async {
      for (final variant in [
        (itemGenres: ['Hentai'], detailTags: <MediaTag>[], itemTitle: 'Show'),
        (
          itemGenres: <String>[],
          detailTags: [const MediaTag(name: 'Erotica')],
          itemTitle: 'Show',
        ),
        (itemGenres: <String>[], detailTags: <MediaTag>[], itemTitle: 'Hentai Show'),
      ]) {
        var resolves = 0;
        await tester.pumpWidget(
          harness(
            context: ctx(),
            itemGenres: variant.itemGenres,
            detailTags: variant.detailTags,
            itemTitle: variant.itemTitle,
            resolve: (id) async {
              resolves++;
              return const [];
            },
          ),
        );
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.text('Sources & quality'), findsNothing);
        expect(resolves, 0);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('M5: stremio candidate filtered, direct stremio '
        'title hidden', (tester) async {
      final resolved = <String>[];
      await tester.pumpWidget(
        harness(
          context: ctx(adultToggle18: true),
          candidates: const [
            (id: EntityId('stremio'), name: 'Stremio'),
            (id: EntityId('src-a'), name: 'Source A'),
          ],
          resolve: (id) async {
            resolved.add(id);
            return [VideoSource(url: WebUrl('https://cdn.example/v.m3u8'), quality: '720p')];
          },
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.textContaining('Stremio'), findsNothing);
      expect(resolved, ['src-a']);
      // Direct: detail names stremio even when the item does not.
      await tester.pumpWidget(
        harness(
          context: ctx(adultToggle18: true),
          detailSourceId: const SourceId('stremio'),
          noCandidatesOverride: true,
          resolve: (id) async {
            resolved.add(id);
            return const [];
          },
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Sources & quality'), findsNothing);
      expect(resolved, ['src-a'], reason: 'no stremio probe');
    });

    testWidgets('H1: direct source unproven non-NSFW fails '
        'closed while toggle off, shown when on', (tester) async {
      var resolves = 0;
      Future<List<VideoSource>> resolve(EntityId id) async {
        resolves++;
        return [VideoSource(url: WebUrl('https://cdn.example/v.m3u8'), quality: '720p')];
      }

      // src-a is a bare JS id with no repo manifest proving it
      // non-NSFW (no registry registered here): toggle off
      // must neither name nor probe it.
      await tester.pumpWidget(
        harness(
          context: ctx(),
          noCandidatesOverride: true,
          resolve: resolve,
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.textContaining('src-a'), findsNothing);
      expect(resolves, 0);
      await tester.pumpWidget(
        harness(
          context: ctx(adultToggle18: true),
          noCandidatesOverride: true,
          resolve: resolve,
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(resolves, 1);
      expect(find.textContaining('Quality: 720p'), findsOneWidget);
    });

    group('H1/M4 aniyomi allInstalled + flag refresh', () {
      late Directory dir;
      late AniyomiManager manager;
      var activeProfile = 'a';

      AniyomiProvider aniProvider(int id, {bool nsfw = false}) =>
          AniyomiProvider(
            info: AniyomiSourceInfo(
              id: EntityNumericId(id),
              name: 'Ani $id',
              lang: 'en',
              baseUrl: const BaseUrl('https://example.com'),
              pkg: 'com.test.$id',
              nsfw: nsfw,
            ),
          );

      setUp(() async {
        dir = await Directory.systemTemp.createTemp('detail_transparency_f4');
        Hive.init(dir.path);
        await ProfileSources.init();
        activeProfile = 'a';
        final profiles = ProfileSources(
          activeProfileId: () => activeProfile,
        );
        await profiles.setUsesPrimary(const ProfileId('a'), false);
        await profiles.setUsesPrimary(const ProfileId('b'), false);
        // Profile A owns the NSFW extension; profile B is active.
        await profiles.addOwner(
          ProfileSources.nsAni,
          'com.test.1',
          alreadyOnDevice: false,
        );
        activeProfile = 'b';
        manager = AniyomiManager(profiles: profiles)
          ..register(aniProvider(1, nsfw: true));
        if (sl.isRegistered<AniyomiManager>()) {
          sl.unregister<AniyomiManager>();
        }
        sl.registerSingleton<AniyomiManager>(manager);
      });

      tearDown(() async {
        if (sl.isRegistered<AniyomiManager>()) {
          sl.unregister<AniyomiManager>();
        }
        await Hive.close();
        await dir.delete(recursive: true);
      });

      testWidgets('H1: NSFW source owned by another profile is '
          'filtered (allInstalled, not all)', (tester) async {
        // The active profile does not own ani:1, so the old
        // .all enumeration never saw its NSFW flag.
        expect(manager.all, isEmpty);
        expect(manager.allInstalled, hasLength(1));
        final resolved = <String>[];
        await tester.pumpWidget(
          harness(
            context: ctx(),
            candidates: const [
              (id: EntityId('ani:1'), name: 'Ani 1'),
              (id: EntityId('src-a'), name: 'Source A'),
            ],
            resolve: (id) async {
              resolved.add(id);
              return const [];
            },
          ),
        );
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.textContaining('Ani 1'), findsNothing);
        expect(resolved, ['src-a']);
      });

      testWidgets('M4: NSFW flag learned while open refreshes '
          'candidates', (tester) async {
        final resolved = <String>[];
        await tester.pumpWidget(
          harness(
            context: ctx(),
            candidates: const [
              (id: EntityId('ani:2'), name: 'Ani 2'),
              (id: EntityId('src-a'), name: 'Source A'),
            ],
            resolve: (id) async {
              resolved.add(id);
              return const [];
            },
          ),
        );
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.textContaining('Ani 2'), findsWidgets);
        // The extension registers late, flagged NSFW: the
        // manager notification must re-filter the rows.
        manager.register(aniProvider(2, nsfw: true));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.textContaining('Ani 2'), findsNothing);
        // The candidate set changed, so the refreshed section
        // re-checks the current source under its new cache
        // key; ani:2 itself is never probed.
        expect(resolved, ['src-a', 'src-a']);
      });
    });
  });

  group('fixer-5 regressions', () {
    void register<T extends Object>(T value) {
      if (sl.isRegistered<T>()) sl.unregister<T>();
      sl.registerSingleton<T>(value);
    }

    void unregister<T extends Object>() {
      if (sl.isRegistered<T>()) sl.unregister<T>();
    }

    testWidgets('CS proof fails closed when nsfwSourceIds '
        'throws, shown when toggle on', (tester) async {
      final cs = _FakeCsManager(
        providers: [
          CloudStreamProvider(
            name: 'CleanPlug',
            lang: 'en',
            types: const ['Movie'],
          ),
        ],
        throwOnNsfw: true,
      );
      register<CloudStreamManager>(cs);
      addTearDown(() => unregister<CloudStreamManager>());
      var resolves = 0;
      Future<List<VideoSource>> resolve(EntityId id) async {
        resolves++;
        return [
          VideoSource(
            url: WebUrl('https://cdn.example/v.m3u8'),
            quality: '720p',
          ),
        ];
      }

      // The provider itself is clean-typed, but the catalog
      // enumeration that could flag it throws: no proof, so
      // toggle-off neither names nor probes it.
      await tester.pumpWidget(
        harness(
          context: ctx(),
          itemSourceId: const SourceId('cs:CleanPlug'),
          detailSourceId: const SourceId('cs:CleanPlug'),
          autoSource: const EntityId('cs:CleanPlug'),
          noCandidatesOverride: true,
          resolve: resolve,
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.textContaining('CleanPlug'), findsNothing);
      expect(resolves, 0);
      await tester.pumpWidget(
        harness(
          context: ctx(adultToggle18: true),
          itemSourceId: const SourceId('cs:CleanPlug'),
          detailSourceId: const SourceId('cs:CleanPlug'),
          autoSource: const EntityId('cs:CleanPlug'),
          noCandidatesOverride: true,
          resolve: resolve,
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(resolves, 1);
      expect(find.textContaining('Quality: 720p'), findsOneWidget);
    });

    testWidgets('shosetsu clean signal is not proof: fails '
        'closed while toggle off', (tester) async {
      const repo = ShosetsuRepo(
        key: 'https://example.com/shosetsu',
        url: 'https://example.com/shosetsu',
        name: 'Repo',
        scripts: [
          ShosetsuScriptInfo(
            id: '1',
            name: 'Clean Novel',
            fileName: 'clean.lua',
            lang: 'en',
            version: '1',
            libVer: '1',
          ),
        ],
        libraries: [],
        userEnabled: {},
      );
      register<ShosetsuManager>(_FakeShosetsuManager([repo]));
      addTearDown(() => unregister<ShosetsuManager>());
      final sourceId = SourceId(shosetsuSourceId(repo.tag, '1'));
      var resolves = 0;
      Future<List<VideoSource>> resolve(EntityId id) async {
        resolves++;
        return [
          VideoSource(
            url: WebUrl('https://cdn.example/v.m3u8'),
            quality: '720p',
          ),
        ];
      }

      // isNsfw=false is only a missing name signal (the index
      // has no flag): not authoritative, so no proof.
      await tester.pumpWidget(
        harness(
          context: ctx(),
          itemSourceId: sourceId,
          detailSourceId: sourceId,
          autoSource: EntityId(sourceId),
          noCandidatesOverride: true,
          resolve: resolve,
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(resolves, 0);
      expect(find.textContaining('Quality: 720p'), findsNothing);
      await tester.pumpWidget(
        harness(
          context: ctx(adultToggle18: true),
          itemSourceId: sourceId,
          detailSourceId: sourceId,
          autoSource: EntityId(sourceId),
          noCandidatesOverride: true,
          resolve: resolve,
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(resolves, 1);
    });

    testWidgets('ani direct label guarded when SourceRepository '
        'not registered', (tester) async {
      // Registry + CS present (the old guard passed) but no
      // SourceRepository: detailSourceLabel's ani: branch
      // used to throw on the unguarded lookup.
      register<ProviderRegistry>(_FakeRegistry());
      register<CloudStreamManager>(_FakeCsManager());
      final manager = AniyomiManager()
        ..register(
          AniyomiProvider(
            info: AniyomiSourceInfo(
              id: EntityNumericId(2),
              name: 'Ani 2',
              lang: 'en',
              baseUrl: const BaseUrl('https://example.com'),
              pkg: 'com.test.2',
              nsfw: false,
            ),
          ),
        );
      register<AniyomiManager>(manager);
      addTearDown(() {
        unregister<ProviderRegistry>();
        unregister<CloudStreamManager>();
        unregister<AniyomiManager>();
      });
      var resolves = 0;
      await tester.pumpWidget(
        harness(
          context: ctx(),
          itemSourceId: const SourceId('ani:2'),
          detailSourceId: const SourceId('ani:2'),
          autoSource: const EntityId('ani:2'),
          noCandidatesOverride: true,
          resolve: (id) async {
            resolves++;
            return [
              VideoSource(
                url: WebUrl('https://cdn.example/v.m3u8'),
                quality: '720p',
              ),
            ];
          },
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
      expect(resolves, 1);
      expect(find.textContaining('Quality: 720p'), findsOneWidget);
    });

    testWidgets('knownSafe/allRepos read once per candidates, '
        'not per candidate', (tester) async {
      final registry = _FakeRegistry(
        knownSafe: {
          const SourceId('src-a'),
          const SourceId('src-b'),
          const SourceId('src-c'),
        },
      );
      const repo = HayaseRepo(
        key: 'https://example.com/index.json',
        url: 'https://example.com/index.json',
        name: 'Repo',
        extensions: [
          HayaseExtensionInfo(
            id: 'ext1',
            name: 'Ext 1',
            codeUrl: 'https://example.com/ext1.js',
          ),
          HayaseExtensionInfo(
            id: 'ext2',
            name: 'Ext 2',
            codeUrl: 'https://example.com/ext2.js',
          ),
        ],
        filteredCounts: {},
        userEnabled: {},
      );
      final hayase = _FakeHayaseManager([repo]);
      final resolver = _FakeResolver([
        (id: const EntityId('src-a'), name: 'Source A'),
        (id: const EntityId('src-b'), name: 'Source B'),
        (id: const EntityId('src-c'), name: 'Source C'),
        (
          id: EntityId(hayaseSourceId(repo.tag, 'ext1')),
          name: 'Ext 1',
        ),
        (
          id: EntityId(hayaseSourceId(repo.tag, 'ext2')),
          name: 'Ext 2',
        ),
      ]);
      register<ProviderRegistry>(registry);
      register<HayaseManager>(hayase);
      register<PlaybackResolver>(resolver);
      addTearDown(() {
        unregister<ProviderRegistry>();
        unregister<HayaseManager>();
        unregister<PlaybackResolver>();
      });
      await tester.pumpWidget(
        _zmWidget(
          context: ctx(),
          resolve: (_) async => const [],
        ),
      );
      await tester.pump();
      expect(find.textContaining('Source A'), findsWidgets);
      expect(find.textContaining('Ext 2'), findsWidgets);
      expect(registry.knownSafeCalls, 1);
      expect(hayase.allReposCalls, 1);
      await tester.pumpWidget(const SizedBox());
    });

    group('LNReader box refresh', () {
      late Directory dir;

      setUp(() async {
        dir = await Directory.systemTemp.createTemp(
          'detail_transparency_lnr',
        );
        Hive.init(dir.path);
        await Hive.openBox<Map>(LnReaderExtensionService.boxName);
      });

      tearDown(() async {
        await Hive.close();
        await dir.delete(recursive: true);
      });

      testWidgets('plugin install while open refreshes '
          'candidates', (tester) async {
        final resolver = _FakeResolver([
          (id: const EntityId('lnr:a'), name: 'Novel A'),
        ]);
        if (sl.isRegistered<PlaybackResolver>()) {
          sl.unregister<PlaybackResolver>();
        }
        sl.registerSingleton<PlaybackResolver>(resolver);
        addTearDown(() {
          if (sl.isRegistered<PlaybackResolver>()) {
            sl.unregister<PlaybackResolver>();
          }
        });
        await tester.pumpWidget(
          _zmWidget(
            context: ctx(adultToggle18: true),
            resolve: (_) async => const [],
          ),
        );
        await tester.pump();
        expect(find.textContaining('Novel A'), findsWidgets);
        // Plugin B installed (box write) and the resolver now
        // lists it instead of A: the box watch must refresh
        // the rows without reopening Detail.
        resolver.candidates = [
          (id: const EntityId('lnr:b'), name: 'Novel B'),
        ];
        await tester.runAsync(() async {
          await Hive.box<Map>(
            LnReaderExtensionService.boxName,
          ).put('b', {'id': 'b', 'name': 'Novel B'});
          await Future<void>.delayed(
            const Duration(milliseconds: 50),
          );
        });
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.textContaining('Novel B'), findsWidgets);
        expect(find.textContaining('Novel A'), findsNothing);
        await tester.pumpWidget(const SizedBox());
      });
    });
  });
}

Widget _zmWidget({
  required SourceTransparencyContext context,
  required Future<List<VideoSource>> Function(EntityId) resolve,
}) {
  final item = MediaItem(
    id: EntityId('show1'),
    title: 'Show',
    url: WebUrl('zm://anime/123'),
    type: ProviderType.anime,
    sourceId: const SourceId('zm'),
  );
  final ep = Episode(
    id: EntityId('ep1'),
    title: 'Episode 1',
    number: 1,
    url: WebUrl('zm://anime/123/ep/1'),
  );
  final detail = MediaDetail(
    id: EntityId('show1'),
    title: 'Show',
    url: WebUrl('zm://anime/123'),
    type: ProviderType.anime,
    sourceId: const SourceId('zm'),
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
          contextOverride: context,
          resolveOverride: resolve,
          gateOverride: SourceProbeGate(),
          storeOverride: LastSuccessfulSourceStore(),
          // No auto-check: candidate computation under test is
          // the mount-time one only.
          autoDelay: const Duration(hours: 1),
        ),
      ),
    ),
  );
}

class _FakeCsManager extends ChangeNotifier
    implements CloudStreamManager {
  _FakeCsManager({this.providers = const [], this.throwOnNsfw = false});
  final List<CloudStreamProvider> providers;
  final bool throwOnNsfw;

  @override
  List<CloudStreamProvider> get all => providers;

  @override
  Set<SourceId> nsfwSourceIds() {
    if (throwOnNsfw) throw StateError('catalog unreadable');
    return const {};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

class _FakeRegistry implements ProviderRegistry {
  _FakeRegistry({this.knownSafe = const {}});
  final Set<SourceId> knownSafe;
  var knownSafeCalls = 0;

  @override
  Set<SourceId> nsfwSourceIds() => const {};

  @override
  Set<SourceId> knownSafeSourceIds() {
    knownSafeCalls++;
    return knownSafe;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

class _FakeHayaseManager extends ChangeNotifier
    implements HayaseManager {
  _FakeHayaseManager(this.repoList);
  final List<HayaseRepo> repoList;
  var allReposCalls = 0;

  @override
  List<HayaseRepo> get allRepos {
    allReposCalls++;
    return repoList;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

class _FakeShosetsuManager extends ChangeNotifier
    implements ShosetsuManager {
  _FakeShosetsuManager(this.repoList);
  final List<ShosetsuRepo> repoList;

  @override
  List<ShosetsuRepo> get allRepos => repoList;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

class _FakeResolver implements PlaybackResolver {
  _FakeResolver(this.candidates);
  List<({EntityId id, String name})> candidates;

  @override
  List<({EntityId id, String name})> candidatesForEpisode(
    EpisodeUrl zmEpisodeUrl,
  ) => candidates;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

/// A last-successful store with one scoped record, no Hive.
class _ScopedStore extends LastSuccessfulSourceStore {
  _ScopedStore(this.value);
  final LastSuccessfulSource value;

  @override
  LastSuccessfulSource? read(
    String identityKey,
    ProfileId profileId,
    String titleKey,
  ) => value;
}
