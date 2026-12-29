import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_repo.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/mangayomi/mangayomi_manager.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/profiles/profile_sources.dart';
import 'package:hutatsu/core/provider/default_repo_seed.dart';
import 'package:hutatsu/core/provider/provider_repo_registry.dart';
import 'package:hutatsu/features/sources/aniyomi_repo_tab.dart';
import 'package:hutatsu/features/sources/lnreader_sources_screen.dart';
import 'package:hutatsu/features/sources/mihon_repo_tab.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/sources/suggested_repo_section.dart';
import 'package:hutatsu/features/sources/suggested_repos.dart';
import 'package:hutatsu_source_bridge/hutatsu_source_bridge.dart';

/// Fake Mangayomi bridge service: an in-memory repository list, recording
/// every add so a test can prove which spelling was registered.
class _FakeMangayomiService extends MangayomiExtensionService {
  _FakeMangayomiService() : super(Directory('/unused'));

  final List<Uri> repos = [];
  final List<Uri> addCalls = [];

  @override
  Future<List<Uri>> repositories() async => List.of(repos);
  @override
  Future<List<InstalledMangayomiSource>> installed() async => const [];
  @override
  Future<List<MangayomiSource>> addRepository(Uri url) async {
    addCalls.add(url);
    if (!repos.contains(url)) repos.add(url);
    return const [];
  }

  @override
  void dispose() {}
}

