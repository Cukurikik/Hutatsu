import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/dexgate/dex_trust.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/profiles/profile_sources.dart';
import 'package:hutatsu/core/provider/cloudstream_provider.dart';
import 'package:hutatsu/core/state/active_source_cubit.dart';
import 'package:hutatsu/core/tv/tv_list_focusable.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/sources/cloudstream_sources_screen.dart';
import 'package:hutatsu/features/sources/suggested_repo_section.dart';
import 'package:hutatsu/features/sources/suggested_repos.dart';

// Ronde 46: CloudStream one-tap suggestions grouped by language/region.
// 45 of the owner's 47 unique documented repo URLs verified live
// (repo.json {pluginLists} + a parseable plugin list, index files
// only); eclipsia (403) and the Vietnamese repo (unreadable
// plugins.json) were held back then and joined in ronde 48 after
// re-verification proved both healthy. A tap goes through the exact
// manual add-repo path; nothing is fetched before it.
void main() {
  final cs = suggestedReposFor(SuggestedRepoFormat.cloudstream);

  group('cloudstream suggestion data', () {
    test('47 entries, group counts locked, names unique', () {
      expect(cs, hasLength(47));
      int count(SuggestedRepoGroup g) => cs.where((r) => r.group == g).length;
      expect(count(SuggestedRepoGroup.indonesia), 6);
      expect(count(SuggestedRepoGroup.arabic), 3);
      expect(count(SuggestedRepoGroup.french), 5);
      expect(count(SuggestedRepoGroup.italian), 3);
      expect(count(SuggestedRepoGroup.german), 1);
      expect(count(SuggestedRepoGroup.ukrainian), 1);
      expect(count(SuggestedRepoGroup.turkish), 1);
      expect(count(SuggestedRepoGroup.portuguese), 2);
      expect(count(SuggestedRepoGroup.spanish), 1);
      expect(count(SuggestedRepoGroup.hindi), 4);
      expect(count(SuggestedRepoGroup.bengali), 2);
      expect(count(SuggestedRepoGroup.nordic), 1);
      expect(count(SuggestedRepoGroup.vietnamese), 1);
      expect(count(SuggestedRepoGroup.general), 12);
      expect(count(SuggestedRepoGroup.special), 4);
      // Indonesia first, special last; every entry grouped exactly once.
      expect(cs.first.group, SuggestedRepoGroup.indonesia);
      expect(cs.last.group, SuggestedRepoGroup.special);
      expect(cs.every((r) => r.group != null), isTrue);
      expect(cs.map((r) => r.name).toSet(), hasLength(47),
          reason: 'the two AnimeX repos are distinguished by owner');
    });

    test('no clean claim; mixed only where NSFW plugins were fetched', () {
      expect(cs.where((r) => r.nsfw == SuggestedRepoNsfw.clean), isEmpty);
      expect(
        cs.where((r) => r.nsfw == SuggestedRepoNsfw.mixed).map((r) => r.name),
        [
          'Indostream Repo',
          'AnimeX (HatsuneMikuUwU)',
          'nonton-indo',
          'CakesTwix Providers Repository',
          "Redowan's BDIX repository",
          'Cinephile',
        ],
      );
    });

    test('documented duplicate and re-verified repos appear once', () {
      final urls = cs.map((r) => r.url).toList();
      expect(
        urls.where((u) => u.contains('redblacker8/storm-ext')),
        hasLength(1),
      );
      // Ronde 48 re-verification: both held-back repos proved
      // healthy (200 + parseable plugin list) and joined exactly
      // once, unverified like every CloudStream entry.
      expect(urls.where((u) => u.contains('eclipsia')), hasLength(1));
      expect(urls.where((u) => u.contains('vietnamese')), hasLength(1));
      for (final name in ['Eclipsia', 'Vietnamese Extension']) {
        final repo = cs.firstWhere((r) => r.name == name);
        expect(repo.nsfw, SuggestedRepoNsfw.unverified, reason: name);
      }
      expect(
        cs.firstWhere((r) => r.name == 'Vietnamese Extension').group,
        SuggestedRepoGroup.vietnamese,
      );
      expect(
        cs.firstWhere((r) => r.name == 'Eclipsia').group,
        SuggestedRepoGroup.general,
      );
      // Non-GitHub hosts from the documentation are kept as documented.
      expect(urls.where((u) => u.contains('git.disroot.org')), hasLength(1));
      expect(urls.where((u) => u.contains('codeberg.org')), hasLength(1));
    });
  });

  group('cloudstream equivalence', () {
    final cloudx = cs.firstWhere((r) => r.name == 'CloudX');
    final storm = cs.firstWhere((r) => r.name.startsWith('Storm-ext'));
    final cakes = cs.firstWhere((r) => r.name.startsWith('CakesTwix'));

    test('refs/heads and short branch spellings match both ways', () {
      expect(
        isSuggestedRepoAdded(cloudx, [
          'https://raw.githubusercontent.com/Asm0d3usX/CloudX'
              '/refs/heads/builds/repo.json',
        ]),
        isTrue,
      );
      expect(
        isSuggestedRepoAdded(storm, [
          'https://raw.githubusercontent.com/redblacker8/storm-ext'
              '/builds/repo.json',
        ]),
        isTrue,
      );
    });

    test('mirror, github-raw, wrapper, http, case, slash, query match', () {
      for (final variant in [
        'https://cdn.jsdelivr.net/gh/Asm0d3usX/CloudX@builds/repo.json',
        'https://gcore.jsdelivr.net/gh/Asm0d3usX/CloudX@builds/repo.json',
        'https://github.com/Asm0d3usX/CloudX/raw/builds/repo.json',
        'cloudstreamrepo://raw.githubusercontent.com/Asm0d3usX/CloudX'
            '/builds/repo.json',
        'https://cs.repo/?raw.githubusercontent.com/Asm0d3usX/CloudX'
            '/builds/repo.json',
        'http://raw.githubusercontent.com/asm0d3usx/cloudx/builds/repo.json',
        'https://raw.githubusercontent.com/Asm0d3usX/CloudX/builds/repo.json/',
        'https://raw.githubusercontent.com/Asm0d3usX/CloudX/builds/repo.json'
            '?v=2',
      ]) {
        expect(isSuggestedRepoAdded(cloudx, [variant]), isTrue,
            reason: variant);
      }
    });

    test('proven CakesTwix Codeberg mirror matches the GitHub spelling', () {
      expect(
        isSuggestedRepoAdded(cakes, [
          'https://codeberg.org/CakesTwix/cloudstream-extensions-uk'
              '/raw/branch/master/repo.json',
        ]),
        isTrue,
      );
    });

    test('a different repo does not match', () {
      final animex = cs.firstWhere((r) => r.name == 'AnimeX (Asm0d3usX)');
      final animexOther =
          cs.firstWhere((r) => r.name == 'AnimeX (HatsuneMikuUwU)');
      expect(isSuggestedRepoAdded(cloudx, [animex.url]), isFalse,
          reason: 'same owner, different repo');
      expect(isSuggestedRepoAdded(animex, [animexOther.url]), isFalse,
          reason: 'same repo name, different owner');
    });
  });

  group('suggested section widget (cloudstream)', () {
    testWidgets('group headers render and a mixed tile badges 18+',
        (tester) async {
      SuggestedRepo? tapped;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SuggestedRepoSection(
              repos: cs.take(8).toList(),
              addedUrls: const [],
              onAdd: (repo) => tapped = repo,
            ),
          ),
        ),
      ));
      expect(find.text('Indonesian'), findsWidgets);
      expect(find.text('Arabic'), findsWidgets);
      expect(find.text('Contains 18+'), findsNWidgets(3));
      await tester.tap(find.text('CloudX'));
      expect(tapped?.name, 'CloudX');
    });

    testWidgets('TV Added tile is not a dead D-pad focus stop',
        (tester) async {
      var taps = 0;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SuggestedRepoSection(
              repos: cs.take(3).toList(),
              addedUrls: [
                'https://raw.githubusercontent.com/Asm0d3usX/CloudX'
                    '/refs/heads/builds/repo.json',
              ],
              isTv: true,
              onAdd: (_) => taps++,
            ),
          ),
        ),
      ));
      expect(find.text('Added'), findsOneWidget);
      // The two not-yet-added tiles plus the ronde-48 availability
      // check button are the focusable rows; Added is not a stop.
      expect(find.byType(TvListFocusable), findsNWidgets(3));
      await tester.tap(find.text('CloudX'));
      expect(taps, 0);
    });
  });

  group('manager add path equivalence', () {
    late Directory tempDir;
    var active = kDefaultProfileId;
    late ProfileSources owners;
    late CloudStreamManager manager;
    final channelCalls = <String>[];

    const canonical =
        'https://raw.githubusercontent.com/Asm0d3usX/CloudX/builds/repo.json';
    const variant = 'https://raw.githubusercontent.com/Asm0d3usX/CloudX'
        '/refs/heads/builds/repo.json';

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('cs_suggested_');
      Hive.init(tempDir.path);
      await Hive.openBox<dynamic>(ProfileSources.boxName);
      await CloudStreamManager.init();
      active = kDefaultProfileId;
      owners = ProfileSources(activeProfileId: () => active);
      manager = CloudStreamManager(
        profiles: owners,
        platform: const PlatformInfo.android(),
      );
      channelCalls.clear();
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('zangetsu/cloudstream'),
        (call) async {
          channelCalls.add('${call.method}:${(call.arguments as Map)['url']}');
          return <String, dynamic>{
            'name': 'CloudX',
            'url': (call.arguments as Map)['url'],
            'plugins': [
              {
                'internalName': 'SafePlugin',
                'name': 'SafePlugin',
                'url': 'https://example.com/SafePlugin.cs3',
                'version': 1,
                'language': 'id',
                'tvTypes': ['Movie'],
              },
            ],
          };
        },
      );
    });

    tearDown(() async {
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
          .setMockMethodCallHandler(
              const MethodChannel('zangetsu/cloudstream'), null);
      await Hive.deleteFromDisk();
      await tempDir.delete(recursive: true);
    });

    Future<void> asSecondProfile() async {
      await owners.setUsesPrimary(ProfileId('p2'), false);
      active = ProfileId('p2');
    }

    test('variant owned by another profile is claimed, not duplicated',
        () async {
      await manager.addRepo(const WebUrl(variant));
      expect(channelCalls, hasLength(1));
      await asSecondProfile();
      expect(manager.repoGroups, isEmpty,
          reason: 'not visible to this profile yet — tile offers Add');
      final count = await manager.addRepo(const WebUrl(canonical));
      expect(count, 1);
      expect(channelCalls, hasLength(1),
          reason: 'no second fetch for the same repository');
      expect(manager.repoGroupsAll.map((g) => g.url), [variant],
          reason: 'one stored entry, under the stored spelling');
      expect(manager.repoGroups.map((g) => g.url), [variant],
          reason: 'visible to this profile after the claim');
      expect(manager.hasRepo(const WebUrl(canonical)), isTrue);
    });

    test('mega-repo entry is claimed on tap without a second entry',
        () async {
      await manager.addRepo(const WebUrl(variant), claim: false);
      await asSecondProfile();
      expect(manager.repoGroups, isEmpty);
      await manager.addRepo(const WebUrl(canonical));
      expect(channelCalls, hasLength(1));
      expect(manager.repoGroupsAll, hasLength(1));
      expect(manager.repoGroups.map((g) => g.url), [variant]);
      // A later mega-repo re-add of either spelling stays one entry.
      await manager.addRepo(const WebUrl(canonical), claim: false);
      expect(manager.repoGroupsAll, hasLength(1));
    });

    test('locked profile tap is refused before any fetch', () async {
      active = ProfileId('p3'); // uses the primary list: locked
      await expectLater(
        manager.addRepo(const WebUrl(canonical)),
        throwsA(isA<SourcesLockedException>()),
      );
      expect(channelCalls, isEmpty);
      expect(manager.repoGroupsAll, isEmpty);
    });

    test('exact-spelling re-add still refetches and refreshes', () async {
      await manager.addRepo(const WebUrl(canonical));
      await manager.addRepo(const WebUrl(canonical));
      expect(channelCalls, hasLength(2));
      expect(manager.repoGroupsAll, hasLength(1));
    });
  });

  group('phone screen dialog + catalogue filter', () {
    late Directory tempDir;
    late PlaybackPrefs prefs;
    late _FakeManager manager;
    late ActiveSourceCubit activeCubit;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('cs_screen_');
      Hive.init(tempDir.path);
      await PlaybackPrefs.init();
      prefs = PlaybackPrefs();
      manager = _FakeManager();
      activeCubit = ActiveSourceCubit();
      await sl.reset();
      sl.registerSingleton<CloudStreamManager>(manager);
      sl.registerSingleton<AppMode>(const AppMode(isTv: false));
      sl.registerSingleton<PlaybackPrefs>(prefs);
      // Hermetic image cache (ronde-45 MEDIUM-1 pattern).
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (call) async => tempDir.path,
      );
    });

    tearDown(() async {
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
          .setMockMethodCallHandler(
              const MethodChannel('plugins.flutter.io/path_provider'), null);
      await activeCubit.close();
      await sl.reset();
      await Hive.deleteFromDisk();
      await tempDir.delete(recursive: true);
    });

    Future<void> pumpScreen(WidgetTester tester) async {
      await tester.pumpWidget(MaterialApp(
        home: BlocProvider.value(
          value: activeCubit,
          child: const CloudStreamSourcesScreen(),
        ),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('opening the dialog fetches nothing; tap adds via addRepo',
        (tester) async {
      await pumpScreen(tester);
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      // Manual field first, suggestions below it; nothing added yet.
      expect(find.byType(TextField), findsNWidgets(2),
          reason: 'search field behind the dialog plus the manual field');
      expect(find.text('SUGGESTED REPOSITORIES'), findsOneWidget);
      expect(find.text('CloudX'), findsOneWidget);
      expect(manager.addCalls, isEmpty);
      await tester.tap(find.text('CloudX'));
      await tester.pumpAndSettle();
      expect(manager.addCalls, [
        'https://raw.githubusercontent.com/Asm0d3usX/CloudX/builds/repo.json',
      ]);
      expect(manager.installCalls, isEmpty,
          reason: 'one tap adds the repo, it installs nothing');
    });

    testWidgets('already-added variant tile is Added and inert',
        (tester) async {
      manager.groups = [
        const CsRepoGroup(
          url: WebUrl('https://raw.githubusercontent.com/Asm0d3usX/CloudX'
              '/refs/heads/builds/repo.json'),
          name: 'CloudX',
          owner: 'Asm0d3usX',
          catalog: [],
          sources: [],
        ),
      ];
      await pumpScreen(tester);
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      expect(find.text('Added'), findsOneWidget);
      await tester.tap(find.text('CloudX'));
      await tester.pumpAndSettle();
      expect(manager.addCalls, isEmpty);
      expect(find.text('SUGGESTED REPOSITORIES'), findsOneWidget,
          reason: 'dialog stays open');
    });

    testWidgets('manual paste still works in the same dialog',
        (tester) async {
      await pumpScreen(tester);
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byType(TextField).last, 'https://example.com/repo.json');
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect(manager.addCalls, ['https://example.com/repo.json']);
    });

    testWidgets(
        'catalogue and installed NSFW plugins hide until nsfwSources on',
        (tester) async {
      manager.groups = [
        CsRepoGroup(
          url: const WebUrl('https://example.com/repo.json'),
          name: 'Example',
          owner: '',
          catalog: const [
            CsPluginMeta(
              internalName: 'SafePlugin',
              name: 'SafePlugin',
              url: WebUrl(''),
              version: 1,
              tvTypes: ['Movie'],
            ),
            CsPluginMeta(
              internalName: 'AdultPlugin',
              name: 'AdultPlugin',
              url: WebUrl(''),
              version: 1,
              tvTypes: ['NSFW'],
            ),
          ],
          sources: [
            CloudStreamProvider(
              name: 'SafeSource',
              lang: 'en',
              types: const ['Movie'],
              sourcePlugin: 'SafePlugin@1@tag',
            ),
            CloudStreamProvider(
              name: 'AdultSource',
              lang: 'en',
              types: const ['Movie'],
              sourcePlugin: 'AdultPlugin@1@tag',
            ),
          ],
        ),
      ];
      // Aniyomi toggle on, general toggle off: CloudStream reads the
      // general toggle, so adult entries stay hidden.
      await tester.runAsync(() => prefs.setShowNsfwAniyomi(true));
      await pumpScreen(tester);
      expect(find.text('SafeSource'), findsOneWidget);
      expect(find.text('AdultSource'), findsNothing);
      await tester.tap(find.text('Repositories'));
      await tester.pumpAndSettle();
      expect(find.text('SafePlugin'), findsOneWidget);
      expect(find.text('AdultPlugin'), findsNothing);
      // Search does not resurrect it.
      await tester.enterText(find.byType(TextField).first, 'dultPlug');
      await tester.pumpAndSettle();
      expect(find.text('AdultPlugin'), findsNothing);

      await tester.enterText(find.byType(TextField).first, '');
      await tester.pumpAndSettle();
      await tester.runAsync(() => prefs.setNsfwSources(true));
      await pumpScreen(tester);
      await tester.tap(find.text('Installed'));
      await tester.pumpAndSettle();
      expect(find.text('AdultSource'), findsOneWidget);
      await tester.tap(find.text('Repositories'));
      await tester.pumpAndSettle();
      expect(find.text('AdultPlugin'), findsOneWidget);
    });
  });
}

/// Screen-level fake: records addRepo calls, serves fixed groups.
class _FakeManager extends CloudStreamManager {
  List<CsRepoGroup> groups = [];
  final List<String> addCalls = [];
  final List<String> installCalls = [];

  @override
  List<CsRepoGroup> get repoGroups => groups;

  @override
  List<CloudStreamProvider> get all =>
      groups.expand((g) => g.sources).toList();

  @override
  Future<int> addRepo(WebUrl rawUrl, {bool claim = true}) async {
    addCalls.add(rawUrl);
    return 3;
  }

  @override
  Future<void> installPlugin(
    CsPluginMeta plugin, {
    RepoUrl repoUrl = const RepoUrl(''),
    DexTrustConfirm? confirm,
  }) async {
    installCalls.add(plugin.internalName);
  }
}
