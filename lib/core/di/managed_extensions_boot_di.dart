/// Registrasi + start boot fetcher Ekstensi
/// Terkelola.
///
/// Semua registrasi GetIt hidup di `lib/core/di/`
/// (kontrak inventaris injector_test), jadi fungsi
/// registrasi boot fetcher ada di sini, sedangkan
/// penjadwalnya di
/// `features/sources/managed_extensions_boot_fetcher.dart`.
///
/// Boot tidak pernah terblokir: fungsi ini sinkron,
/// hanya mendaftarkan penjadwal dan menjadwalkan
/// percobaan pertama sesudah jeda awal. Ia tidak
/// meng-await fetch, tidak mengubah gerbang
/// Retry/Lanjutkan splash, dan tidak memasang
/// ekstensi apa pun (komunitas tidak pernah
/// terpasang otomatis dari boot fetch).
///
/// Seam fetch produksi (rantai primary → mirror →
/// cache → bawaan, verifikasi tanda tangan/hash,
/// anti-rollback, cap, 429) didaftarkan adapter
/// merge lewat `registerManagedExtensionsFetchSeam`.
/// Selama seam itu belum terdaftar, fungsi ini
/// mengembalikan null dan katalog tetap kosong
/// jujur "index belum diterbitkan" — bukan klaim
/// live, dan index v2 tidak diklaim live sebelum
/// diterbitkan.
library;

import 'package:get_it/get_it.dart';

import '../../features/sources/managed_extensions_boot_fetcher.dart';
import '../../features/sources/managed_extensions_fetch_registration.dart';
import '../../features/sources/managed_extensions_tv_screen.dart';
import '../../features/sources/managed_extensions_tv_wiring.dart';
import '../profiles/viewer_profile.dart';
import 'injector.dart';

/// Daftarkan (sekali) dan mulai boot fetcher di
/// atas seam fetch terdaftar. Idempoten: panggilan
/// berikutnya mengembalikan instance yang sama dan
/// memastikan penjadwal berjalan (boot ulang).
///
/// Mengembalikan null — tanpa mendaftarkan apa pun —
/// bila seam katalog belum terdaftar atau bukan
/// seam fetch (penulis/ronde lain): boot fetch
/// tidak mengarang fetcher sendiri.
ManagedExtensionsBootFetcher?
    startManagedExtensionsBootFetch({
  ManagedExtensionsTvGate Function()? gateReader,
  DateTime Function()? now,
  ManagedExtensionsBootSchedule? schedule,
  Duration initialDelay = const Duration(seconds: 2),
  GetIt? locator,
}) {
  final getIt = locator ?? sl;
  if (getIt.isRegistered<ManagedExtensionsBootFetcher>()) {
    final existing = getIt<ManagedExtensionsBootFetcher>();
    existing.start();
    return existing;
  }
  if (!getIt.isRegistered<ManagedExtensionsTvCatalogSource>()) {
    return null;
  }
  final source = getIt<ManagedExtensionsTvCatalogSource>();
  if (source is! ManagedExtensionsFetchCatalogSource) {
    return null;
  }
  final fetcher = ManagedExtensionsBootFetcher(
    source: source,
    gateReader: gateReader,
    now: now,
    schedule: schedule,
    initialDelay: initialDelay,
  );
  getIt.registerSingleton<ManagedExtensionsBootFetcher>(
    fetcher,
  );
  // Profil selesai dimuat/berpindah sesudah boot:
  // penjadwal yang menunggu gerbang mengecek segera
  // (tetap lewat timer, nol fetch sinkron). Listener
  // hanya memberi tahu; gerbang tetap diperiksa
  // penjadwal + seam sebelum fetch apa pun, dan
  // purge cache profil bukan wilayah ronde ini.
  if (getIt.isRegistered<ViewerProfileStore>()) {
    getIt<ViewerProfileStore>().contextRevision.addListener(
      fetcher.notifyProfileMaybeLoaded,
    );
  }
  fetcher.start();
  return fetcher;
}

/// Hentikan boot fetcher terdaftar (dispose
/// aplikasi). Tidak terdaftar = tidak ada yang
/// dilakukan; tidak pernah melempar ke jalur
/// dispose.
void stopManagedExtensionsBootFetch({GetIt? locator}) {
  final getIt = locator ?? sl;
  if (!getIt.isRegistered<ManagedExtensionsBootFetcher>()) {
    return;
  }
  try {
    getIt<ManagedExtensionsBootFetcher>().stop();
  } catch (_) {
    // Dispose tidak boleh gagal karena penjadwal.
  }
}
