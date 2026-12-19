// The dependency-injection contract: every GetIt registration lives in the
// injector module (lib/core/di/), with the lifetime it had before the
// centralization, and registrations can be reset/overridden for tests with
// the pattern the codebase already uses (`await sl.reset()` + re-register).
//
// The one registration site that used to live outside the injector module
// was `registerHutatsuMode` in lib/core/zmode/zmode_module.dart (9 Z Mode
// services). It now lives in lib/core/di/injector.dart, called from
// `initDependencies` at exactly the same point in the boot order, so the
// init order and lifetimes are unchanged.

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/metadata/streaming_providers.dart';
import 'package:hutatsu/core/playback/source_health_store.dart';
import 'package:hutatsu/core/repository/catalogue_repository.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/zmode/match_store.dart';
import 'package:hutatsu/core/zmode/metadata_provider_prefs.dart';
import 'package:hutatsu/core/zmode/metadata_repository.dart';
import 'package:hutatsu/core/zmode/playback_resolver.dart';
import 'package:hutatsu/core/zmode/source_matcher.dart';
import 'package:hutatsu/core/zmode/source_order_prefs.dart';
import 'package:hutatsu/core/zmode/zmode_source_prefs.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// A fake source repo: the same shape the zmode tests use (`implements` +
// `noSuchMethod`, real getters only where registration actually reads them).
class _Repo implements SourceRepository {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;

  @override
  List<({EntityId id, String name})> get pickableSources => loadedSources;

  @override
  List<({EntityId id, String name})> get loadedSources => const [
    (id: EntityId('allanime'), name: 'AllAnime'),
    (id: EntityId('mihon:1'), name: 'MangaDex'),
    (id: EntityId('lnr:2'), name: 'NovelUpdates'),
  ];
}

