// The dependency-injection contract: every GetIt registration lives in the
// injector module (lib/core/di/), with the lifetime it had before the
// centralization, and registrations can be reset/overridden for tests with
// the pattern the codebase already uses (`await sl.reset()` + re-register).
//
// The one registration site that used to live outside the injector module
// was `registerHutatsuMode` in lib/core/zmode/zmode_module.dart (9 Z Mode
// services). It now lives in lib/core/di/injector_zmode.dart (split out of
// injector.dart by the god-file ratchet, re-exported from injector.dart),
// called from
// `initDependencies` at exactly the same point in the boot order, so the
// init order and lifetimes are unchanged.

import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/init_listener_registry.dart';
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

/// The fifteen registrations that are lazy in production (everything else is an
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
  'EchoLrclibLyricsSource',
  // Audit skills C3: local library store stays lazy so no
  // filesystem root resolves until the library surface opens.
  'LocalLibraryStore',
  // Audit skills B17: offline cache + action queue stay lazy so no
  // storage opens before profile identity is known.
  'OfflineCatalogCache',
  'OfflineActionQueue',
  // P0 RB5: unduhan audio Echo offline, lazy sampai dashboard dibuka.
  'EchoAudioDownloadStore',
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
      expect(
        counts.total,
        168,
        reason: '167 + SmartListStore (AY16 wiring produksi smart lists)',
      );
      expect(counts.eager, 152);
      expect(counts.lazy, 16);
      // No factory registration exists in the app today, so there is no
      // factory-lifetime behaviour to pin; if one is ever added, this
      // expectation must be updated together with a lifetime test for it.
      expect(counts.factory, 0);
    });

    test('no type is registered more than once in the di module', () {
      // Regression: TitlePrefsStore was registered twice in
      // initDependencies, so every boot threw "already registered"
      // partway through and the shell never mounted.
      final seen = <String, int>{};
      for (final match in _registerPattern.allMatches(readDiModule())) {
        final type = match.group(2)!.trim();
        seen[type] = (seen[type] ?? 0) + 1;
      }
      final duplicates = [
        for (final entry in seen.entries)
          if (entry.value > 1) '${entry.key} x${entry.value}',
      ];
      expect(duplicates, isEmpty, reason: 'duplicate registrations: $duplicates');
    });

    test('lazy registrations are exactly the sixteen deferred services', () {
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
        final zmodeDi = File(
          'lib/core/di/injector_zmode.dart',
        ).readAsStringSync();
        expect(
          'Future<void> registerHutatsuMode(GetIt sl) async {'
              .allMatches(zmodeDi)
              .length,
          1,
        );
        expect(
          'Future<void> registerHutatsuMode(GetIt sl) async {'
              .allMatches(injector)
              .length,
          0,
        );
        expect(
          injector.contains(
            "export 'injector_zmode.dart' show registerHutatsuMode;",
          ),
          isTrue,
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

  group('runDependencyInitOnce (boot retry idempotency)', () {
    setUp(() async {
      resetDependencyInitGuardForTest();
      await sl.reset();
    });

    tearDown(() async {
      resetDependencyInitGuardForTest();
      await sl.reset();
    });

    test('retry after a partial failure does not hit duplicate registration',
        () async {
      var attempts = 0;
      Future<void> body() async {
        attempts++;
        sl.registerSingleton<AppMode>(const AppMode(isTv: false));
        sl.registerSingleton<MatchStore>(_FakeMatchStore());
        if (attempts == 1) {
          throw StateError('partial boot failure');
        }
      }

      await expectLater(
        runDependencyInitOnce(body),
        throwsA(isA<StateError>()),
      );
      // The partial graph was cleared, so the retry registers cleanly
      // instead of throwing "already registered".
      expect(sl.isRegistered<AppMode>(), isFalse);
      expect(sl.isRegistered<MatchStore>(), isFalse);

      await runDependencyInitOnce(body);
      expect(attempts, 2);
      expect(sl.isRegistered<AppMode>(), isTrue);
      expect(sl.isRegistered<MatchStore>(), isTrue);
    });

    test('a container reset mid-run fails instead of marking ready',
        () async {
      var attempts = 0;
      Future<void> body() async {
        attempts++;
        sl.registerSingleton<AppMode>(const AppMode(isTv: false));
        if (attempts == 1) await sl.reset();
      }

      await expectLater(
        runDependencyInitOnce(body),
        throwsA(isA<StateError>()),
      );
      await runDependencyInitOnce(body);
      expect(attempts, 2);
      expect(sl.isRegistered<AppMode>(), isTrue);
    });

    test('a second call after success is a no-op', () async {
      var runs = 0;
      Future<void> body() async {
        runs++;
        sl.registerSingleton<AppMode>(const AppMode(isTv: false));
      }

      await runDependencyInitOnce(body);
      await runDependencyInitOnce(body);
      expect(runs, 1);
    });

    test('retry dua kali: nol duplikasi listener/sync', () async {
      // Notifier statis-like: hidup melewati sl.reset() antar-retry,
      // persis IncognitoMode.notifier / PlaybackPrefs.*Changes.
      final notifier = ValueNotifier<int>(0);
      final controller = StreamController<int>.broadcast();
      var syncCalls = 0;
      var streamCalls = 0;
      var attempts = 0;
      Future<void> body() async {
        attempts++;
        sl.registerSingleton<AppMode>(const AppMode(isTv: false));
        notifier.addInitListener(() => syncCalls++);
        controller.stream.listenInit((_) => streamCalls++);
        if (attempts < 3) throw StateError('partial boot failure');
      }

      await expectLater(
        runDependencyInitOnce(body),
        throwsA(isA<StateError>()),
      );
      await expectLater(
        runDependencyInitOnce(body),
        throwsA(isA<StateError>()),
      );
      await runDependencyInitOnce(body);
      expect(attempts, 3);
      // Tepat satu listener + satu subscription yang hidup.
      expect(initListenerCountForTest, 2);

      notifier.value++;
      controller.add(1);
      await Future<void>.delayed(Duration.zero);
      expect(syncCalls, 1, reason: 'satu perubahan = satu sync');
      expect(streamCalls, 1, reason: 'satu event = satu handler');
      await controller.close();
      notifier.dispose();
    });

    test('container reset sesudah sukses: run ulang nol duplikasi',
        () async {
      final notifier = ValueNotifier<int>(0);
      var syncCalls = 0;
      Future<void> body() async {
        sl.registerSingleton<AppMode>(const AppMode(isTv: false));
        notifier.addInitListener(() => syncCalls++);
      }

      await runDependencyInitOnce(body);
      notifier.value++;
      expect(syncCalls, 1);

      // Boot watchdog timeout lalu Try again: container di-reset di
      // luar runDependencyInitOnce, run berikutnya wajib melepas
      // listener run sukses sebelumnya sebelum memasang yang baru.
      await sl.reset();
      await runDependencyInitOnce(body);
      expect(initListenerCountForTest, 1);
      notifier.value++;
      expect(syncCalls, 2, reason: 'tetap satu sync per perubahan');
      notifier.dispose();
    });

    test('injector: semua listener tercatat, StreakPrefs sekali, '
        'ProfileLockStore ter-guard', () {
      final injector = File(
        'lib/core/di/injector.dart',
      ).readAsStringSync();
      expect(
        injector.contains('.addListener('),
        isFalse,
        reason: 'pakai addInitListener agar retry tidak menumpuk',
      );
      expect(
        injector.contains('.listen('),
        isFalse,
        reason: 'pakai listenInit agar retry tidak menumpuk',
      );
      expect(
        'await StreakPrefs.init();'.allMatches(injector).length,
        1,
        reason: 'StreakPrefs.init ganda dihapus',
      );
      expect(
        injector.contains('if (sl.isRegistered<ProfileLockStore>())'),
        isTrue,
        reason: 'closure onProfileDataDeleted wajib guard seperti '
            'saudaranya; registrasi ProfileLockStore lebih belakangan',
      );
    });

    test('concurrent callers share one run', () async {
      var runs = 0;
      Future<void> body() async {
        runs++;
        await Future<void>.delayed(Duration.zero);
        sl.registerSingleton<AppMode>(const AppMode(isTv: false));
      }

      await Future.wait([
        runDependencyInitOnce(body),
        runDependencyInitOnce(body),
      ]);
      expect(runs, 1);
    });
  });

  group('locator use goes through sl, never GetIt directly', () {
    test('no GetIt.instance / GetIt.I call site outside the sl definition',
        () {
      // Ronde 10: the last direct uses were unified to `sl`. The only
      // remaining occurrences are the definition itself in
      // core/locator/service_locator.dart (RB6 isi ulang 7:
      // sl pindah dari injector_init_once.dart ke modul daun)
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
          if (entity.path.endsWith('lib/core/locator/service_locator.dart') &&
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
