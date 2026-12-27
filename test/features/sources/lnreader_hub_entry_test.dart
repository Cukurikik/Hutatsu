// Task 3: LNReader (novel sources) gets a hub row alongside Mihon, mirroring
// `mihon_hub_entry_test.dart`. Unlike Mihon (Platform.isAndroid-gated),
// LNReader is a JS provider available on every platform, so its row is
// gated on `sl.isRegistered<LnReaderManager>()` instead — a test that never
// registers LnReaderManager (e.g. manga_novel_hub_entry_test.dart) must keep
// working unchanged.
//
// Uses the same in-memory fake LnReaderExtensionService as
// lnreader_sources_screen_test.dart — a real Hive box does file I/O that
// never resolves under the widget-test zone.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/lnreader/lnreader_extension_service.dart';
import 'package:hutatsu/core/lnreader/lnreader_manager.dart';
import 'package:hutatsu/core/lnreader/novel_lang_prefs.dart';
import 'package:hutatsu/core/mihon/mihon_manager.dart';
import 'package:hutatsu/core/provider/cloudstream_provider.dart';
import 'package:hutatsu/core/provider/provider_manager.dart';
import 'package:hutatsu/core/provider/provider_registry.dart';
import 'package:hutatsu/core/provider/provider_repo_registry.dart';
import 'package:hutatsu/core/state/active_source_cubit.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/features/sources/lnreader_sources_screen.dart';
import 'package:hutatsu/features/sources/providers_hub_screen.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// ---------------------------------------------------------------------------
// Fakes — same shape as mihon_hub_entry_test.dart's (private to that file,
// re-declared here rather than shared).
// ---------------------------------------------------------------------------

class _FakeProviderRegistry implements ProviderRegistry {
  _FakeProviderRegistry(this._entries);
  final List<ProviderRegistryEntry> _entries;

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  List<ProviderRegistryEntry> getAll() => _entries;

  @override
  ProviderRegistryEntry? entryFor(SourceId sourceId) {
    for (final e in _entries) {
      if (e.name == sourceId) return e;
    }
    return null;
  }

  @override
  Set<SourceId> nsfwSourceIds() => const {};

  @override
  String? typeOf(SourceId sourceId) => null;

  @override
  Stream<BoxEvent> watch() => const Stream<BoxEvent>.empty();
}

class _FakeReposRegistry implements ProviderReposRegistry {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  List<ProviderRepo> getAll() => const [];

  @override
  Stream<BoxEvent> watch() => const Stream<BoxEvent>.empty();
}

/// In-memory fake, same as lnreader_sources_screen_test.dart's — no real
/// Hive box, no network.
class _FakeLnrService extends LnReaderExtensionService {
  _FakeLnrService() : super(httpGet: (_) async => '');
  final Map<String, LnReaderPluginMeta> _installed = {};

  void seed(LnReaderPluginMeta meta) => _installed[meta.id] = meta;

  @override
  Future<List<LnReaderPluginMeta>> fetchIndex(ApiUrl indexUrl, {bool force = false}) async => const [];
  @override
  Future<void> install(LnReaderPluginMeta meta) async => _installed[meta.id] = meta;
  @override
  List<LnReaderPluginMeta> installed() => _installed.values.toList();
  @override
  Future<void> uninstall(EntityId id) async => _installed.remove(id);
  @override
  String? jsFor(EntityId id) => _installed.containsKey(id) ? '/*js*/' : null;
}

const _pluginA = LnReaderPluginMeta(
  id: EntityId('plugin-a'),
  name: 'Plugin A',
  site: 'https://a.test/',
  lang: 'en',
  version: '1.0.0',
  url: WebUrl('https://cdn.test/a.js'),
  iconUrl: ImageUrl('https://cdn.test/a.png'),
);

