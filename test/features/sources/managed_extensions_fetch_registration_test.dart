import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';
import 'package:hutatsu/core/di/managed_extensions_fetch_di.dart';
import 'package:hutatsu/features/sources/managed_extensions_fetch_registration.dart';
import 'package:hutatsu/features/sources/managed_extensions_offline_status.dart';
import 'package:hutatsu/features/sources/managed_extensions_tv_screen.dart';
import 'package:hutatsu/features/sources/managed_extensions_tv_wiring.dart';

HutatsuPluginExtCatalogPlanSource source({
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
        : HutatsuPluginExtCatalogTrustLabel.unverifiedCommunity,
    nsfw: false,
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
    sources: sources ?? [source()],
    provenance: ManagedExtIndexProvenance.livePrimary,
    indexGeneratedAt:
        generatedAt ?? DateTime.utc(2026, 12, 19, 5),
  );
}

const openGate = ManagedExtensionsTvGate(identityLoaded: true);

void main() {
  tearDown(() async => GetIt.I.reset());

  test('registrasi idempoten: kedua tidak menimpa pertama',
      () async {
    var fetches = 0;
    final first = registerManagedExtensionsFetchSeam(
      fetch: () async {
        fetches++;
        return liveOutcome();
      },
      gateReader: () => openGate,
    );
    final second = registerManagedExtensionsFetchSeam(
      fetch: () async => liveOutcome(
        sources: [source(id: 'komunitas.dua')],
      ),
      gateReader: () => openGate,
    );
    expect(first, isNotNull);
    expect(second, isNull);
    // Nol fetch dimulai saat registrasi.
    expect(fetches, 0);
    expect(
      managedExtensionsTvCatalogSnapshot().indexState,
      ManagedExtensionsTvIndexState.notPublished,
    );
    await first!.refresh();
    final snap = managedExtensionsTvCatalogSnapshot();
    expect(snap.indexState, ManagedExtensionsTvIndexState.ready);
    expect(snap.sources.single.id, 'komunitas.satu');
    expect(snap.offlineStatus.isLive, isTrue);
  });

  test('gerbang tertutup: nol fetch, snapshot kosong jujur',
      () async {
    var fetches = 0;
    var gate = const ManagedExtensionsTvGate(
      identityLoaded: true,
      isKids: true,
    );
    final seam = ManagedExtensionsFetchCatalogSource(
      fetch: () async {
        fetches++;
        return liveOutcome();
      },
      gateReader: () => gate,
    );
    await seam.refresh();
    expect(fetches, 0);
    gate = openGate;
    await seam.refresh();
    expect(fetches, 1);
    expect(seam.snapshot().sources, hasLength(1));
    // Pindah ke Kids: nama sumber tidak keluar seam.
    gate = const ManagedExtensionsTvGate(
      identityLoaded: true,
      incognito: true,
    );
    expect(seam.snapshot().sources, isEmpty);
    expect(
      seam.snapshot().indexState,
      ManagedExtensionsTvIndexState.notPublished,
    );
  });

  test('hasil kembali sesudah gerbang tertutup dibuang',
      () async {
    var gate = openGate;
    final completer =
        Completer<ManagedExtensionsFetchOutcome>();
    final seam = ManagedExtensionsFetchCatalogSource(
      fetch: () => completer.future,
      gateReader: () => gate,
    );
    final refreshing = seam.refresh();
    gate = const ManagedExtensionsTvGate(identityLoaded: false);
    completer.complete(liveOutcome());
    await refreshing;
    gate = openGate;
    expect(seam.snapshot().sources, isEmpty);
    expect(
      seam.snapshot().indexState,
      ManagedExtensionsTvIndexState.notPublished,
    );
  });

  test('backoff 429 dihormati: refresh sebelum retryAt nol fetch',
      () async {
    var now = DateTime.utc(2026, 12, 19, 6);
    var fetches = 0;
    final seam = ManagedExtensionsFetchCatalogSource(
      fetch: () async {
        fetches++;
        return ManagedExtensionsFetchOutcome(
          failure: ManagedExtensionsFetchFailure.rateLimited,
          retryAt: now.add(const Duration(minutes: 10)),
        );
      },
      gateReader: () => openGate,
      now: () => now,
    );
    await seam.refresh();
    expect(fetches, 1);
    final failed = seam.snapshot();
    expect(
      failed.indexState,
      ManagedExtensionsTvIndexState.offline,
    );
    expect(failed.offlineStatus.allFailed, isTrue);
    expect(
      failed.offlineStatus.failure,
      ManagedExtIndexFailure.network,
    );
    // Retry manual layar tidak menembus backoff.
    failed.onRetryIndex!();
    await seam.refresh();
    expect(fetches, 1);
    now = now.add(const Duration(minutes: 11));
    await seam.refresh();
    expect(fetches, 2);
  });

  test('refresh konkuren berbagi satu fetch', () async {
    var fetches = 0;
    final completer =
        Completer<ManagedExtensionsFetchOutcome>();
    final seam = ManagedExtensionsFetchCatalogSource(
      fetch: () {
        fetches++;
        return completer.future;
      },
      gateReader: () => openGate,
    );
    final a = seam.refresh();
    final b = seam.refresh();
    completer.complete(liveOutcome());
    await Future.wait([a, b]);
    expect(fetches, 1);
    expect(seam.snapshot().sources, hasLength(1));
  });

  test('kegagalan tidak menimpa katalog terakhir bagus',
      () async {
    var outcome = liveOutcome();
    final seam = ManagedExtensionsFetchCatalogSource(
      fetch: () async => outcome,
      gateReader: () => openGate,
    );
    await seam.refresh();
    outcome = ManagedExtensionsFetchOutcome(
      failure: ManagedExtensionsFetchFailure.invalidIndex,
      retryAt: DateTime.utc(2026, 12, 19, 7),
      quarantinedCount: 2,
    );
    await seam.refresh();
    final snap = seam.snapshot();
    expect(snap.sources.single.id, 'komunitas.satu');
    expect(
      snap.indexState,
      ManagedExtensionsTvIndexState.offline,
    );
    expect(
      snap.offlineStatus.failure,
      ManagedExtIndexFailure.invalidIndex,
    );
    expect(snap.offlineStatus.quarantinedCount, 2);
    // Offline: pasang komunitas dijeda lapisan ini juga.
    expect(
      sanitizeManagedExtensionsTvSnapshot(snap)
          .onInstallCommunity,
      isNull,
    );
  });

  test('anti-rollback: lebih tua dan segenerasi beda isi ditolak',
      () async {
    var outcome = liveOutcome(
      generatedAt: DateTime.utc(2026, 12, 19, 5),
    );
    var now = DateTime.utc(2026, 12, 19, 6);
    final seam = ManagedExtensionsFetchCatalogSource(
      fetch: () async => outcome,
      gateReader: () => openGate,
      now: () => now,
    );
    await seam.refresh();
    now = now.add(const Duration(minutes: 2));
    outcome = liveOutcome(
      sources: [source(id: 'komunitas.lama')],
      generatedAt: DateTime.utc(2026, 12, 19, 4),
    );
    await seam.refresh();
    var snap = seam.snapshot();
    expect(snap.sources.single.id, 'komunitas.satu');
    expect(
      snap.offlineStatus.failure,
      ManagedExtIndexFailure.rollbackRejected,
    );
    now = now.add(const Duration(minutes: 2));
    outcome = liveOutcome(
      sources: [source(id: 'komunitas.beda')],
      generatedAt: DateTime.utc(2026, 12, 19, 5),
    );
    await seam.refresh();
    snap = seam.snapshot();
    expect(snap.sources.single.id, 'komunitas.satu');
    // Segenerasi isi sama diterima (refresh sah).
    now = now.add(const Duration(minutes: 2));
    outcome = liveOutcome(
      generatedAt: DateTime.utc(2026, 12, 19, 5),
    );
    await seam.refresh();
    expect(
      seam.snapshot().indexState,
      ManagedExtensionsTvIndexState.ready,
    );
  });

  test('cache/bawaan tampil offline, bukan diklaim live',
      () async {
    final seam = ManagedExtensionsFetchCatalogSource(
      fetch: () async => ManagedExtensionsFetchOutcome(
        sources: [source()],
        provenance: ManagedExtIndexProvenance.cache,
        failure: ManagedExtensionsFetchFailure.network,
        indexGeneratedAt: DateTime.utc(2026, 12, 18, 5),
        retryAt: DateTime.utc(2026, 12, 19, 7),
      ),
      gateReader: () => openGate,
    );
    await seam.refresh();
    final snap = seam.snapshot();
    expect(
      snap.indexState,
      ManagedExtensionsTvIndexState.offline,
    );
    expect(
      snap.offlineStatus.provenance,
      ManagedExtIndexProvenance.cache,
    );
    expect(snap.offlineStatus.isLive, isFalse);
  });

  test('belum terkonfigurasi: kosong jujur, bukan semua-gagal',
      () async {
    final seam = ManagedExtensionsFetchCatalogSource(
      fetch: () async => const ManagedExtensionsFetchOutcome(
        failure: ManagedExtensionsFetchFailure.notConfigured,
      ),
      gateReader: () => openGate,
    );
    await seam.refresh();
    final snap = seam.snapshot();
    expect(snap.sources, isEmpty);
    expect(
      snap.indexState,
      ManagedExtensionsTvIndexState.notPublished,
    );
    expect(snap.onRetryIndex, isNull);
  });

  test('seam melempar: status jaringan jujur tanpa pesan mentah',
      () async {
    final seam = ManagedExtensionsFetchCatalogSource(
      fetch: () async => throw StateError('https://rahasia'),
      gateReader: () => openGate,
    );
    await seam.refresh();
    final snap = seam.snapshot();
    expect(snap.offlineStatus.allFailed, isTrue);
    expect(
      snap.offlineStatus.failure,
      ManagedExtIndexFailure.network,
    );
  });

  test(
      'pasang komunitas: resmi/non-manual/offline tidak diteruskan',
      () async {
    final installed = <String>[];
    var outcome = liveOutcome(
      sources: [
        source(),
        source(id: 'resmi.satu', official: true),
      ],
    );
    final seam = ManagedExtensionsFetchCatalogSource(
      fetch: () async => outcome,
      gateReader: () => openGate,
      onInstallCommunity: (s) => installed.add(s.id),
    );
    await seam.refresh();
    final snap = seam.snapshot();
    snap.onInstallCommunity!(snap.sources[0]);
    snap.onInstallCommunity!(snap.sources[1]);
    expect(installed, ['komunitas.satu']);
    // Sesudah gagal refresh (offline), pasang dijeda.
    outcome = const ManagedExtensionsFetchOutcome(
      failure: ManagedExtensionsFetchFailure.network,
    );
    await seam.refresh();
    seam.snapshot().onInstallCommunity!(source());
    expect(installed, ['komunitas.satu']);
  });

  test('clear membuang hasil fetch yang masih berjalan',
      () async {
    final completer =
        Completer<ManagedExtensionsFetchOutcome>();
    final seam = ManagedExtensionsFetchCatalogSource(
      fetch: () => completer.future,
      gateReader: () => openGate,
    );
    final refreshing = seam.refresh();
    seam.clear();
    completer.complete(liveOutcome());
    await refreshing;
    expect(seam.snapshot().sources, isEmpty);
    expect(
      seam.snapshot().indexState,
      ManagedExtensionsTvIndexState.notPublished,
    );
  });

  test('tanpa callback install/toggle: snapshot tidak menjanjikan',
      () async {
    final seam = ManagedExtensionsFetchCatalogSource(
      fetch: () async => liveOutcome(),
      gateReader: () => openGate,
    );
    await seam.refresh();
    final snap = seam.snapshot();
    expect(snap.onInstallCommunity, isNull);
    expect(snap.onToggleEnabled, isNull);
    expect(snap.onRetryIndex, isNotNull);
  });

  test('katalog live + kegagalan refresh tetap tampil ready',
      () async {
    final seam = ManagedExtensionsFetchCatalogSource(
      fetch: () async => ManagedExtensionsFetchOutcome(
        sources: [source()],
        provenance: ManagedExtIndexProvenance.liveMirror,
        failure: ManagedExtensionsFetchFailure.network,
        indexGeneratedAt: DateTime.utc(2026, 12, 19, 5),
        retryAt: DateTime.utc(2026, 12, 19, 7),
      ),
      gateReader: () => openGate,
    );
    await seam.refresh();
    final snap = sanitizeManagedExtensionsTvSnapshot(
      seam.snapshot(),
    );
    expect(snap.sources, hasLength(1));
    expect(snap.indexState, ManagedExtensionsTvIndexState.ready);
    expect(snap.offlineStatus.allFailed, isFalse);
  });

  test('kegagalan tanpa retryAt diberi lantai backoff 1 menit',
      () async {
    var fetches = 0;
    final seam = ManagedExtensionsFetchCatalogSource(
      fetch: () async {
        fetches++;
        throw StateError('jaringan');
      },
      gateReader: () => openGate,
      now: () => DateTime.utc(2026, 12, 19, 6),
    );
    await seam.refresh();
    await seam.refresh();
    expect(fetches, 1);
    expect(
      seam.snapshot().offlineStatus.retryAt,
      DateTime.utc(2026, 12, 19, 6, 1),
    );
  });

  test('kandidat melebihi cap tidak menimpa katalog bagus',
      () async {
    var outcome = liveOutcome();
    final seam = ManagedExtensionsFetchCatalogSource(
      fetch: () async => outcome,
      gateReader: () => openGate,
    );
    await seam.refresh();
    outcome = liveOutcome(
      sources: [
        for (var i = 0; i <= managedExtensionsTvMaxSources; i++)
          source(id: 'komunitas.$i'),
      ],
      generatedAt: DateTime.utc(2026, 12, 19, 6),
    );
    await seam.refresh();
    final snap = seam.snapshot();
    expect(snap.sources.single.id, 'komunitas.satu');
    expect(
      snap.offlineStatus.failure,
      ManagedExtIndexFailure.invalidIndex,
    );
  });

  test('pasang palsu/NSFW tanpa toggle tidak diteruskan',
      () async {
    final installed = <String>[];
    final seam = ManagedExtensionsFetchCatalogSource(
      fetch: () async => liveOutcome(),
      gateReader: () => openGate,
      onInstallCommunity: (s) => installed.add(s.id),
    );
    await seam.refresh();
    final install = seam.snapshot().onInstallCommunity!;
    install(source(id: 'komunitas.palsu'));
    install(
      HutatsuPluginExtCatalogPlanSource(
        id: 'komunitas.satu',
        siteId: 'komunitas.satu',
        label: 'Dewasa',
        indexUrl: 'https://example.org/x.json',
        categories: const {
          HutatsuPluginExtCatalogCategory.anime,
        },
        languages: const ['id'],
        trustLabel:
            HutatsuPluginExtCatalogTrustLabel.unverifiedCommunity,
        nsfw: true,
        autoManaged: false,
        autoUpdate: false,
        manualInstallOnly: true,
      ),
    );
    expect(installed, isEmpty);
  });
}