/// Fake manifest transport for the native registry: canned manifest for
/// any request, recording which spelling was fetched.
class _FakeManifestAdapter implements HttpClientAdapter {
  final List<Uri> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options.uri);
    return ResponseBody.fromString(
      jsonEncode({'name': 'Hutatsu JS providers', 'sources': const []}),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

// Ronde 45: curated one-tap repo suggestions. The owner reversed the old
// "never suggest repositories" stance for this list only: suggestions are
// never seeded or fetched, adult-only repos are absent, and a tap goes
// through each format's manual add-repo path (locked by the dialog tests).
void main() {
  group('suggested repo data', () {
    test('exactly 90 entries with per-format counts locked', () {
      // 11 ronde-45 entries + 47 CloudStream (ronde 46: 45 of the 47
      // documented unique URLs; eclipsia and the Vietnamese repo
      // joined in ronde 48 after re-verification proved both index
      // files healthy) + 8 curated Stremio addons (ronde 47,
      // manifest-verified only) + 6 Nuvio plugin repos (ronde 49,
      // manifest-verified only) + 4 Seanime marketplaces (ronde
      // 51, index-verified only; 5rahim lists no supported
      // extension and Carloss616 answers 404).
      expect(kSuggestedRepos, hasLength(90)); // +1 Hutatsu default repository (owner 23 Dec 2026) // +1 IReader (ronde 54), +1 wasu (14 Dec), +3 Shosetsu (ronde 56), +1 Kotatsu (ronde 57), +4 Hayase (ronde 58; NZB index absent), +1 Echo (ronde 59)
      int count(SuggestedRepoFormat f) =>
          kSuggestedRepos.where((r) => r.format == f).length;
      expect(count(SuggestedRepoFormat.hutatsu), 2);
      expect(count(SuggestedRepoFormat.mangayomi), 4);
      expect(count(SuggestedRepoFormat.aniyomi), 3);
      expect(count(SuggestedRepoFormat.mihon), 3);
      expect(count(SuggestedRepoFormat.lnreader), 1);
      expect(count(SuggestedRepoFormat.cloudstream), 47);
      expect(count(SuggestedRepoFormat.stremio), 8);
      expect(count(SuggestedRepoFormat.nuvio), 6);
      expect(count(SuggestedRepoFormat.seanime), 4);
      expect(count(SuggestedRepoFormat.tsundoku), 2);
      expect(count(SuggestedRepoFormat.ireader), 1);
      expect(count(SuggestedRepoFormat.kotatsu), 1);
      expect(count(SuggestedRepoFormat.shosetsu), 3);
      expect(count(SuggestedRepoFormat.hayase), 4);
      expect(count(SuggestedRepoFormat.echo), 1);
    });

    test('URLs are the exact canonical allowlist', () {
      expect(kSuggestedRepos.map((r) => r.url).toList(), [
        kDefaultRepoUrl,
        kSecondDefaultRepoUrl,
        kDefaultAniyomiRepoUrl,
        'https://raw.githubusercontent.com/Swakshan/mangayomi-swak-extensions/refs/heads/main/anime_index.json',
        'https://raw.githubusercontent.com/Swakshan/mangayomi-swak-extensions/refs/heads/main/index.json',
        'https://raw.githubusercontent.com/Mallyd11/mangayomi-anime-extensions/main/anime_index.json',
        'https://raw.githubusercontent.com/Mallyd11/mangayomi-anime-extensions/main/index.json',
        'https://raw.githubusercontent.com/yuzono/anime-repo/repo',
        'https://raw.githubusercontent.com/Secozzi/aniyomi-extensions/refs/heads/repo',
        'https://raw.githubusercontent.com/keiyoushi/extensions/repo',
        'https://raw.githubusercontent.com/Kareadita/tach-extension/repo',
        'https://raw.githubusercontent.com/Suwayomi/tachiyomi-extension/repo',
        'https://raw.githubusercontent.com/NovelSourcery/extensions/repo',
        'https://raw.githubusercontent.com/wasu-code/novel-compat-shosetsu/repo',
        'https://raw.githubusercontent.com/IReaderorg/IReader-extensions/refs/heads/repov2',
        'https://raw.githubusercontent.com/skepsun/k-parsers-r/repo',
        'https://raw.githubusercontent.com/LNReader/lnreader-plugins/plugins/v3.0.0/.dist/plugins.min.json',
        'https://raw.githubusercontent.com/Asm0d3usX/CloudX/builds/repo.json',
        'https://raw.githubusercontent.com/TeKuma25/IndoStream/builds/repo.json',
        'https://raw.githubusercontent.com/Asm0d3usX/AnimeX/builds/repo.json',
        'https://raw.githubusercontent.com/HatsuneMikuUwU/AnimeX/refs/heads/master/repo.json',
        'https://raw.githubusercontent.com/ExtremeBoyGG/nonton-indo/builds/repo.json',
        'https://raw.githubusercontent.com/arranoust/MiraiExt-CloudStream/builds/repo.json',
        'https://raw.githubusercontent.com/Abodabodd/re-3arabi/refs/heads/main/repo.json',
        'https://raw.githubusercontent.com/med1245/cartoonyrepo/builds/repo.json',
        'https://raw.githubusercontent.com/sagemoon1996/cloudstream-repo/builds/repo.json',
        'https://raw.githubusercontent.com/mouradchaouche/cloudstream-frenchrepo/main/repo.json',
        'https://github.com/aslafy-z/cloudstream-plugins/releases/download/catalog-stable/repo.json',
        'https://raw.githubusercontent.com/yorik100/Cloudstream/refs/heads/builds/repo.json',
        'https://git.disroot.org/ayza/FStream/raw/branch/main/repo.json',
        'https://codeberg.org/zzikozz/frencharchive/raw/branch/Release/repo.json',
        'https://raw.githubusercontent.com/DieGon7771/ItaliaInStreaming/builds/repo.json',
        'https://raw.githubusercontent.com/doGior/doGiorsHadEnough/refs/heads/builds/repo.json',
        'https://raw.githubusercontent.com/Gian-Fr/ItalianProvider/builds/repo.json',
        'https://raw.githubusercontent.com/Bnyro/GermanProviders/refs/heads/master/repo.json',
        'https://raw.githubusercontent.com/CakesTwix/cloudstream-extensions-uk/master/repo.json',
        'https://raw.githubusercontent.com/F0Rextasy/bigbullapp-cs/master/repo.json',
        'https://raw.githubusercontent.com/animesfhd/cloudstream-extensions/main/builds/repo.json',
        'https://raw.githubusercontent.com/saimuelbr/saimuelrepo/refs/heads/main/builds/repo.json',
        'https://raw.githubusercontent.com/redblacker8/storm-ext/refs/heads/builds/repo.json',
        'https://raw.githubusercontent.com/Faisal0786/Desi/main/repo.json',
        'https://raw.githubusercontent.com/dipender98/Indflix/main/repo.json',
        'https://raw.githubusercontent.com/SaurabhKaperwan/CSX/builds/CS.json',
        'https://raw.githubusercontent.com/Sushan64/NetMirror-Extension/refs/heads/builds/Netflix.json',
        'https://raw.githubusercontent.com/Mamun015/mamun015-cloudstream-bdix/master/repo.json',
        'https://raw.githubusercontent.com/redowan99/Redowan-CloudStream/master/repo.json',
        'https://raw.githubusercontent.com/sealinwater/north/builds/repo.json',
        'https://gitlab.com/tearrs/cloudstream-vietnamese/-/raw/main/repo.json',
        'https://raw.githubusercontent.com/RVRBEAST76/allforu-repo/builds/repo.json',
        'https://raw.githubusercontent.com/rockhero1234/cinephile/refs/heads/builds/repo.json',
        'https://raw.githubusercontent.com/recloudstream/extensions/master/repo.json',
        'https://raw.githubusercontent.com/NivinCNC/CNCVerse-Cloud-Stream-Extension/refs/heads/builds/CNC.json',
        'https://raw.githubusercontent.com/Kraptor123/cs-Karma/refs/heads/master/repo.json',
        'https://cs.eclipsia.dpdns.org/repo.json',
        'https://raw.githubusercontent.com/FlummoxGamer/FLUMMOX-Repo/builds/repo.json',
        'https://raw.githubusercontent.com/Luna712/Luna712-CloudStream-Extensions/master/repo.json',
        'https://raw.githubusercontent.com/phisher98/cloudstream-extensions-phisher/refs/heads/builds/repo.json',
        'https://raw.githubusercontent.com/kotlinsyd/plaviohd/builds/repo.json',
        'https://raw.githubusercontent.com/KSHITIJ8473/raghav/builds/repo.json',
        'https://raw.githubusercontent.com/Reflex755/ReflexRepo/refs/heads/builds/repo.json',
        'https://raw.githubusercontent.com/CranberrySoup/AniyomiCompatExtension/master/repo.json',
        'https://raw.githubusercontent.com/errorcode26/Ayu-CloudStream-Games/builds/repo.json',
        'https://raw.githubusercontent.com/self-similarity/MegaRepo/builds/repo.json',
        'https://raw.githubusercontent.com/techtanic/SkillShare-Repo/builds/repo.json',
        'https://stream1.pencarimovie.com/manifest.json',
        'https://muvibox.znzcloud.my.id/manifest.json',
        'https://opensubtitles-v3.strem.io/manifest.json',
        'https://94c8cb9f702d-tmdb-addon.baby-beamup.club/manifest.json',
        'https://anime-kitsu.strem.fun/manifest.json',
        'https://dev.nebulawp.org/stremio/archive.org-addon/manifest.json',
        'https://7a82163c306e-stremio-netflix-catalog-addon.baby-beamup.club/manifest.json',
        'https://addon.notorrent2.workers.dev/manifest.json',
        'https://raw.githubusercontent.com/Gowaru/gowaru-nuvio-providers/refs/heads/main/manifest.json',
        'https://raw.githubusercontent.com/kaminarizz/Kamirama-Plugin/main/manifest.json',
        'https://raw.githubusercontent.com/KennethJYS/Nuvio-Providers-Latino/refs/heads/main/manifest.json',
        'https://raw.githubusercontent.com/mooncrown04/nuviotr/refs/heads/main/manifest.json',
        'https://raw.githubusercontent.com/fmustafayaman/turkish-nuvio/main/manifest.json',
        'https://raw.githubusercontent.com/Wekmed/nuvio/refs/heads/main/manifest.json',
        'https://raw.githubusercontent.com/Bas1874/Seanime-Marketplace/main/Marketplace/Main.json',
        'https://raw.githubusercontent.com/Seanime-contributions/Seanime-Providers/main/marketplace/main.json',
        'https://raw.githubusercontent.com/ASleepyDrink/Seanime-Stuff/refs/heads/main/marketplace.json',
        'https://raw.githubusercontent.com/Jhoorodre/seanime-provider/master/marketplace.json',
        'https://repo.shosetsu.app/universe/',
        'https://jobobby04.github.io/ShosetsuExtensions/master/',
        'https://raw.githubusercontent.com/capthehacker99/ShosetLazyExtensions/master/',
        'https://exten.pages.dev/index.json',
        'https://exten.pages.dev/dub/index.json',
        'https://exten.pages.dev/multi/index.json',
        'https://exten.pages.dev/hentai/index.json',
        'https://raw.githubusercontent.com/itsmechinmoy/echo-extensions/main/echo_extensions.json',
      ]);
    });

    test('every URL is https without query/fragment, suffix per format', () {
      for (final repo in kSuggestedRepos) {
        final uri = Uri.parse(repo.url);
        expect(uri.scheme, 'https', reason: repo.name);
        expect(uri.host, isNotEmpty, reason: repo.name);
        expect(uri.hasQuery, isFalse, reason: repo.name);
        expect(uri.hasFragment, isFalse, reason: repo.name);
        switch (repo.format) {
          case SuggestedRepoFormat.hutatsu:
            expect(repo.url, endsWith('/index.json'), reason: repo.name);
          case SuggestedRepoFormat.mangayomi:
            expect(
              repo.url,
              endsWith(
                repo.kind == SuggestedRepoKind.anime
                    ? '/anime_index.json'
                    : '/index.json',
              ),
              reason: repo.name,
            );
          case SuggestedRepoFormat.aniyomi:
          case SuggestedRepoFormat.mihon:
          case SuggestedRepoFormat.tsundoku:
          case SuggestedRepoFormat.kotatsu:
          case SuggestedRepoFormat.ireader:
            // Stored value is the canonical base directory, already
            // normalised — no index filename to strip.
            expect(AniyomiRepo.normalizeBase(repo.url), repo.url,
                reason: repo.name);
          case SuggestedRepoFormat.lnreader:
            expect(repo.url, endsWith('/plugins.min.json'),
                reason: repo.name);
          case SuggestedRepoFormat.cloudstream:
            // repo.json for most; CNC.json/CS.json/Netflix.json are
            // equally valid index filenames in this format.
            expect(repo.url, endsWith('.json'), reason: repo.name);
          case SuggestedRepoFormat.stremio:
          case SuggestedRepoFormat.nuvio:
            expect(repo.url, endsWith('/manifest.json'), reason: repo.name);
            expect(uri.userInfo, isEmpty, reason: repo.name);
          case SuggestedRepoFormat.seanime:
            expect(repo.url, endsWith('.json'), reason: repo.name);
            expect(uri.userInfo, isEmpty, reason: repo.name);
          case SuggestedRepoFormat.hayase:
            // Torrent index; the NZB index is deliberately absent
            // (ronde 58 filters NZB out of v1).
            expect(repo.url, endsWith('/index.json'), reason: repo.name);
            expect(repo.url, isNot(contains('/nzb/')), reason: repo.name);
            expect(uri.userInfo, isEmpty, reason: repo.name);
          case SuggestedRepoFormat.echo:
            // Echo index JSON array (ronde 59).
            expect(repo.url, endsWith('.json'), reason: repo.name);
            expect(uri.userInfo, isEmpty, reason: repo.name);
          case SuggestedRepoFormat.shosetsu:
            // Stored value is the repository base directory;
            // index.json is derived from it (ronde 56).
            expect(repo.url, endsWith('/'), reason: repo.name);
            expect(uri.userInfo, isEmpty, reason: repo.name);
        }
      }
    });

    test('unique after canonicalisation', () {
      final keys = [
        for (final r in kSuggestedRepos) suggestedRepoUrlKey(r.format, r.url),
      ];
      expect(keys.toSet(), hasLength(keys.length));
    });

    test('clean is claimed only where a sampled index proved it', () {
      final clean = kSuggestedRepos
          .where((r) => r.nsfw == SuggestedRepoNsfw.clean)
          .map((r) => r.name)
          .toList();
      expect(clean, ['Hutatsu', 'Hutatsu Aniyomi', 'Swakshan (anime)']);
      final mixed = kSuggestedRepos
          .where((r) => r.nsfw == SuggestedRepoNsfw.mixed)
          .map((r) => r.name)
          .toList();
      expect(mixed, [
        'Mallyd11 (anime)',
        'yuzono',
        'Secozzi',
        'keiyoushi',
        'NovelSourcery',
        'IReader', // ronde 54: official index carries nsfw entries
        'Kotatsu-Redo Parsers', // ronde 57: index nsfw:1 + HENTAI_MANGA sources
        // CloudStream mixed = fetched plugin list carried
        // tvTypes-NSFW plugins (ronde 46); no CloudStream entry is
        // clean — a snapshot without flags is not a promise.
        'Indostream Repo',
        'AnimeX (HatsuneMikuUwU)',
        'nonton-indo',
        'CakesTwix Providers Repository',
        "Redowan's BDIX repository",
        'Cinephile',
        // Seanime mixed = fetched index proved explicitly adult
        // extensions in the supported subset (ronde 51).
        'Bas1874 Seanime Marketplace',
        'Seanime Providers (community)',
        'ASleepyDrink Seanime Stuff',
        // Ronde 58: the Hayase hentai index is explicitly adult
        // beside its unflagged sibling indexes — mixed, gated.
        'Hayase Extensions (18+)',
      ]);
    });

    test('forbidden repositories are absent', () {
      final joined = kSuggestedRepos.map((r) => r.url).join('\n');
      for (final forbidden in [
        'm2k3a',
        'gato404',
        'cursed-manga-repo',
        'cdn.jsdelivr.net',
        'gcore.jsdelivr.net',
        // exten.pages.dev left this forbidden list in ronde 58:
        // the owner ordered Hayase torrent extensions, so its
        // sub/dub/multi/hentai indexes are suggested (the NZB
        // index stays absent — NZB is filtered out of v1).
        // Wasu left this forbidden list by owner decision
        // 14 Dec 2026 05:28 WIB: nested adapters allowed, repo
        // suggested as unverified (see tsundoku tests).
        // Ronde 47 exclusions: Cinemeta duplicates the built-in
        // metadata addon; the rest answered 502, declared
        // configurationRequired, or aggregate torrent/debrid.
        'v3-cinemeta',
        'muvindo',
        'dubbindo',
        'opensubtitlesv3-pro',
        'tmdb-discover',
        'letterboxd',
        'subdl',
        'wyzie',
        'subsource',
        'mdblist',
        'nopremium',
        'aiocatalogs',
        'torrentio',
        'USERID',
      ]) {
        expect(joined, isNot(contains(forbidden)), reason: forbidden);
      }
    });

    test('mangayomi suggestions narrow by kind', () {
      final anime = suggestedReposFor(
        SuggestedRepoFormat.mangayomi,
        kind: SuggestedRepoKind.anime,
      );
      expect(anime.map((r) => r.name), ['Swakshan (anime)', 'Mallyd11 (anime)']);
      final novel = suggestedReposFor(
        SuggestedRepoFormat.mangayomi,
        kind: SuggestedRepoKind.novel,
      );
      expect(novel, isEmpty);
    });
  });

  group('already-added equivalence', () {
    final yuzono = kSuggestedRepos.firstWhere((r) => r.name == 'yuzono');
    final keiyoushi = kSuggestedRepos.firstWhere((r) => r.name == 'keiyoushi');

    test('base, trailing slash and index filenames all match', () {
      for (final variant in [
        'https://raw.githubusercontent.com/yuzono/anime-repo/repo',
        'https://raw.githubusercontent.com/yuzono/anime-repo/repo/',
        'https://raw.githubusercontent.com/yuzono/anime-repo/repo/index.min.json',
        'https://raw.githubusercontent.com/yuzono/anime-repo/repo/index.json',
        'https://raw.githubusercontent.com/yuzono/anime-repo/repo/index.pb',
      ]) {
        expect(isSuggestedRepoAdded(yuzono, [variant]), isTrue,
            reason: variant);
      }
    });

    test('CDN mirror spellings match the canonical repo', () {
      expect(
        isSuggestedRepoAdded(yuzono, [
          'https://cdn.jsdelivr.net/gh/yuzono/anime-repo@repo/index.min.json',
        ]),
        isTrue,
      );
      expect(
        isSuggestedRepoAdded(keiyoushi, [
          'https://gcore.jsdelivr.net/gh/keiyoushi/extensions@repo/index.pb',
          'https://cdn.jsdelivr.net/gh/keiyoushi/extensions@repo',
        ]),
        isTrue,
      );
      expect(
        isSuggestedRepoAdded(keiyoushi, [
          'https://github.com/keiyoushi/extensions/raw/repo/index.pb',
        ]),
        isTrue,
      );
    });

    test('a different repo does not match', () {
      expect(
        isSuggestedRepoAdded(yuzono, [
          'https://raw.githubusercontent.com/Secozzi/aniyomi-extensions/refs/heads/repo',
        ]),
        isFalse,
      );
    });

    test('mangayomi anime added does not mark manga added', () {
      final anime = kSuggestedRepos.firstWhere(
        (r) => r.name == 'Swakshan (anime)',
      );
      final manga = kSuggestedRepos.firstWhere(
        (r) => r.name == 'Swakshan (manga)',
      );
      expect(isSuggestedRepoAdded(anime, [anime.url]), isTrue);
      expect(isSuggestedRepoAdded(manga, [anime.url]), isFalse);
    });
  });

  group('suggested section widget', () {
    Widget wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

    testWidgets('mixed repo badges contains-18+, tap hands URL to onAdd',
        (tester) async {
      SuggestedRepo? tapped;
      await tester.pumpWidget(wrap(SuggestedRepoSection(
        repos: suggestedReposFor(SuggestedRepoFormat.aniyomi),
        addedUrls: const [],
        onAdd: (repo) => tapped = repo,
      )));
      expect(find.text('SUGGESTED REPOSITORIES'), findsOneWidget);
      expect(find.text('yuzono'), findsOneWidget);
      expect(find.text('Contains 18+'), findsNWidgets(2));
      await tester.tap(find.text('yuzono'));
      expect(tapped?.url,
          'https://raw.githubusercontent.com/yuzono/anime-repo/repo');
    });

    testWidgets('already-added tile is labelled Added and inert',
        (tester) async {
      var taps = 0;
      await tester.pumpWidget(wrap(SuggestedRepoSection(
        repos: suggestedReposFor(SuggestedRepoFormat.aniyomi),
        addedUrls: const [
          'https://cdn.jsdelivr.net/gh/yuzono/anime-repo@repo/index.min.json',
        ],
        onAdd: (_) => taps++,
      )));
      expect(find.text('Added'), findsOneWidget);
      await tester.tap(find.text('yuzono'));
      expect(taps, 0);
    });

    testWidgets('LNReader tile states 18+ is unmarked', (tester) async {
      await tester.pumpWidget(wrap(SuggestedRepoSection(
        repos: suggestedReposFor(SuggestedRepoFormat.lnreader),
        addedUrls: const [],
        onAdd: (_) {},
      )));
      expect(find.textContaining('18+ not marked'), findsOneWidget);
    });
  });

  group('NSFW toggle defaults', () {
    late Directory tempDir;
    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('suggested_prefs_');
      Hive.init(tempDir.path);
      await PlaybackPrefs.init();
    });
    tearDown(() async {
      await Hive.deleteFromDisk();
      await tempDir.delete(recursive: true);
    });

    test('fresh prefs filter NSFW by default', () {
      final prefs = PlaybackPrefs();
      expect(prefs.nsfwSources, isFalse);
      expect(prefs.showNsfwAniyomi, isFalse);
    });

    test('explicitly stored values are honoured', () async {
      final prefs = PlaybackPrefs();
      await prefs.setNsfwSources(true);
      await prefs.setShowNsfwAniyomi(true);
      expect(prefs.nsfwSources, isTrue);
      expect(prefs.showNsfwAniyomi, isTrue);
      await prefs.setNsfwSources(false);
      expect(prefs.nsfwSources, isFalse);
    });
  });

  group('sweep', () {
    test('suggested URLs live only in the data file under lib/', () {
      final urls = kSuggestedRepos.map((r) => r.url).toList();
      final offenders = <String>[];
      for (final entity in Directory('lib').listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        if (entity.path.endsWith('suggested_repos.dart')) continue;
        // Owner-ordered default repository: the seed file is the
        // single definition; the catalogue imports it.
        if (entity.path.endsWith('default_repo_seed.dart')) continue;
        final text = entity.readAsStringSync();
        for (final url in urls) {
          if (text.contains(url)) offenders.add('${entity.path}: $url');
        }
        for (final forbidden in ['m2k3a', 'gato404', 'cursed-manga-repo']) {
          if (text.contains(forbidden)) {
            offenders.add('${entity.path}: $forbidden');
          }
        }
      }
      expect(offenders, isEmpty);
    });

    test('new ARB keys exist in all 12 languages', () {
      const keys = [
        'suggestedRepositories',
        'suggestedRepoAlreadyAdded',
        'suggestedRepoContainsNsfw',
        'suggestedRepoNsfwUnmarked',
        'suggestedKindStreaming',
        'suggestedKindManga',
        'suggestedKindNovel',
        'suggestedGroupIndonesia',
        'suggestedGroupArabic',
        'suggestedGroupFrench',
        'suggestedGroupItalian',
        'suggestedGroupGerman',
        'suggestedGroupUkrainian',
        'suggestedGroupTurkish',
        'suggestedGroupPortuguese',
        'suggestedGroupSpanish',
        'suggestedGroupHindi',
        'suggestedGroupBengali',
        'suggestedGroupNordic',
        'suggestedGroupGeneral',
        'suggestedGroupSpecial',
        'suggestedAddons',
        'suggestedStremioFunctionCatalog',
        'suggestedStremioFunctionStream',
        'suggestedStremioFunctionSubtitles',
        'suggestedStremioFunctionMeta',
        'suggestedStremioConfigurable',
        'suggestedStremioFreemium',
        'suggestedStremioPrivacyNote',
        // Ronde 48: Vietnamese group + availability check/badges.
        'suggestedGroupVietnamese',
        'suggestedRepoCheckAvailability',
        'suggestedRepoChecking',
        'suggestedRepoAvailable',
        'suggestedRepoUnavailable',
        'suggestedRepoAvailabilityUnknown',
      ];
      for (final lang in [
        'ar', 'de', 'en', 'es', 'fr', 'id',
        'it', 'ja', 'pt', 'tr', 'zh', 'zh_TW',
      ]) {
        final text = File('lib/l10n/app_$lang.arb').readAsStringSync();
        for (final key in keys) {
          expect(text, contains('"$key"'), reason: '$lang/$key');
        }
      }
      final untranslated = File('lib/l10n/untranslated.txt').readAsStringSync();
      for (final key in keys) {
        expect(untranslated, isNot(contains(key)), reason: key);
      }
    });
  });

  group('catalogue NSFW filter', () {
    late Directory tempDir;
    late PlaybackPrefs prefs;

    AniyomiRepoEntry entry(String name, {required bool nsfw}) =>
        AniyomiRepoEntry(
          name: name,
          pkg: 'pkg.${name.toLowerCase()}',
          apk: '$name.apk',
          lang: 'en',
          version: '1.0',
          code: 1,
          nsfw: nsfw,
          sources: const [],
          repoBaseUrl: const RepoUrl('https://repo.example.com'),
        );

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('catalog_filter_');
      Hive.init(tempDir.path);
      await PlaybackPrefs.init();
      prefs = PlaybackPrefs();
      await sl.reset();
      sl.registerSingleton<PlaybackPrefs>(prefs);
      // Hermetic: catalogue rows render SourceIconTile, whose image cache
      // (flutter_cache_manager) asks path_provider for a temp/support
      // directory. Unmocked, that MissingPluginException lands inside the
      // test window under full-suite load (flaky red) even though the
      // targeted file passes. Mock it to the real temp dir, the pattern
      // from backup_screen_test.dart.
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (call) async => tempDir.path,
          );
    });
    tearDown(() async {
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            null,
          );
      await sl.reset();
      await Hive.deleteFromDisk();
      await tempDir.delete(recursive: true);
    });

    Future<void> pumpAniyomi(WidgetTester tester, {String query = ''}) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: AniyomiRepoTab(
            repoUrls: const [RepoUrl('https://repo.example.com')],
            onRemoveRepo: (_) {},
            query: query,
            fetchIndexFn: (_) async => [
              entry('SafeAni', nsfw: false),
              entry('AdultAni', nsfw: true),
            ],
            installedPkgsFn: (_) => false,
          ),
        ),
      ));
      await tester.pump();
      await tester.pump();
      await tester.pump();
    }

    testWidgets('aniyomi catalogue hides NSFW until its own toggle is on',
        (tester) async {
      // General toggle on, Aniyomi toggle off: still hidden — Aniyomi
      // reads showNsfwAniyomi, not nsfwSources.
      await tester.runAsync(() => prefs.setNsfwSources(true));
      await pumpAniyomi(tester);
      expect(find.text('SafeAni'), findsOneWidget);
      expect(find.text('AdultAni'), findsNothing);

      await tester.runAsync(() => prefs.setShowNsfwAniyomi(true));
      await pumpAniyomi(tester);
      expect(find.text('AdultAni'), findsOneWidget);
    });

    testWidgets('search does not resurrect NSFW catalogue entries',
        (tester) async {
      await pumpAniyomi(tester, query: 'AdultAni');
      expect(find.text('AdultAni'), findsNothing);
    });

    testWidgets('mihon catalogue hides NSFW until nsfwSources is on',
        (tester) async {
      Future<void> pumpMihon() async {
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: MihonRepoTab(
              repoUrls: const [RepoUrl('https://repo.example.com')],
              onRemoveRepo: (_) {},
              fetchIndexFn: (_) async => [
                entry('SafeManga', nsfw: false),
                entry('AdultManga', nsfw: true),
              ],
              installedPkgsFn: (_) => false,
            ),
          ),
        ));
        await tester.pump();
        await tester.pump();
        await tester.pump();
      }

      // Aniyomi toggle on, general toggle off: Mihon still hidden.
      await tester.runAsync(() => prefs.setShowNsfwAniyomi(true));
      await pumpMihon();
      expect(find.text('SafeManga'), findsOneWidget);
      expect(find.text('AdultManga'), findsNothing);

      await tester.runAsync(() => prefs.setNsfwSources(true));
      await pumpMihon();
      expect(find.text('AdultManga'), findsOneWidget);
    });
  });

  // Review ronde 45 MEDIUM-2: a repo another profile added in a variant
  // spelling (mirror CDN / index filename) still offers Add on the
  // suggestion tile — correctly — but the add path used to recognise only
  // the exact string, so tapping stored a SECOND entry for the same
  // catalogue and claimed the new spelling. The add path must claim the
  // stored spelling instead: one stored entry, visible to this profile.
  group('variant spelling owned by another profile', () {
    late Directory tempDir;
    var active = kDefaultProfileId;
    late ProfileSources owners;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('variant_claim_');
      Hive.init(tempDir.path);
      await Hive.openBox<dynamic>(ProfileSources.boxName);
      active = kDefaultProfileId;
      owners = ProfileSources(activeProfileId: () => active);
    });
    tearDown(() async {
      await Hive.deleteFromDisk();
      await tempDir.delete(recursive: true);
    });

    /// Switch to a second profile with its own list: anything stored with
    /// no owner record belongs to the default profile, not to it.
    Future<void> asSecondProfile() async {
      await owners.setUsesPrimary(ProfileId('p2'), false);
      active = ProfileId('p2');
    }

    Future<void> boxCase({
      required String boxName,
      required SuggestedRepoFormat format,
      required String namespace,
      required String variant,
      required String canonical,
    }) async {
      final box = await Hive.openBox<String>(boxName);
      await box.add(variant); // added by the default profile, variant form
      await asSecondProfile();
      expect(owners.ownedOf(namespace, box.values), isEmpty);
      // The suggestion tap hands the canonical URL to the same add path
      // the screen runs.
      await claimOrAddEquivalentRepoUrl(
        format: format,
        url: canonical,
        box: box,
        owners: owners,
        namespace: namespace,
      );
      expect(box.values.toList(), [variant],
          reason: 'no second stored entry for the same repo');
      expect(owners.ownedOf(namespace, box.values), [variant],
          reason: 'the stored spelling is now visible to this profile');
    }

    test('aniyomi mirror variant is claimed, not duplicated', () async {
      await boxCase(
        boxName: kAniyomiReposBoxName,
        format: SuggestedRepoFormat.aniyomi,
        namespace: ProfileSources.nsAniRepo,
        variant:
            'https://cdn.jsdelivr.net/gh/yuzono/anime-repo@repo/index.min.json',
        canonical: 'https://raw.githubusercontent.com/yuzono/anime-repo/repo',
      );
    });

    test('mihon index-filename variant is claimed, not duplicated',
        () async {
      await boxCase(
        boxName: kMihonReposBoxName,
        format: SuggestedRepoFormat.mihon,
        namespace: ProfileSources.nsMihonRepo,
        variant:
            'https://raw.githubusercontent.com/keiyoushi/extensions/repo/index.pb',
        canonical:
            'https://raw.githubusercontent.com/keiyoushi/extensions/repo',
      );
    });

    test('lnreader mirror variant is claimed, not duplicated', () async {
      await boxCase(
        boxName: kLnReaderReposBoxName,
        format: SuggestedRepoFormat.lnreader,
        namespace: ProfileSources.nsLnrRepo,
        variant: 'https://cdn.jsdelivr.net/gh/LNReader/lnreader-plugins'
            '@plugins/v3.0.0/.dist/plugins.min.json',
        canonical: 'https://raw.githubusercontent.com/LNReader/'
            'lnreader-plugins/plugins/v3.0.0/.dist/plugins.min.json',
      );
    });

    test('mangayomi github-raw variant is claimed, not duplicated',
        () async {
      const variant = 'https://github.com/Swakshan/'
          'mangayomi-swak-extensions/raw/refs/heads/main/anime_index.json';
      const canonical = 'https://raw.githubusercontent.com/Swakshan/'
          'mangayomi-swak-extensions/refs/heads/main/anime_index.json';
      final service = _FakeMangayomiService()..repos.add(Uri.parse(variant));
      final manager = MangayomiManager(service, profiles: owners);
      await manager.init();
      await asSecondProfile();
      expect(manager.repositories, isEmpty);
      await manager.addRepository(Uri.parse(canonical));
      expect(service.repos, [Uri.parse(variant)],
          reason: 'no second registered repository');
      expect(service.addCalls, [Uri.parse(variant)],
          reason: 'catalogue refreshed from the stored entry');
      expect(manager.repositories, [Uri.parse(variant)],
          reason: 'visible to this profile under the stored spelling');
    });

    test('native mirror variant is claimed, not duplicated', () async {
      const variant =
          'https://cdn.jsdelivr.net/gh/example/hutatsu-providers@main/index.json';
      const canonical = 'https://raw.githubusercontent.com/example/'
          'hutatsu-providers/main/index.json';
      await ProviderReposRegistry.init();
      final adapter = _FakeManifestAdapter();
      final registry = ProviderReposRegistry(
        dio: Dio()..httpClientAdapter = adapter,
        profiles: owners,
      );
      // Default profile added it via the mirror spelling.
      await registry.fetchAndCache(WebUrl(variant));
      await asSecondProfile();
      expect(registry.getAll(), isEmpty);
      final repo = await registry.fetchAndCache(WebUrl(canonical));
      expect(repo.url, variant);
      expect(registry.getAllRaw().map((r) => r.url), [variant],
          reason: 'no second cached entry for the same manifest');
      expect(registry.getAll().map((r) => r.url), [variant],
          reason: 'visible to this profile under the stored spelling');
      expect(adapter.requests.last.host, 'cdn.jsdelivr.net',
          reason: 'refreshed from the stored entry');
    });
  });
}
