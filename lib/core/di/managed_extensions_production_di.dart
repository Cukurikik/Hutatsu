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
import '../../features/sources/managed_extensions_index_signature.dart';
import '../../features/sources/managed_extensions_production_fetcher.dart';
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
  ManagedExtensionsTvGate Function()? gateReader,
  DateTime Function()? now,
  List<ManagedExtensionsIndexPin> pins =
      managedExtensionsIndexPinnedKeys,
  ManagedExtensionsBootSchedule? schedule,
  Duration initialDelay = const Duration(seconds: 2),
  GetIt? locator,
}) {
  final fetcher = ManagedExtensionsProductionFetcher(
    resolver: resolver,
    transport: transport,
    cacheRead: cacheRead,
    cacheWrite: cacheWrite,
    bundledRead: bundledRead,
    gateReader: gateReader,
    now: now,
    pins: pins,
  );
  return registerManagedExtensionsProductionBootFetch(
    fetch: fetcher.call,
    gateReader: gateReader,
    now: now,
    schedule: schedule,
    initialDelay: initialDelay,
    locator: locator,
  );
}
