import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hutatsu/core/di/managed_extensions_boot_di.dart';
import 'package:hutatsu/core/di/managed_extensions_fetch_di.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';
import 'package:hutatsu/features/sources/managed_extensions_boot_fetcher.dart';
import 'package:hutatsu/features/sources/managed_extensions_fetch_registration.dart';
import 'package:hutatsu/features/sources/managed_extensions_offline_status.dart';
import 'package:hutatsu/features/sources/managed_extensions_tv_screen.dart';
import 'package:hutatsu/features/sources/managed_extensions_tv_wiring.dart';

HutatsuPluginExtCatalogPlanSource planSource({
  String id = 'komunitas.satu',
  bool official = false,
  bool nsfw = false,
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
        : HutatsuPluginExtCatalogTrustLabel.unverifiedCommunity,
    nsfw: nsfw,
    autoManaged: official,
    autoUpdate: official,
    manualInstallOnly: !official,
  );
}

ManagedExtensionsFetchOutcome liveOutcome({
  List<HutatsuPluginExtCatalogPlanSource>? sources,
  DateTime? generatedAt,
}) {
  return ManagedExtensionsFetchOutcome(
    sources: sources ?? [planSource()],
    provenance: ManagedExtIndexProvenance.livePrimary,
    indexGeneratedAt:
        generatedAt ?? DateTime.utc(2026, 12, 19, 5),
  );
}

