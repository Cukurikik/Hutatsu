/// Registrasi fetcher produksi Ekstensi Terkelola:
/// tepat satu panggilan adapter di akhir
/// `initDependencies` menyerahkan fetcher produksi
/// (rantai origin publik R2 → cache terakhir bagus →
/// index bawaan, lihat
/// `managed_extensions_production_fetcher.dart`) ke
/// [registerManagedExtensionsProductionBootFetch],
/// yang mendaftarkan seam katalog + menghidupkan
/// penjadwal boot fetch non-blocking.
///
/// Registrasi sendiri nol fetch sinkron: percobaan
/// pertama lewat timer jeda awal penjadwal di
/// belakang gerbang Kids/incognito/identitas
/// fail-closed, jadi init/boot/UI pertama tidak
/// ditunda, ketukan Retry/Lanjutkan splash tetap,
/// dan tidak ada timeout auto-Continue baru.
///
/// Langkah purge tambahan wilayah lain
/// (store/consent, cache umum) diserahkan lewat
/// [additionalPurgeSteps] dan terdaftar ke satu
/// koordinator transisi yang sama sebelum listener
/// profil dipasang; duplikat nama ditolak pertama
/// menang dan terlihat di
/// `coordinator.rejectedStepNames`/
/// `registeredStepNames`. Bila koordinator produksi
/// sudah hidup dari registrasi sebelumnya, langkah
/// tambahan didaftarkan ke koordinator itu
/// (registrasi terlambat menutup gerbang sinkron +
/// purge ulang), bukan koordinator kedua. Tanpa
/// koordinator hidup langkah tidak diadopsi diam-
/// diam: periksa `registeredStepNames` sesudah
/// registrasi.
///
/// Idempoten dan tidak menimpa diam-diam: holder
/// produksi/seam fetch yang sudah terdaftar lebih
/// dulu (adapter merge lain) tetap yang hidup;
/// hasil menandai `productionRegisteredNow: false`
/// dan fetcher panggilan ini tidak diadopsi.
/// Sumber katalog non-fetch penulis lain tidak
/// dibajak. Komunitas nol pasang otomatis: tidak
/// ada callback pasang/toggle yang didaftarkan di
/// sini. Nol API key/account ID di aplikasi.
///
/// Kejujuran live: deploy/publish index R2 belum
/// diklaim live dari branch ini; pin kunci publik
/// produksi masih kosong (kunci penandatangan owner
/// belum ada) sehingga kandidat jaringan/cache
/// fail-closed ditolak verifier Ed25519 sampai pin
/// diisi owner/pipeline, dan yang tampil hanya
/// katalog bawaan offline jujur atau status gagal +
/// retry. Index live v1 wajib republish sebelum
/// 2027-01-17 07:17 UTC; v2 tidak diklaim live.
library;

import 'package:get_it/get_it.dart';

import '../../features/sources/managed_extensions_boot_fetcher.dart';
import '../../features/sources/managed_extensions_fetch_registration.dart';
import '../../features/sources/managed_extensions_index_signature.dart';
import '../../features/sources/managed_extensions_production_fetcher.dart';
import '../../features/sources/managed_extensions_profile_purge.dart';
import '../../features/sources/managed_extensions_transport_cache.dart';
import '../../features/sources/managed_extensions_tv_screen.dart';
import '../public_assets/public_asset_resolver.dart';
import 'managed_extensions_boot_di.dart';

