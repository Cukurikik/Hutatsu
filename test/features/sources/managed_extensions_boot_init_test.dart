import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hutatsu/core/di/managed_extensions_boot_di.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';
import 'package:hutatsu/features/sources/managed_extensions_boot_fetcher.dart';
import 'package:hutatsu/features/sources/managed_extensions_fetch_registration.dart';
import 'package:hutatsu/features/sources/managed_extensions_offline_status.dart';
import 'package:hutatsu/features/sources/managed_extensions_tv_screen.dart';
import 'package:hutatsu/features/sources/managed_extensions_tv_wiring.dart';

HutatsuPluginExtCatalogPlanSource planSource({
  String id = 'komunitas.satu',
  bool official = false,
}) {
  return HutatsuPluginExtCatalogPlanSource(
    id: id,
    siteId: id,
    label: 'Situs $id',
    indexUrl: 'https://example.org/$id.json',
    categories: const {HutatsuPluginExtCatalogCategory.anime},
    languages: const ['id'],
    trustLabel: official
        ? HutatsuPluginExtCatalogTrustLabel.officialManaged
        : HutatsuPluginExtCatalogTrustLabel
            .unverifiedCommunity,
    nsfw: false,
    autoManaged: official,
    autoUpdate: official,
    manualInstallOnly: !official,
  );
}

ManagedExtensionsFetchOutcome liveOutcome() {
  return ManagedExtensionsFetchOutcome(
    sources: [
      planSource(),
      planSource(id: 'resmi.satu', official: true),
    ],
    provenance: ManagedExtIndexProvenance.livePrimary,
    indexGeneratedAt: DateTime.utc(2026, 12, 19, 5),
  );
}

const openGate = ManagedExtensionsTvGate(identityLoaded: true);
const kidsGate = ManagedExtensionsTvGate(
  identityLoaded: true,
  isKids: true,
);
const incognitoGate = ManagedExtensionsTvGate(
  identityLoaded: true,
  incognito: true,
);
const unloadedGate = ManagedExtensionsTvGate();

class FakeTimer implements ManagedExtensionsBootTimer {
  FakeTimer(this.delay, this.run);

  final Duration delay;
  final void Function() run;
  var cancelled = false;
  var fired = false;

  @override
  void cancel() => cancelled = true;

  @override
  bool get isActive => !cancelled && !fired;
}

class FakeScheduler {
  final timers = <FakeTimer>[];

  ManagedExtensionsBootTimer call(
    Duration delay,
    void Function() run,
  ) {
    final timer = FakeTimer(delay, run);
    timers.add(timer);
    return timer;
  }

  FakeTimer get pending => timers.lastWhere((t) => t.isActive);

  Future<void> fire() async {
    final timer = pending;
    timer.fired = true;
    timer.run();
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
  }
}

class _NonFetchSource
    implements ManagedExtensionsTvCatalogSource {
  @override
  ManagedExtensionsTvCatalogSnapshot snapshot() =>
      ManagedExtensionsTvCatalogSnapshot.empty;
}