const openGate = ManagedExtensionsTvGate(identityLoaded: true);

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

  FakeTimer get pending =>
      timers.lastWhere((t) => t.isActive);

  Duration get pendingDelay => pending.delay;

  /// Jalankan timer menunggu terakhir lalu beri
  /// microtask fetch kesempatan selesai.
  Future<void> fire() async {
    final timer = pending;
    timer.fired = true;
    timer.run();
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  tearDown(() async => GetIt.I.reset());

  var now = DateTime.utc(2026, 12, 19, 6);
  setUp(() => now = DateTime.utc(2026, 12, 19, 6));

  ManagedExtensionsBootFetcher buildFetcher({
    required ManagedExtensionsIndexFetch fetch,
    ManagedExtensionsTvGate Function()? gateReader,
    FakeScheduler? scheduler,
    void Function(HutatsuPluginExtCatalogPlanSource)?
        onInstallCommunity,
  }) {
    final source = ManagedExtensionsFetchCatalogSource(
      fetch: fetch,
      gateReader: gateReader ?? () => openGate,
      onInstallCommunity: onInstallCommunity,
      now: () => now,
    );
    return ManagedExtensionsBootFetcher(
      source: source,
      gateReader: gateReader ?? () => openGate,
      now: () => now,
      schedule: (scheduler ?? FakeScheduler()).call,
    );
  }

  test(
    'start sinkron non-blocking: nol fetch sebelum '
    'jeda awal, lalu fetch latar live',
    () async {
      var fetches = 0;
      final scheduler = FakeScheduler();
      final fetcher = buildFetcher(
        scheduler: scheduler,
        fetch: () async {
          fetches++;
          return liveOutcome();
        },
      );
      // Start kembali seketika tanpa menunggu fetch:
      // boot tidak terblokir dan UI pertama tidak
      // ditunda fetch.
      fetcher.start();
      expect(fetches, 0);
      expect(
        fetcher.state,
        ManagedExtensionsBootFetchState.waitingRetry,
      );
      expect(scheduler.pendingDelay,
          const Duration(seconds: 2));
      expect(
        fetcher.nextAttemptAt,
        now.add(const Duration(seconds: 2)),
      );
      // Start kedua idempoten: tidak ada timer ganda.
      fetcher.start();
      expect(scheduler.timers, hasLength(1));

      await scheduler.fire();
      expect(fetches, 1);
      expect(
        fetcher.state,
        ManagedExtensionsBootFetchState.live,
      );
      expect(fetcher.lastAttemptAt, now);
      // Cek ulang berkala terjadwal, bukan loop rapat.
      expect(scheduler.pendingDelay,
          const Duration(hours: 6));
      fetcher.stop();
    },
  );

  test(
    'fetch menggantung tidak memblokir start/stop '
    'dan hasil sesudah stop tidak menjadwalkan',
    () async {
      final completer =
          Completer<ManagedExtensionsFetchOutcome>();
      final scheduler = FakeScheduler();
      final fetcher = buildFetcher(
        scheduler: scheduler,
        fetch: () => completer.future,
      );
      fetcher.start();
      final firing = scheduler.fire();
      expect(
        fetcher.state,
        ManagedExtensionsBootFetchState.fetching,
      );
      // Stop saat fetch menggantung: kembali seketika.
      fetcher.stop();
      expect(
        fetcher.state,
        ManagedExtensionsBootFetchState.stopped,
      );
      completer.complete(liveOutcome());
      await firing;
      expect(
        fetcher.state,
        ManagedExtensionsBootFetchState.stopped,
      );
      expect(fetcher.nextAttemptAt, isNull);
      expect(
        scheduler.timers.where((t) => t.isActive),
        isEmpty,
      );
    },
  );

  test(
    'stop lalu start saat fetch lama berjalan: '
    'percobaan baru tidak macet tanpa timer',
    () async {
      var fetches = 0;
      final completer =
          Completer<ManagedExtensionsFetchOutcome>();
      final scheduler = FakeScheduler();
      final fetcher = buildFetcher(
        scheduler: scheduler,
        fetch: () {
          fetches++;
          return fetches == 1
              ? completer.future
              : Future.value(liveOutcome());
        },
      );
      fetcher.start();
      await scheduler.fire();
      expect(fetches, 1);
      fetcher.stop();
      fetcher.start();
      // Timer start baru jatuh saat fetch lama masih
      // menggantung: dijadwal ulang, bukan hilang.
      await scheduler.fire();
      expect(fetches, 1);
      expect(scheduler.pending.isActive, isTrue);
      completer.complete(liveOutcome());
      await Future<void>.delayed(Duration.zero);
      await scheduler.fire();
      expect(fetches, 2);
      expect(
        fetcher.state,
        ManagedExtensionsBootFetchState.live,
      );
      fetcher.stop();
    },
  );

  test(
    'gerbang tertutup (identitas/Kids/incognito): '
    'nol fetch, cek gerbang ber-backoff, lalu fetch '
    'saat terbuka',
    () async {
      var fetches = 0;
      var gate = const ManagedExtensionsTvGate();
      final scheduler = FakeScheduler();
      final fetcher = buildFetcher(
        scheduler: scheduler,
        gateReader: () => gate,
        fetch: () async {
          fetches++;
          return liveOutcome();
        },
      );
      fetcher.start();
      await scheduler.fire();
      expect(fetches, 0);
      expect(
        fetcher.state,
        ManagedExtensionsBootFetchState.waitingGate,
      );
      expect(scheduler.pendingDelay,
          const Duration(seconds: 5));
      await scheduler.fire();
      expect(fetches, 0);
      expect(scheduler.pendingDelay,
          const Duration(seconds: 10));

      // Profil termuat: notify mempercepat cek
      // gerbang tanpa fetch sinkron.
      gate = openGate;
      fetcher.notifyProfileMaybeLoaded();
      expect(fetches, 0);
      expect(
        scheduler.pendingDelay,
        ManagedExtensionsBootFetcher.minInitialDelay,
      );
      await scheduler.fire();
      expect(fetches, 1);
      expect(
        fetcher.state,
        ManagedExtensionsBootFetchState.live,
      );

      // Pindah ke Kids: cek berkala berikutnya nol
      // fetch dan kembali menunggu gerbang.
      gate = const ManagedExtensionsTvGate(
        identityLoaded: true,
        isKids: true,
      );
      await scheduler.fire();
      expect(fetches, 1);
      expect(
        fetcher.state,
        ManagedExtensionsBootFetchState.waitingGate,
      );
      fetcher.stop();
    },
  );

  test(
    'pembaca gerbang melempar = tertutup fail-closed',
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
      final fetcher = ManagedExtensionsBootFetcher(
        source: source,
        gateReader: () => throw StateError('rusak'),
        now: () => now,
        schedule: scheduler.call,
      );
      fetcher.start();
      await scheduler.fire();
      expect(fetches, 0);
      expect(
        fetcher.state,
        ManagedExtensionsBootFetchState.waitingGate,
      );
      fetcher.stop();
    },
  );

  test(
    'kegagalan jaringan: status jujur seam + retry '
    'menghormati retryAt seam persis',
    () async {
      var fetches = 0;
      final scheduler = FakeScheduler();
      final retryAt = now.add(const Duration(minutes: 30));
      final source = ManagedExtensionsFetchCatalogSource(
        fetch: () async {
          fetches++;
          return ManagedExtensionsFetchOutcome(
            failure: ManagedExtensionsFetchFailure.network,
            retryAt: retryAt,
          );
        },
        gateReader: () => openGate,
        now: () => now,
      );
      final fetcher = ManagedExtensionsBootFetcher(
        source: source,
        gateReader: () => openGate,
        now: () => now,
        schedule: scheduler.call,
      );
      fetcher.start();
      await scheduler.fire();
      expect(fetches, 1);
      // Semua lapis gagal bukan layar kosong: status
      // gagal + jadwal retry tampil di snapshot.
      final snap = source.snapshot();
      expect(
        snap.indexState,
        ManagedExtensionsTvIndexState.offline,
      );
      expect(
        snap.offlineStatus.failure,
        ManagedExtIndexFailure.network,
      );
      expect(snap.offlineStatus.retryAt, retryAt);
      expect(snap.onRetryIndex, isNotNull);
      expect(
        fetcher.state,
        ManagedExtensionsBootFetchState.waitingRetry,
      );
      expect(scheduler.pendingDelay,
          const Duration(minutes: 30));
      expect(fetcher.nextAttemptAt, retryAt);

      // RefreshNow sebelum retryAt: seam menolak
      // fetch (backoff dihormati), jadwal berikutnya
      // tetap retryAt yang sama.
      fetcher.refreshNow();
      await scheduler.fire();
      expect(fetches, 1);
      expect(fetcher.nextAttemptAt, retryAt);
      fetcher.stop();
    },
  );

  test(
    '429 Retry-After dihormati dan retryAt raksasa '
    'dipotong cap 7 hari',
    () async {
      final scheduler = FakeScheduler();
      final source = ManagedExtensionsFetchCatalogSource(
        fetch: () async => ManagedExtensionsFetchOutcome(
          failure:
              ManagedExtensionsFetchFailure.rateLimited,
          retryAt: now.add(const Duration(days: 30)),
        ),
        gateReader: () => openGate,
        now: () => now,
      );
      final fetcher = ManagedExtensionsBootFetcher(
        source: source,
        gateReader: () => openGate,
        now: () => now,
        schedule: scheduler.call,
      );
      fetcher.start();
      await scheduler.fire();
      expect(
        scheduler.pendingDelay,
        ManagedExtensionsBootFetcher.retryAtCap,
      );
      fetcher.stop();
    },
  );

  test(
    'cache terakhir bagus tampil offline dan retry '
    'latar terjadwal; kandidat rollback tidak '
    'menimpa',
    () async {
      var call = 0;
      final scheduler = FakeScheduler();
      final source = ManagedExtensionsFetchCatalogSource(
        fetch: () async {
          call++;
          if (call == 1) {
            return ManagedExtensionsFetchOutcome(
              sources: [planSource()],
              provenance: ManagedExtIndexProvenance.cache,
              failure:
                  ManagedExtensionsFetchFailure.network,
              indexGeneratedAt:
                  DateTime.utc(2026, 12, 19, 5),
              retryAt: now.add(const Duration(minutes: 5)),
            );
          }
          // Kandidat lebih tua dari yang tampil:
          // anti-rollback seam menolak.
          return liveOutcome(
            sources: [planSource(id: 'komunitas.lama')],
            generatedAt: DateTime.utc(2026, 12, 18, 5),
          );
        },
        gateReader: () => openGate,
        now: () => now,
      );
      final fetcher = ManagedExtensionsBootFetcher(
        source: source,
        gateReader: () => openGate,
        now: () => now,
        schedule: scheduler.call,
      );
      fetcher.start();
      await scheduler.fire();
      var snap = source.snapshot();
      expect(
        snap.indexState,
        ManagedExtensionsTvIndexState.offline,
      );
      expect(snap.sources.single.id, 'komunitas.satu');
      expect(scheduler.pendingDelay,
          const Duration(minutes: 5));

      now = now.add(const Duration(minutes: 5));
      await scheduler.fire();
      snap = source.snapshot();
      expect(snap.sources.single.id, 'komunitas.satu');
      expect(
        snap.offlineStatus.failure,
        ManagedExtIndexFailure.rollbackRejected,
      );
      expect(
        fetcher.state,
        ManagedExtensionsBootFetchState.waitingRetry,
      );
      fetcher.stop();
    },
  );

  test(
    'belum terkonfigurasi: kosong jujur belum terbit '
    '+ backoff sendiri berlipat, bukan loop rapat',
    () async {
      var fetches = 0;
      final scheduler = FakeScheduler();
      final source = ManagedExtensionsFetchCatalogSource(
        fetch: () async {
          fetches++;
          return const ManagedExtensionsFetchOutcome(
            failure:
                ManagedExtensionsFetchFailure.notConfigured,
          );
        },
        gateReader: () => openGate,
        now: () => now,
      );
      final fetcher = ManagedExtensionsBootFetcher(
        source: source,
        gateReader: () => openGate,
        now: () => now,
        schedule: scheduler.call,
      );
      fetcher.start();
      await scheduler.fire();
      expect(fetches, 1);
      expect(
        source.snapshot().indexState,
        ManagedExtensionsTvIndexState.notPublished,
      );
      expect(source.snapshot().sources, isEmpty);
      // Lantai seam 1 menit dihormati.
      expect(scheduler.pendingDelay,
          const Duration(minutes: 1));
      now = now.add(const Duration(minutes: 1));
      await scheduler.fire();
      expect(fetches, 2);
      // Snapshot belum-terbit tidak membawa retryAt:
      // backoff penjadwal sendiri berlipat.
      expect(scheduler.pendingDelay,
          const Duration(minutes: 2));
      fetcher.stop();
    },
  );

  test(
    'komunitas tidak pernah terpasang otomatis dari '
    'boot fetch; NSFW tanpa toggle tidak memicu '
    'pasang',
    () async {
      var installs = 0;
      final scheduler = FakeScheduler();
      final fetcher = buildFetcher(
        scheduler: scheduler,
        onInstallCommunity: (_) => installs++,
        fetch: () async => liveOutcome(
          sources: [
            planSource(),
            planSource(id: 'komunitas.dewasa', nsfw: true),
            planSource(id: 'resmi.satu', official: true),
          ],
        ),
      );
      fetcher.start();
      await scheduler.fire();
      expect(
        fetcher.state,
        ManagedExtensionsBootFetchState.live,
      );
      expect(installs, 0);
      fetcher.stop();
    },
  );

  test(
    'DI: seam belum terdaftar = null jujur; seam '
    'fetch terdaftar = boot fetcher jalan idempoten',
    () async {
      final scheduler = FakeScheduler();
      expect(
        startManagedExtensionsBootFetch(
          gateReader: () => openGate,
          now: () => now,
          schedule: scheduler.call,
        ),
        isNull,
      );
      expect(
        GetIt.I.isRegistered<ManagedExtensionsBootFetcher>(),
        isFalse,
      );

      var fetches = 0;
      registerManagedExtensionsFetchSeam(
        fetch: () async {
          fetches++;
          return liveOutcome();
        },
        gateReader: () => openGate,
        now: () => now,
      );
      final first = startManagedExtensionsBootFetch(
        gateReader: () => openGate,
        now: () => now,
        schedule: scheduler.call,
      );
      expect(first, isNotNull);
      expect(fetches, 0);
      final second = startManagedExtensionsBootFetch(
        gateReader: () => openGate,
        now: () => now,
        schedule: scheduler.call,
      );
      expect(identical(first, second), isTrue);
      expect(scheduler.timers, hasLength(1));

      await scheduler.fire();
      expect(fetches, 1);
      expect(
        managedExtensionsTvCatalogSnapshot().indexState,
        ManagedExtensionsTvIndexState.ready,
      );

      stopManagedExtensionsBootFetch();
      expect(
        first!.state,
        ManagedExtensionsBootFetchState.stopped,
      );
      // Boot ulang sesudah stop: instance sama jalan
      // lagi.
      final restarted = startManagedExtensionsBootFetch(
        gateReader: () => openGate,
        now: () => now,
        schedule: scheduler.call,
      );
      expect(identical(first, restarted), isTrue);
      expect(
        restarted!.state,
        ManagedExtensionsBootFetchState.waitingRetry,
      );
      stopManagedExtensionsBootFetch();
    },
  );

  test(
    'jeda awal dijepit lantai/cap supaya fetch tidak '
    'di frame start dan tidak tertunda tanpa batas',
    () async {
      final scheduler = FakeScheduler();
      final source = ManagedExtensionsFetchCatalogSource(
        fetch: () async => liveOutcome(),
        gateReader: () => openGate,
        now: () => now,
      );
      final fetcher = ManagedExtensionsBootFetcher(
        source: source,
        gateReader: () => openGate,
        now: () => now,
        schedule: scheduler.call,
        initialDelay: Duration.zero,
      );
      fetcher.start();
      expect(
        scheduler.pendingDelay,
        ManagedExtensionsBootFetcher.minInitialDelay,
      );
      fetcher.stop();

      final scheduler2 = FakeScheduler();
      final fetcher2 = ManagedExtensionsBootFetcher(
        source: source,
        gateReader: () => openGate,
        now: () => now,
        schedule: scheduler2.call,
        initialDelay: const Duration(days: 1),
      );
      fetcher2.start();
      expect(
        scheduler2.pendingDelay,
        ManagedExtensionsBootFetcher.maxInitialDelay,
      );
      fetcher2.stop();
    },
  );
}
