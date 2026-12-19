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
    'adapter satu panggilan: seam terdaftar + boot '
    'terjadwal, nol fetch sinkron, lalu fetch latar',
    () async {
      var fetches = 0;
      var installs = 0;
      final scheduler = FakeScheduler();
      final result = registerManagedExtensionsBootFetchAdapter(
        fetch: () async {
          fetches++;
          return liveOutcome();
        },
        gateReader: () => openGate,
        onInstallCommunity: (_) => installs++,
        now: () => now,
        schedule: scheduler.call,
      );
      expect(result, isNotNull);
      expect(result!.seamRegisteredNow, isTrue);
      expect(result.bootStarted, isTrue);
      expect(
        identical(
          GetIt.I<ManagedExtensionsTvCatalogSource>(),
          result.source,
        ),
        isTrue,
      );
      // Registrasi adapter sendiri nol fetch: percobaan
      // pertama lewat timer jeda awal, boot tidak
      // terblokir.
      expect(fetches, 0);
      expect(scheduler.pending.delay,
          const Duration(seconds: 2));

      await scheduler.fire();
      expect(fetches, 1);
      expect(
        result.fetcher!.state,
        ManagedExtensionsBootFetchState.live,
      );
      // Komunitas/resmi tidak terpasang otomatis dari
      // boot fetch adapter.
      expect(installs, 0);
      stopManagedExtensionsBootFetch();
    },
  );

  test(
    'boot lebih dulu melihat seam kosong, adapter '
    'sesudahnya tetap menghidupkan refresh latar',
    () async {
      // Panggilan boot saat seam belum terdaftar:
      // no-op jujur, tidak mendaftarkan apa pun.
      expect(startManagedExtensionsBootFetch(), isNull);
      expect(
        GetIt.I.isRegistered<ManagedExtensionsBootFetcher>(),
        isFalse,
      );

      var fetches = 0;
      final scheduler = FakeScheduler();
      final result = registerManagedExtensionsBootFetchAdapter(
        fetch: () async {
          fetches++;
          return liveOutcome();
        },
        gateReader: () => openGate,
        now: () => now,
        schedule: scheduler.call,
      );
      expect(result!.bootStarted, isTrue);
      await scheduler.fire();
      expect(fetches, 1);
      stopManagedExtensionsBootFetch();
    },
  );

  test(
    'seam fetch sudah terdaftar tidak ditimpa: fetch '
    'baru tidak diadopsi, boot hidup atas seam lama',
    () async {
      var oldFetches = 0;
      var newFetches = 0;
      final existing = registerManagedExtensionsFetchSeam(
        fetch: () async {
          oldFetches++;
          return liveOutcome();
        },
        gateReader: () => openGate,
        now: () => now,
      );
      expect(existing, isNotNull);

      final scheduler = FakeScheduler();
      final result = registerManagedExtensionsBootFetchAdapter(
        fetch: () async {
          newFetches++;
          return liveOutcome();
        },
        gateReader: () => openGate,
        now: () => now,
        schedule: scheduler.call,
      );
      expect(result, isNotNull);
      expect(result!.seamRegisteredNow, isFalse);
      expect(identical(result.source, existing), isTrue);
      expect(result.bootStarted, isTrue);

      await scheduler.fire();
      expect(oldFetches, 1);
      expect(newFetches, 0);
      stopManagedExtensionsBootFetch();
    },
  );

  test(
    'sumber katalog non-fetch tidak dibajak: null, '
    'fetch tidak dipanggil, boot tidak terdaftar',
    () async {
      final foreign = _NonFetchSource();
      GetIt.I.registerSingleton<
          ManagedExtensionsTvCatalogSource>(foreign);
      var fetches = 0;
      final result = registerManagedExtensionsBootFetchAdapter(
        fetch: () async {
          fetches++;
          return liveOutcome();
        },
        gateReader: () => openGate,
        now: () => now,
        schedule: FakeScheduler().call,
      );
      expect(result, isNull);
      expect(fetches, 0);
      expect(
        identical(
          GetIt.I<ManagedExtensionsTvCatalogSource>(),
          foreign,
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
    'gerbang Kids tertutup: adapter nol fetch dan '
    'penjadwal menunggu gerbang',
    () async {
      var fetches = 0;
      final scheduler = FakeScheduler();
      final result = registerManagedExtensionsBootFetchAdapter(
        fetch: () async {
          fetches++;
          return liveOutcome();
        },
        gateReader: () => kidsGate,
        now: () => now,
        schedule: scheduler.call,
      );
      expect(result!.bootStarted, isTrue);
      await scheduler.fire();
      expect(fetches, 0);
      expect(
        result.fetcher!.state,
        ManagedExtensionsBootFetchState.waitingGate,
      );
      stopManagedExtensionsBootFetch();
    },
  );

  test(
    'pembuat timer melempar: adapter tidak melempar, '
    'bootStarted jujur false, panggilan berikut bisa '
    'menghidupkan penjadwal',
    () async {
      final broken = registerManagedExtensionsBootFetchAdapter(
        fetch: () async => liveOutcome(),
        gateReader: () => openGate,
        now: () => now,
        schedule: (delay, run) =>
            throw StateError('timer rusak'),
      );
      expect(broken, isNotNull);
      expect(broken!.seamRegisteredNow, isTrue);
      expect(broken.bootStarted, isFalse);
      expect(
        broken.fetcher!.state,
        ManagedExtensionsBootFetchState.stopped,
      );
      expect(broken.fetcher!.nextAttemptAt, isNull);

      // Penjadwal tidak macet di keadaan menunggu
      // tanpa timer: adapter berikut start lagi.
      final scheduler = FakeScheduler();
      final healed = registerManagedExtensionsBootFetchAdapter(
        fetch: () async => liveOutcome(),
        gateReader: () => openGate,
        now: () => now,
        schedule: scheduler.call,
      );
      expect(healed!.seamRegisteredNow, isFalse);
      expect(healed.bootStarted, isTrue);
      expect(scheduler.pending.delay,
          const Duration(seconds: 2));
      stopManagedExtensionsBootFetch();
    },
  );

  test(
    'adapter idempoten: panggilan kedua penjadwal '
    'sama, satu timer, seam tidak didaftar ulang',
    () async {
      final scheduler = FakeScheduler();
      final first = registerManagedExtensionsBootFetchAdapter(
        fetch: () async => liveOutcome(),
        gateReader: () => openGate,
        now: () => now,
        schedule: scheduler.call,
      );
      final second = registerManagedExtensionsBootFetchAdapter(
        fetch: () async => liveOutcome(),
        gateReader: () => openGate,
        now: () => now,
        schedule: scheduler.call,
      );
      expect(second!.seamRegisteredNow, isFalse);
      expect(identical(first!.source, second.source), isTrue);
      expect(
        identical(first.fetcher, second.fetcher),
        isTrue,
      );
      expect(scheduler.timers, hasLength(1));
      stopManagedExtensionsBootFetch();
    },
  );

  test(
    'belum terkonfigurasi jujur: outcome notConfigured '
    'tidak diklaim live dan retry latar terjadwal',
    () async {
      final scheduler = FakeScheduler();
      final result = registerManagedExtensionsBootFetchAdapter(
        fetch: () async => const ManagedExtensionsFetchOutcome(
          failure:
              ManagedExtensionsFetchFailure.notConfigured,
        ),
        gateReader: () => openGate,
        now: () => now,
        schedule: scheduler.call,
      );
      await scheduler.fire();
      expect(
        result!.fetcher!.state,
        ManagedExtensionsBootFetchState.waitingRetry,
      );
      expect(
        result.source.snapshot().indexState,
        ManagedExtensionsTvIndexState.notPublished,
      );
      stopManagedExtensionsBootFetch();
    },
  );
}