void main() {
  final sl = GetIt.instance;
  late _FakeLnrService lnrService;
  late Directory tempDir;

  // The pushed LnReaderSourcesScreen opens the (real) `lnreader_repos` box on
  // mount — same reasoning as `lnreader_sources_screen_test.dart`'s header
  // note: it's plain key-value I/O, nothing network-shaped.
  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('lnreader_hub_entry_test_');
    Hive.init(tempDir.path);
    await Hive.openBox<String>(kLnReaderReposBoxName);
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  setUp(() {
    Hive.box<String>(kLnReaderReposBoxName).clear();
    final entries = [
      ProviderRegistryEntry(
        name: 'anime1',
        url: WebUrl('bundled://anime1'),
        displayName: 'Anime One',
      ),
      ProviderRegistryEntry(
        name: 'anime2',
        url: WebUrl('bundled://anime2'),
        displayName: 'Anime Two',
      ),
    ];
    lnrService = _FakeLnrService();
    sl
      ..registerSingleton<AppMode>(const AppMode(isTv: false))
      ..registerSingleton<ProviderRegistry>(_FakeProviderRegistry(entries))
      ..registerSingleton<ProviderReposRegistry>(_FakeReposRegistry())
      ..registerSingleton<CloudStreamManager>(CloudStreamManager())
      ..registerSingleton<AniyomiManager>(AniyomiManager())
      ..registerSingleton<MihonManager>(MihonManager())
      ..registerSingleton<LnReaderExtensionService>(lnrService)
      ..registerSingleton<LnReaderManager>(
        LnReaderManager(
          service: lnrService,
          fetch: (url, init) async => throw StateError(
            'fetch should not be called — the hub never touches the runtime',
          ),
        ),
      )
      ..registerSingleton<ActiveSourceCubit>(ActiveSourceCubit(fallback: ''))
      // The LNReader screen reads this on mount; its box guard means no Hive
      // is needed here (unconfigured → the screen uses its default languages).
      ..registerSingleton<NovelLangPrefs>(NovelLangPrefs());
  });

  tearDown(() async {
    await sl.reset();
  });

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(onGenerateRoute: AppRoutes.onGenerateRoute, home: ProvidersHubScreen()));
    await tester.pumpAndSettle();
  }

  // Seksi index plugin resmi mendorong MANGA & NOVEL ke
  // bawah fold; scroll sampai baris LNReader terlihat.
  Future<void> scrollToLnReader(WidgetTester tester) async {
    await tester.scrollUntilVisible(
      find.text('LNReader'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  testWidgets('LNReader row shows up under MANGA & NOVEL with its source count',
      (tester) async {
    lnrService.seed(_pluginA);
    await pump(tester);
    await scrollToLnReader(tester);

    expect(find.text('MANGA & NOVEL'), findsOneWidget);
    expect(find.text('LNReader'), findsOneWidget);
    expect(find.text('Sumber novel'), findsOneWidget);
    expect(find.text('1 sumber'), findsOneWidget);
  });

  testWidgets('tapping the LNReader row pushes LnReaderSourcesScreen',
      (tester) async {
    await pump(tester);
    await scrollToLnReader(tester);

    await tester.ensureVisible(find.text('LNReader'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('LNReader'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(LnReaderSourcesScreen), findsOneWidget);
  });

  testWidgets(
    'LNReader row is absent when LnReaderManager is not registered — the '
    'guard existing minimal-GetIt tests rely on',
    (tester) async {
      await sl.unregister<LnReaderManager>();
      await sl.unregister<LnReaderExtensionService>();
      await pump(tester);

      expect(find.text('MANGA & NOVEL'), findsNothing);
      expect(find.text('LNReader'), findsNothing);
    },
  );

  testWidgets(
    'an lnr: active id badges the LNReader row ACTIVE and does not badge the '
    'Hutatsu row',
    (tester) async {
      lnrService.seed(_pluginA);
      await sl.unregister<ActiveSourceCubit>();
      sl.registerSingleton<ActiveSourceCubit>(
        ActiveSourceCubit(fallback: 'lnr:plugin-a'),
      );
      await pump(tester);
      await scrollToLnReader(tester);

      expect(find.text('AKTIF'), findsOneWidget);
    },
  );

  testWidgets(
    'a registered LNReader source is included in the header total',
    (tester) async {
      lnrService.seed(_pluginA);
      await pump(tester);

      // 2 Hutatsu entries + 1 LNReader source.
      expect(find.text('3 sumber siap dipakai'), findsOneWidget);
    },
  );
}
