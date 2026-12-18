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
/// anti-rollback, cap, 429) diserahkan adapter merge
/// lewat [registerManagedExtensionsBootFetchAdapter]:
/// satu panggilan mendaftarkan seam DAN menghidupkan
/// boot fetch, termasuk bila registrasi terjadi
/// sesudah panggilan boot (boot yang lebih dulu
/// melihat seam kosong tidak lagi membuat refresh
/// latar mati diam-diam). Selama adapter itu belum
/// dipanggil dengan fetcher produksi, katalog tetap
/// kosong jujur "index belum diterbitkan" — bukan
/// klaim live, dan index v2 tidak diklaim live
/// sebelum diterbitkan. Nol API key/account ID di
/// aplikasi: adapter hanya menerima callback fetch
/// publik dari rantai produksi.
library;

import 'package:get_it/get_it.dart';

import '../../features/sources/managed_extensions_boot_fetcher.dart';
import '../../features/sources/managed_extensions_fetch_registration.dart';
import '../../features/sources/managed_extensions_tv_screen.dart';
import '../../features/sources/managed_extensions_tv_wiring.dart';
import '../hutatsu_plugin/hutatsu_plugin.dart';
import '../profiles/viewer_profile.dart';
import 'injector.dart';
import 'managed_extensions_fetch_di.dart';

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
    existing.start(schedule: schedule);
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

/// Hasil jujur satu panggilan adapter boot fetch.
///
/// [seamRegisteredNow] membedakan seam yang baru
/// didaftarkan panggilan ini dari seam fetch yang
/// sudah terdaftar lebih dulu: pada kasus kedua
/// callback fetch/callback pasang yang diserahkan
/// panggilan ini TIDAK diadopsi (registrasi lama
/// tidak ditimpa diam-diam), dan pemanggil merge
/// wajib membaca bendera ini, bukan mengira
/// fetcher-nya yang hidup. [bootStarted] hanya true
/// bila penjadwal benar-benar terjadwal; penjadwal
/// yang gagal terjadwal dilaporkan apa adanya,
/// bukan diklaim berjalan.
class ManagedExtensionsBootFetchAdapterResult {
  const ManagedExtensionsBootFetchAdapterResult({
    required this.source,
    required this.fetcher,
    required this.seamRegisteredNow,
  });

  /// Sumber katalog seam fetch yang terdaftar.
  final ManagedExtensionsFetchCatalogSource source;

  /// Penjadwal boot fetch, atau null bila start
  /// tidak menghasilkan penjadwal.
  final ManagedExtensionsBootFetcher? fetcher;

  /// True hanya bila panggilan adapter ini yang
  /// mendaftarkan seam fetch.
  final bool seamRegisteredNow;

  /// Penjadwal hidup dan terjadwal (bukan idle/
  /// stopped tanpa timer).
  bool get bootStarted {
    final current = fetcher;
    if (current == null) return false;
    return current.state !=
            ManagedExtensionsBootFetchState.idle &&
        current.state !=
            ManagedExtensionsBootFetchState.stopped;
  }
}

/// Adapter boot fetch Ekstensi Terkelola: SATU
/// panggilan untuk adapter merge menyerahkan rantai
/// fetch/cache produksi — mendaftarkan seam fetch
/// lalu menghidupkan boot fetcher di atasnya.
///
/// Urutan tidak lagi rapuh terhadap boot: bila
/// panggilan boot lebih dulu dan melihat seam
/// kosong (no-op jujur), panggilan adapter ini
/// tetap menghidupkan refresh latar; bila adapter
/// lebih dulu (mis. di initDependencies), panggilan
/// boot berikutnya idempoten atas penjadwal yang
/// sama. Fetch pertama tetap lewat timer jeda awal
/// dan gerbang profil fail-closed penjadwal+seam:
/// registrasi adapter sendiri nol fetch sinkron,
/// boot/UI pertama tidak ditunda, komunitas tidak
/// pernah terpasang otomatis dari jalur ini.
///
/// Mengembalikan null — tanpa mendaftarkan atau
/// membajak apa pun, callback fetch tidak dipanggil
/// — bila sumber katalog yang sudah terdaftar
/// bukan seam fetch (penulis/ronde lain). Seam
/// fetch yang sudah terdaftar tidak ditimpa:
/// boot fetch dihidupkan di atasnya dan hasilnya
/// menandai [ManagedExtensionsBootFetchAdapterResult
/// .seamRegisteredNow] false.
ManagedExtensionsBootFetchAdapterResult?
    registerManagedExtensionsBootFetchAdapter({
  required ManagedExtensionsIndexFetch fetch,
  ManagedExtensionsTvGate Function()? gateReader,
  void Function(HutatsuPluginExtCatalogPlanSource source)?
      onInstallCommunity,
  void Function(
    HutatsuPluginExtCatalogPlanSource source,
    bool enable,
  )?
      onToggleEnabled,
  DateTime Function()? now,
  ManagedExtensionsBootSchedule? schedule,
  Duration initialDelay = const Duration(seconds: 2),
  GetIt? locator,
}) {
  final getIt = locator ?? sl;
  var seamRegisteredNow = false;
  ManagedExtensionsFetchCatalogSource source;
  if (getIt.isRegistered<ManagedExtensionsTvCatalogSource>()) {
    final existing =
        getIt<ManagedExtensionsTvCatalogSource>();
    if (existing is! ManagedExtensionsFetchCatalogSource) {
      return null;
    }
    source = existing;
  } else {
    final registered = registerManagedExtensionsFetchSeam(
      fetch: fetch,
      gateReader: gateReader,
      onInstallCommunity: onInstallCommunity,
      onToggleEnabled: onToggleEnabled,
      now: now,
      locator: getIt,
    );
    if (registered != null) {
      source = registered;
      seamRegisteredNow = true;
    } else if (getIt
        .isRegistered<ManagedExtensionsTvCatalogSource>()) {
      // Registrasi lain menang di antara cek dan
      // daftar (reentransi): hormati yang terdaftar,
      // jangan timpa.
      final existing =
          getIt<ManagedExtensionsTvCatalogSource>();
      if (existing
          is! ManagedExtensionsFetchCatalogSource) {
        return null;
      }
      source = existing;
    } else {
      return null;
    }
  }
  ManagedExtensionsBootFetcher? fetcher;
  try {
    fetcher = startManagedExtensionsBootFetch(
      gateReader: gateReader,
      now: now,
      schedule: schedule,
      initialDelay: initialDelay,
      locator: getIt,
    );
  } catch (_) {
    // Seam tetap terdaftar dan bisa di-refresh
    // hub/UI; kegagalan start penjadwal dilaporkan
    // lewat hasil (fetcher null/bootStarted false),
    // tidak menjatuhkan boot/registrasi.
    fetcher = null;
  }
  return ManagedExtensionsBootFetchAdapterResult(
    source: source,
    fetcher: fetcher,
    seamRegisteredNow: seamRegisteredNow,
  );
}