/// Daftarkan fetcher produksi ke init aplikasi.
/// Parameter seam hanya untuk test; produksi
/// memakai bawaan fetcher (resolver publik,
/// transport HTTP tanpa redirect/kredensial, cache
/// device-local, asset bawaan, gerbang profil nyata).
ManagedExtensionsBootFetchInitResult
registerManagedExtensionsProductionFetcher({
  PublicAssetResolver resolver = const PublicAssetResolver(),
  ManagedExtensionsIndexTransport? transport,
  ManagedExtensionsIndexCacheRead? cacheRead,
  ManagedExtensionsIndexCacheWrite? cacheWrite,
  ManagedExtensionsIndexBundledRead? bundledRead,
  ManagedExtensionsIndexCachePurge? cachePurge,
  ManagedExtensionsTvGate Function()? gateReader,
  DateTime Function()? now,
  List<ManagedExtensionsIndexPin> pins =
      managedExtensionsIndexPinnedKeys,
  ManagedExtensionsBootSchedule? schedule,
  Duration initialDelay = const Duration(seconds: 2),
  GetIt? locator,
  List<ManagedExtensionsPurgeStep>
  additionalPurgeSteps = const [],
}) {
  // Gerbang bawaan dilipat gerbang purge jalur
  // profil: selama purge transisi pending/gagal,
  // fetcher + sumber katalog + penjadwal boot
  // tertutup fail-closed di atas gerbang
  // Kids/incognito/identitas.
  final effectiveGateReader =
      gateReader ?? managedExtensionsGateWithProfilePurge;
  final fetcher = ManagedExtensionsProductionFetcher(
    resolver: resolver,
    transport: transport,
    cacheRead: cacheRead,
    cacheWrite: cacheWrite,
    bundledRead: bundledRead,
    cachePurge: cachePurge,
    gateReader: effectiveGateReader,
    now: now,
    pins: pins,
  );
  final result = registerManagedExtensionsProductionBootFetch(
    fetch: fetcher.call,
    gateReader: effectiveGateReader,
    now: now,
    schedule: schedule,
    initialDelay: initialDelay,
    locator: locator,
  );
  if (result.productionRegisteredNow) {
    _installProfilePurge(
      fetcher: fetcher,
      gateReader: effectiveGateReader,
      pins: pins,
      source: result.adapterResult?.source,
      bootFetcher: result.adapterResult?.fetcher,
      additionalPurgeSteps: additionalPurgeSteps,
    );
  } else {
    // Satu pemilik transisi yang sudah hidup
    // menerima langkah tambahan; registrasi
    // terlambat fail-closed (gerbang tutup +
    // purge ulang) di dalam registerStep.
    for (final step in additionalPurgeSteps) {
      registerManagedExtensionsProductionPurgeStep(
        step,
      );
    }
  }
  return result;
}

/// Pasang koordinator purge jalur profil di atas
/// instance yang benar-benar hidup: satu seam
/// transport/cache paket produksi (merge memakai
/// seam ini untuk pipeline/loader, bukan instance
/// kedua), fetcher index, snapshot sumber katalog
/// (clear sinkron), dan timer boot. Listener
/// dipasang ke jalur profil nyata (ganti profil/
/// logout/flip Kids lewat contextRevision,
/// cold-start lewat identityRevision, hapus profil
/// lewat revisi daftar, incognito masuk/keluar).
/// Registrasi kedua tidak menimpa koordinator
/// pertama, sejalan holder produksi.
void _installProfilePurge({
  required ManagedExtensionsProductionFetcher fetcher,
  required ManagedExtensionsTvGate Function() gateReader,
  required List<ManagedExtensionsIndexPin> pins,
  required ManagedExtensionsFetchCatalogSource? source,
  required ManagedExtensionsBootFetcher? bootFetcher,
  required List<ManagedExtensionsPurgeStep>
  additionalPurgeSteps,
}) {
  final seam = ManagedExtensionsTransportCacheSeam(
    gateReader: gateReader,
    pins: pins,
  );
  final coordinator =
      ManagedExtensionsProfilePurgeCoordinator(
        identityReader:
            managedExtensionsProductionProfileIdentity,
        syncClears: [
          if (source != null) source.clear,
        ],
        steps: [
          ManagedExtensionsPurgeStep(
            name: 'fetcher-index',
            priority: ManagedExtensionsPurgePriorities
                .fetcherIndex,
            run: (oldScope, next) => fetcher.purge(),
          ),
          ManagedExtensionsPurgeStep(
            name: 'package-cache',
            priority: ManagedExtensionsPurgePriorities
                .packageCache,
            run: (oldScope, next) {
              if (oldScope != null) {
                return seam.purgeProfileScope(oldScope);
              }
              // Scope lama tak diketahui: cold-start
              // gated purge semua; cold-start dewasa
              // bersihkan scope sesi sebelumnya saja,
              // cache profil aktif sendiri tetap.
              final keep = next.scope;
              if (next.gated || keep == null) {
                return seam.purgeAllProfiles();
              }
              return seam.purgeAllExcept(keep);
            },
          ),
          // Langkah tambahan terdaftar sebelum
          // listener dipasang: tepat waktu, ikut
          // transisi pertama, urutan prioritas/nama.
          ...additionalPurgeSteps,
          ManagedExtensionsPurgeStep(
            name: 'boot-timer',
            priority: ManagedExtensionsPurgePriorities
                .bootTimer,
            run: (oldScope, next) async {
              bootFetcher?.onProfilePurge();
            },
          ),
        ],
      );
  ManagedExtensionsProfilePurgeCoordinator.production
      ?.detach();
  ManagedExtensionsProfilePurgeCoordinator.production =
      coordinator;
  coordinator.transportCacheSeam = seam;
  coordinator.attachProductionListeners();
}