class _Health implements SourceHealthStore {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeMatchStore implements MatchStore {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

final _registerPattern = RegExp(
  r'\.(registerSingleton|registerLazySingleton|registerFactory|registerSingletonAsync)\s*<([^>]*)>',
);

/// The nine types `registerHutatsuMode` registers, in registration order.
const _zmodeTypes = [
  'MatchStore',
  'ZSourcePrefs',
  'SourceOrderPrefs',
  'SourceMatcher',
  'MetadataProviderPrefs',
  'StreamingProvidersService',
  'MetadataRepository',
  'CatalogueRepository',
  'PlaybackResolver',
];

/// The twelve registrations that are lazy in production (everything else is an
/// eager singleton; there are no factories — see the inventory test).
const _lazyTypes = {
  'TvPairingService',
  'MpvPlayerPool',
  'TrackerRelay',
  'CastProxyServer',
  // pub.dev Top10 #7: dart_cast adapter stays lazy so no discovery
  // provider exists until a gated cast surface asks.
  'DartCastAdapter',
  // Wiring Plugin Cast: planner dart_cast tetap lazy seperti adapter.
  'DartCastPluginPlanner',
  // pub.dev ronde 11: public catalog HTTP cache stays lazy so no
  // client or store exists until a gated catalog surface asks.
  'PublicHttpCache',
  // pub.dev app_badge_plus: launcher badge seam stays lazy so no
  // platform channel is touched until a gated surface syncs.
  'AppBadgeService',
  'HomeCubit',
  'StreamingProvidersService',
  // Ronde 59: Echo music player stays lazy so no media
  // engine starts until the music surface opens.
  'EchoPlayer',
  // LRCLIB wiring: lyrics source stays lazy so nothing
  // fetches until the full player asks for a track.
  'EchoLrclibLyricsSource',
};

({int total, int eager, int lazy, int factory, Set<String> lazyTypes})
countRegistrations(String source) {
  var total = 0;
  var eager = 0;
  var lazy = 0;
  var factory = 0;
  final lazyTypes = <String>{};
  for (final match in _registerPattern.allMatches(source)) {
    total++;
    switch (match.group(1)) {
      case 'registerLazySingleton':
        lazy++;
        lazyTypes.add(match.group(2)!);
      case 'registerFactory':
        factory++;
      default:
        eager++;
    }
  }
  return (
    total: total,
    eager: eager,
    lazy: lazy,
    factory: factory,
    lazyTypes: lazyTypes,
  );
}

String readDiModule() {
  final dir = Directory('lib/core/di');
  final sources = [
    for (final file in dir.listSync())
      if (file.path.endsWith('.dart')) File(file.path).readAsStringSync(),
  ];
  return sources.join('\n');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('registration inventory (source scan)', () {
    test('no GetIt registration lives outside lib/core/di', () {
      final outside = <String>[];
      for (final entity in Directory(
        'lib',
      ).listSync(recursive: true, followLinks: false)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        if (entity.path.startsWith('lib/core/di/')) continue;
        final source = entity.readAsStringSync();
        if (_registerPattern.hasMatch(source)) outside.add(entity.path);
      }
      expect(
        outside,
        isEmpty,
        reason:
            'All GetIt registrations must live in lib/core/di/; '
            'these files still register services: $outside',
      );
    });

    test('registration totals are pinned', () {
      final counts = countRegistrations(readDiModule());
      expect(counts.total, 140, reason: '125 in initDependencies (seam fetch + boot fetcher + holder fetch produksi Ekstensi Terkelola eager; LRCLIB wiring: EchoLrclibLyricsSource lazy; danmaku provider wiring: DanmakuProviderRegistry eager; wiring Plugin Cast: DartCastPluginPlanner lazy; (Detail sumber: LastSuccessfulSourceStore eager; ronde 68: SmartDownloadService eager; ronde 70: SmartCollectionStore eager; ronde 72: LocalLiveActivity eager; ronde 73: SpotlightIndexService eager; ronde 74: IosBackgroundTaskService eager; ronde 75: SavedLinksStore + ContinueWidgetService eager; ronde 76: EchoLibraryStore eager; Detail v2: PersonalTitleStore eager; Cloudflare C5: SyncEngine eager; Firebase F3: RemoteConfigService eager; Firebase F1: CrashlyticsService eager; Firebase F4: PushService eager; Detail release schedule: ReleaseSubscriptionStore eager; Echo lanjutan: EchoRateStore eager) + 9 Z Mode (ronde 59: EchoManager eager + EchoPlayer lazy)');
      expect(counts.eager, 128);
      expect(counts.lazy, 12);
      // No factory registration exists in the app today, so there is no
      // factory-lifetime behaviour to pin; if one is ever added, this
      // expectation must be updated together with a lifetime test for it.
      expect(counts.factory, 0);
    });

    test('lazy registrations are exactly the twelve deferred services', () {
      final counts = countRegistrations(readDiModule());
      expect(counts.lazyTypes, _lazyTypes);
    });

    test('the nine Z Mode services are registered in the injector module', () {
      final source = readDiModule();
      for (final type in _zmodeTypes) {
        expect(
          _registerPattern.allMatches(source).any((m) => m.group(2) == type),
          isTrue,
          reason: '$type must be registered in lib/core/di/',
        );
      }
      // And the one lazy Z Mode service kept its lazy lifetime.
      expect(
        source.contains('registerLazySingleton<StreamingProvidersService>'),
        isTrue,
      );
    });

    test(
      'registerHutatsuMode is defined in the injector module and runs once',
      () {
        final injector = File('lib/core/di/injector.dart').readAsStringSync();
        expect(
          'Future<void> registerHutatsuMode(GetIt sl) async {'
              .allMatches(injector)
              .length,
          1,
        );
        expect('await registerHutatsuMode(sl);'.allMatches(injector).length, 1);
        // No registration call of any kind is left in zmode_module.dart.
        final zmode = File(
          'lib/core/zmode/zmode_module.dart',
        ).readAsStringSync();
        expect(_registerPattern.hasMatch(zmode), isFalse);
      },
    );
  });

  group('registerHutatsuMode', () {
    late Directory dir;

    Future<void> seedPrerequisites() async {
      sl.registerSingleton<Dio>(Dio());
      sl.registerSingleton<SourceRepository>(_Repo());
      sl.registerSingleton<SourceHealthStore>(_Health());
    }

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('di_injector');
      Hive.init(dir.path);
      await seedPrerequisites();
    });

    tearDown(() async {
      await sl.reset();
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('registers all nine Z Mode services', () async {
      await registerHutatsuMode(sl);

      expect(sl.isRegistered<MatchStore>(), isTrue);
      expect(sl.isRegistered<ZSourcePrefs>(), isTrue);
      expect(sl.isRegistered<SourceOrderPrefs>(), isTrue);
      expect(sl.isRegistered<SourceMatcher>(), isTrue);
      expect(sl.isRegistered<MetadataProviderPrefs>(), isTrue);
      expect(sl.isRegistered<StreamingProvidersService>(), isTrue);
      expect(sl.isRegistered<MetadataRepository>(), isTrue);
      expect(sl.isRegistered<CatalogueRepository>(), isTrue);
      expect(sl.isRegistered<PlaybackResolver>(), isTrue);

      // Every one resolves to a real instance, including the lazy one.
      expect(sl<MatchStore>(), isA<MatchStore>());
      expect(sl<ZSourcePrefs>(), isA<ZSourcePrefs>());
      expect(sl<SourceOrderPrefs>(), isA<SourceOrderPrefs>());
      expect(sl<SourceMatcher>(), isA<SourceMatcher>());
      expect(sl<MetadataProviderPrefs>(), isA<MetadataProviderPrefs>());
      expect(sl<StreamingProvidersService>(), isA<StreamingProvidersService>());
      expect(sl<MetadataRepository>(), isA<MetadataRepository>());
      expect(sl<CatalogueRepository>(), isA<CatalogueRepository>());
      expect(sl<PlaybackResolver>(), isA<PlaybackResolver>());
    });

    test('singletons return the same instance', () async {
      await registerHutatsuMode(sl);

      expect(identical(sl<MatchStore>(), sl<MatchStore>()), isTrue);
      expect(identical(sl<ZSourcePrefs>(), sl<ZSourcePrefs>()), isTrue);
      expect(identical(sl<SourceOrderPrefs>(), sl<SourceOrderPrefs>()), isTrue);
      expect(identical(sl<SourceMatcher>(), sl<SourceMatcher>()), isTrue);
      expect(
        identical(sl<MetadataProviderPrefs>(), sl<MetadataProviderPrefs>()),
        isTrue,
      );
      expect(
        identical(sl<MetadataRepository>(), sl<MetadataRepository>()),
        isTrue,
      );
      expect(
        identical(sl<CatalogueRepository>(), sl<CatalogueRepository>()),
        isTrue,
      );
      expect(identical(sl<PlaybackResolver>(), sl<PlaybackResolver>()), isTrue);
      // The lazy singleton is a singleton too once resolved.
      expect(
        identical(
          sl<StreamingProvidersService>(),
          sl<StreamingProvidersService>(),
        ),
        isTrue,
      );
    });

    test(
      'reset clears the graph and a second run restores fresh instances',
      () async {
        await registerHutatsuMode(sl);
        final firstStore = sl<MatchStore>();
        final firstMetadata = sl<MetadataRepository>();

        await sl.reset();
        expect(sl.isRegistered<MatchStore>(), isFalse);
        expect(sl.isRegistered<ZSourcePrefs>(), isFalse);
        expect(sl.isRegistered<SourceOrderPrefs>(), isFalse);
        expect(sl.isRegistered<SourceMatcher>(), isFalse);
        expect(sl.isRegistered<MetadataProviderPrefs>(), isFalse);
        expect(sl.isRegistered<StreamingProvidersService>(), isFalse);
        expect(sl.isRegistered<MetadataRepository>(), isFalse);
        expect(sl.isRegistered<CatalogueRepository>(), isFalse);
        expect(sl.isRegistered<PlaybackResolver>(), isFalse);

        await seedPrerequisites();
        await registerHutatsuMode(sl);

        expect(sl.isRegistered<MatchStore>(), isTrue);
        expect(sl.isRegistered<MetadataRepository>(), isTrue);
        expect(identical(sl<MatchStore>(), firstStore), isFalse);
        expect(identical(sl<MetadataRepository>(), firstMetadata), isFalse);
      },
    );

    test('a test can override a registration after reset', () async {
      await registerHutatsuMode(sl);
      await sl.reset();

      final fake = _FakeMatchStore();
      sl.registerSingleton<MatchStore>(fake);

      expect(sl<MatchStore>(), same(fake));
      // The reset cleared the rest of the graph; the override is selective.
      expect(sl.isRegistered<MetadataRepository>(), isFalse);
    });
  });

  group('locator use goes through sl, never GetIt directly', () {
    test('no GetIt.instance / GetIt.I call site outside the sl definition',
        () {
      // Ronde 10: the last direct uses were unified to `sl`. The only
      // remaining occurrences are the definition itself in injector.dart
      // and two /// doc lines describing the fallback in prose.
      final offenders = <String>[];
      final pattern = RegExp(r'GetIt\.(instance|I)\b');
      for (final entity in Directory('lib').listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final lines = entity.readAsStringSync().split('\n');
        for (var i = 0; i < lines.length; i++) {
          final line = lines[i];
          if (!pattern.hasMatch(line)) continue;
          final trimmed = line.trimLeft();
          if (trimmed.startsWith('///') || trimmed.startsWith('//')) {
            continue;
          }
          if (entity.path.endsWith('lib/core/di/injector.dart') &&
              line.contains('final GetIt sl = GetIt.instance;')) {
            continue;
          }
          offenders.add('${entity.path}:${i + 1}: ${line.trim()}');
        }
      }
      expect(offenders, isEmpty, reason: offenders.join('\n'));
    });
  });
}