void main() {
  tearDown(() async => GetIt.I.reset());

  var now = DateTime.utc(2026, 12, 19, 7);
  setUp(() => now = DateTime.utc(2026, 12, 19, 7));

  test(
    'init tanpa rantai produksi: no-op jujur belum '
    'terbit, nol registrasi placeholder',
    () {
      final scheduler = FakeScheduler();
      final result = initManagedExtensionsBootFetchAdapter(
        gateReader: () => openGate,
        now: () => now,
        schedule: scheduler.call,
      );
      expect(
        result.status,
        ManagedExtensionsBootFetchInitStatus.notConfigured,
      );
      expect(result.indexNotPublished, isTrue);
      expect(result.bootStarted, isFalse);
      expect(result.adapterResult, isNull);
      expect(scheduler.timers, isEmpty);
      expect(
        GetIt.I.isRegistered<ManagedExtensionsTvCatalogSource>(),
        isFalse,
      );
      expect(
        GetIt.I.isRegistered<ManagedExtensionsBootFetcher>(),
        isFalse,
      );
      expect(
        GetIt.I.isRegistered<
            ManagedExtensionsProductionBootFetch>(),
        isFalse,
      );
    },
  );

  test(
    'init kosong dulu, registrasi produksi sesudah '
    'boot tetap menghidupkan refresh latar',
    () async {
      var fetches = 0;
      var installs = 0;
      final scheduler = FakeScheduler();
      final initFirst = initManagedExtensionsBootFetchAdapter(
        gateReader: () => openGate,
        now: () => now,
        schedule: scheduler.call,
      );
      expect(initFirst.indexNotPublished, isTrue);

      final result =
          registerManagedExtensionsProductionBootFetch(
        fetch: () async {
          fetches++;
          return liveOutcome();
        },
        gateReader: () => openGate,
        onInstallCommunity: (_) => installs++,
        now: () => now,
        schedule: scheduler.call,
      );
      expect(result.productionRegisteredNow, isTrue);
      expect(result.bootStarted, isTrue);
      // Registrasi + init nol fetch sinkron: boot/UI
      // pertama tidak ditunda.
      expect(fetches, 0);
      expect(scheduler.pending.delay,
          const Duration(seconds: 2));

      await scheduler.fire();
      expect(fetches, 1);
      // Komunitas/resmi tidak terpasang otomatis.
      expect(installs, 0);
      final snapshot =
          GetIt.I<ManagedExtensionsTvCatalogSource>()
              .snapshot();
      expect(snapshot.sources, hasLength(2));
      expect(
        snapshot.offlineStatus.provenance,
        ManagedExtIndexProvenance.livePrimary,
      );
    },
  );

  test(
    'produksi terdaftar dulu, init aplikasi '
    'mengonsumsinya idempoten',
    () async {
      var fetches = 0;
      final scheduler = FakeScheduler();
      final registered =
          registerManagedExtensionsProductionBootFetch(
        fetch: () async {
          fetches++;
          return liveOutcome();
        },
        gateReader: () => openGate,
        now: () => now,
        schedule: scheduler.call,
      );
      expect(registered.bootStarted, isTrue);
      final fetcher = registered.adapterResult!.fetcher;

      final initAgain = initManagedExtensionsBootFetchAdapter(
        gateReader: () => openGate,
        now: () => now,
        schedule: scheduler.call,
      );
      expect(initAgain.bootStarted, isTrue);
      expect(
        identical(initAgain.adapterResult!.fetcher, fetcher),
        isTrue,
      );
      expect(
        initAgain.adapterResult!.seamRegisteredNow,
        isFalse,
      );
      // Satu timer saja, nol fetch sinkron.
      expect(
        scheduler.timers.where((t) => t.isActive),
        hasLength(1),
      );
      expect(fetches, 0);

      await scheduler.fire();
      expect(fetches, 1);
    },
  );

  for (final entry in <String, ManagedExtensionsTvGate>{
    'Kids': kidsGate,
    'incognito': incognitoGate,
    'identitas belum termuat': unloadedGate,
  }.entries) {
    test(
      'gerbang ${entry.key}: init terjadwal tetapi '
      'nol fetch',
      () async {
        var fetches = 0;
        final scheduler = FakeScheduler();
        final result =
            registerManagedExtensionsProductionBootFetch(
          fetch: () async {
            fetches++;
            return liveOutcome();
          },
          gateReader: () => entry.value,
          now: () => now,
          schedule: scheduler.call,
        );
        expect(result.bootStarted, isTrue);
        await scheduler.fire();
        expect(fetches, 0);
        expect(
          result.adapterResult!.fetcher!.state,
          ManagedExtensionsBootFetchState.waitingGate,
        );
        expect(
          GetIt.I<ManagedExtensionsTvCatalogSource>()
              .snapshot()
              .sources,
          isEmpty,
        );
      },
    );
  }

  test(
    '429/retryAt dihormati lewat jalur init',
    () async {
      var fetches = 0;
      final retryAt = now.add(const Duration(minutes: 30));
      final scheduler = FakeScheduler();
      final result =
          registerManagedExtensionsProductionBootFetch(
        fetch: () async {
          fetches++;
          return ManagedExtensionsFetchOutcome(
            failure:
                ManagedExtensionsFetchFailure.rateLimited,
            retryAt: retryAt,
          );
        },
        gateReader: () => openGate,
        now: () => now,
        schedule: scheduler.call,
      );
      await scheduler.fire();
      expect(fetches, 1);
      // Jadwal berikutnya persis retryAt host.
      expect(
        scheduler.pending.delay,
        const Duration(minutes: 30),
      );
      expect(
        result.adapterResult!.fetcher!.nextAttemptAt,
        retryAt,
      );
      final snapshot =
          GetIt.I<ManagedExtensionsTvCatalogSource>()
              .snapshot();
      expect(
        snapshot.offlineStatus.failure,
        ManagedExtIndexFailure.network,
      );
      expect(snapshot.offlineStatus.retryAt, retryAt);
    },
  );

  test(
    'semua gagal: status gagal jujur, bukan live '
    'dan bukan katalog karangan',
    () async {
      final scheduler = FakeScheduler();
      registerManagedExtensionsProductionBootFetch(
        fetch: () async =>
            const ManagedExtensionsFetchOutcome(
          failure: ManagedExtensionsFetchFailure.network,
        ),
        gateReader: () => openGate,
        now: () => now,
        schedule: scheduler.call,
      );
      await scheduler.fire();
      final snapshot =
          GetIt.I<ManagedExtensionsTvCatalogSource>()
              .snapshot();
      expect(snapshot.sources, isEmpty);
      expect(
        snapshot.offlineStatus.failure,
        ManagedExtIndexFailure.network,
      );
      expect(
        snapshot.offlineStatus.provenance,
        isNot(ManagedExtIndexProvenance.livePrimary),
      );
      expect(snapshot.offlineStatus.retryAt, isNotNull);
      // Retry latar tetap terjadwal.
      expect(scheduler.pending.isActive, isTrue);
    },
  );

  test(
    'sumber non-fetch tidak dibajak init/produksi',
    () async {
      var fetches = 0;
      final existing = _NonFetchSource();
      GetIt.I.registerSingleton<
          ManagedExtensionsTvCatalogSource>(existing);
      final scheduler = FakeScheduler();
      final result =
          registerManagedExtensionsProductionBootFetch(
        fetch: () async {
          fetches++;
          return liveOutcome();
        },
        gateReader: () => openGate,
        now: () => now,
        schedule: scheduler.call,
      );
      expect(
        result.status,
        ManagedExtensionsBootFetchInitStatus
            .blockedByExistingSource,
      );
      expect(result.bootStarted, isFalse);
      expect(fetches, 0);
      expect(scheduler.timers, isEmpty);
      expect(
        identical(
          GetIt.I<ManagedExtensionsTvCatalogSource>(),
          existing,
        ),
        isTrue,
      );
      expect(
        GetIt.I.isRegistered<ManagedExtensionsBootFetcher>(),
        isFalse,
      );
    },
  );

  test(
    'registrasi produksi kedua tidak diadopsi '
    'diam-diam',
    () async {
      var firstFetches = 0;
      var secondFetches = 0;
      final scheduler = FakeScheduler();
      registerManagedExtensionsProductionBootFetch(
        fetch: () async {
          firstFetches++;
          return liveOutcome();
        },
        gateReader: () => openGate,
        now: () => now,
        schedule: scheduler.call,
      );
      final second =
          registerManagedExtensionsProductionBootFetch(
        fetch: () async {
          secondFetches++;
          return liveOutcome();
        },
        gateReader: () => openGate,
        now: () => now,
        schedule: scheduler.call,
      );
      expect(second.productionRegisteredNow, isFalse);
      await scheduler.fire();
      expect(firstFetches, 1);
      expect(secondFetches, 0);
    },
  );

  test(
    'timer rusak: schedulerFailed jujur, init sehat '
    'berikutnya menghidupkan lagi',
    () async {
      var fetches = 0;
      final broken = registerManagedExtensionsProductionBootFetch(
        fetch: () async {
          fetches++;
          return liveOutcome();
        },
        gateReader: () => openGate,
        now: () => now,
        schedule: (delay, run) =>
            throw StateError('timer rusak'),
      );
      expect(
        broken.status,
        ManagedExtensionsBootFetchInitStatus
            .schedulerFailed,
      );
      expect(broken.bootStarted, isFalse);
      // Seam tetap terdaftar untuk hub/UI.
      expect(
        GetIt.I.isRegistered<ManagedExtensionsTvCatalogSource>(),
        isTrue,
      );
      expect(fetches, 0);

      final scheduler = FakeScheduler();
      final healed = initManagedExtensionsBootFetchAdapter(
        gateReader: () => openGate,
        now: () => now,
        schedule: scheduler.call,
      );
      expect(healed.bootStarted, isTrue);
      await scheduler.fire();
      expect(fetches, 1);
    },
  );

  test(
    'penjadwal terdaftar tanpa sumber: init '
    'memastikan berjalan, bukan belum terbit',
    () async {
      var fetches = 0;
      final scheduler = FakeScheduler();
      final source = ManagedExtensionsFetchCatalogSource(
        fetch: () async {
          fetches++;
          return liveOutcome();
        },
        gateReader: () => openGate,
        now: () => now,
      );
      GetIt.I.registerSingleton<ManagedExtensionsBootFetcher>(
        ManagedExtensionsBootFetcher(
          source: source,
          gateReader: () => openGate,
          now: () => now,
          schedule: scheduler.call,
        ),
      );
      final result = initManagedExtensionsBootFetchAdapter(
        gateReader: () => openGate,
        now: () => now,
        schedule: scheduler.call,
      );
      expect(result.bootStarted, isTrue);
      expect(result.indexNotPublished, isFalse);
      await scheduler.fire();
      expect(fetches, 1);
    },
  );
}
