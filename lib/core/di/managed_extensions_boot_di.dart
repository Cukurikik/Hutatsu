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
/// lewat [registerManagedExtensionsProductionBootFetch]
/// dan dikonsumsi init aplikasi lewat
/// [initManagedExtensionsBootFetchAdapter] (akhir
/// `initDependencies` + boot sesudah profil
/// termuat): seam terdaftar DAN boot fetch hidup,
/// termasuk bila registrasi terjadi sesudah
/// panggilan boot (boot yang lebih dulu melihat
/// keadaan belum terkonfigurasi tidak lagi membuat
/// refresh latar mati diam-diam). Selama rantai
/// produksi belum diserahkan, init no-op jujur dan
/// katalog tetap kosong "index belum diterbitkan"
/// — bukan fetch karangan, bukan klaim live, dan
/// index v2 tidak diklaim live sebelum diterbitkan.
/// Nol API key/account ID di aplikasi: adapter
/// hanya menerima callback fetch publik dari
/// rantai produksi.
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
    // Penjadwal yang lahir sebelum ViewerProfileStore
    // terdaftar mendapat listener-nya di sini.
    _attachProfileListener(getIt, existing);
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
  _attachProfileListener(getIt, fetcher);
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

/// Keadaan jujur satu panggilan init adapter boot
/// fetch. Tertutup: tidak ada pesan mentah/URL.
enum ManagedExtensionsBootFetchInitStatus {
  /// Seam fetch terdaftar dan penjadwal boot
  /// terjadwal; percobaan pertama berjalan di latar
  /// sesudah jeda awal + gerbang profil terbuka.
  started,

  /// Rantai fetch/cache produksi belum diserahkan
  /// ke aplikasi (belum merge/terdaftar): init
  /// no-op fail-closed, tidak mendaftarkan apa pun,
  /// katalog tetap kosong jujur "index belum
  /// diterbitkan". Registrasi produksi sesudahnya
  /// tetap bisa menghidupkan boot fetch — init
  /// kosong tidak memasang placeholder yang
  /// menghalangi adapter produksi.
  notConfigured,

  /// Sumber katalog non-fetch penulis/ronde lain
  /// sudah terdaftar: init tidak membajaknya dan
  /// callback fetch produksi tidak dipanggil.
  blockedByExistingSource,

  /// Seam fetch terdaftar (bisa di-refresh hub/UI)
  /// tetapi penjadwal boot gagal terjadwal;
  /// dilaporkan apa adanya, tidak diklaim berjalan
  /// dan tidak menjatuhkan init/boot.
  schedulerFailed,
}

/// Rantai fetch/cache produksi yang diserahkan
/// adapter merge ke init aplikasi: callback fetch
/// index terverifikasi (primary → mirror → cache
/// terakhir bagus → bawaan, verifikasi
/// tanda tangan/hash, anti-rollback, cap, 429)
/// plus callback pasang/toggle milik host.
///
/// Nol API key/account ID di sini: hanya callback
/// publik rantai produksi. Kode arbitrer tidak
/// dijalankan lapisan ini; komunitas tidak pernah
/// terpasang otomatis dari boot fetch.
class ManagedExtensionsProductionBootFetch {
  const ManagedExtensionsProductionBootFetch({
    required this.fetch,
    this.onInstallCommunity,
    this.onToggleEnabled,
  });

  /// Seam fetch index produksi terverifikasi.
  final ManagedExtensionsIndexFetch fetch;

  /// Pasang komunitas manual (pilihan eksplisit
  /// user + konfirmasi layar), bukan jalur boot.
  final void Function(HutatsuPluginExtCatalogPlanSource source)?
      onInstallCommunity;

  /// Toggle aktif/nonaktif sumber katalog.
  final void Function(
    HutatsuPluginExtCatalogPlanSource source,
    bool enable,
  )?
      onToggleEnabled;
}

/// Hasil jujur init adapter boot fetch.
class ManagedExtensionsBootFetchInitResult {
  const ManagedExtensionsBootFetchInitResult({
    required this.status,
    this.adapterResult,
    this.productionRegisteredNow = false,
  });

  final ManagedExtensionsBootFetchInitStatus status;

  /// Hasil adapter bila seam fetch terlibat;
  /// null pada no-op belum terkonfigurasi dan
  /// sumber non-fetch yang menghalangi.
  final ManagedExtensionsBootFetchAdapterResult?
      adapterResult;

  /// True hanya bila panggilan ini yang
  /// mendaftarkan rantai produksi. Registrasi
  /// produksi kedua tidak diadopsi diam-diam:
  /// fetch pertama yang tetap hidup.
  final bool productionRegisteredNow;

  /// Penjadwal boot benar-benar terjadwal.
  bool get bootStarted =>
      status ==
      ManagedExtensionsBootFetchInitStatus.started;

  /// Index belum diterbitkan ke aplikasi ini:
  /// katalog kosong jujur, bukan klaim live.
  bool get indexNotPublished =>
      status ==
      ManagedExtensionsBootFetchInitStatus.notConfigured;
}

/// Listener profil yang sudah dipasang per
/// penjadwal, supaya init/boot berulang tidak
/// menumpuk listener dan penjadwal yang lahir
/// sebelum [ViewerProfileStore] terdaftar tetap
/// mendapat listener pada panggilan init/boot
/// berikutnya (sesudah profil termuat).
final Expando<bool> _profileListenerAttached =
    Expando<bool>('managedExtensionsBootProfileListener');

void _attachProfileListener(
  GetIt getIt,
  ManagedExtensionsBootFetcher fetcher,
) {
  if (_profileListenerAttached[fetcher] ?? false) return;
  if (!getIt.isRegistered<ViewerProfileStore>()) return;
  getIt<ViewerProfileStore>().contextRevision.addListener(
    fetcher.notifyProfileMaybeLoaded,
  );
  _profileListenerAttached[fetcher] = true;
}

/// Init adapter boot fetch: dipanggil init aplikasi
/// (akhir `initDependencies`) DAN boot sesudah
/// profil termuat (`hutatsu_app.dart`), sinkron,
/// tidak pernah melempar, tidak pernah menunggu
/// fetch. Urutan terhadap registrasi produksi
/// tidak rapuh:
///
/// - rantai produksi sudah terdaftar lewat
///   [registerManagedExtensionsProductionBootFetch]
///   → seam fetch didaftarkan dan penjadwal boot
///   dihidupkan; percobaan pertama lewat timer
///   jeda awal di belakang gerbang
///   Kids/incognito/identitas fail-closed, jadi
///   init/boot/UI pertama tidak ditunda dan
///   ketukan Retry/Lanjutkan splash tidak berubah
///   (nol timeout auto-Continue baru);
/// - seam fetch sudah terdaftar (adapter langsung
///   lebih dulu) → penjadwal yang sama dipastikan
///   berjalan, idempoten;
/// - rantai produksi belum ada di branch/build ini
///   → no-op jujur [ManagedExtensionsBootFetchInitStatus
///   .notConfigured] tanpa mendaftarkan placeholder:
///   katalog tetap "index belum diterbitkan",
///   bukan fetch karangan dan bukan klaim live,
///   dan registrasi produksi sesudah init tetap
///   menghidupkan refresh boot;
/// - sumber katalog non-fetch sudah terdaftar →
///   tidak dibajak, fetch produksi nol panggilan.
///
/// Status gagal/429/`retryAt` tetap milik snapshot
/// seam + penjadwal: kegagalan tampil jujur dengan
/// jadwal retry, bukan layar kosong.
ManagedExtensionsBootFetchInitResult
    initManagedExtensionsBootFetchAdapter({
  ManagedExtensionsTvGate Function()? gateReader,
  DateTime Function()? now,
  ManagedExtensionsBootSchedule? schedule,
  Duration initialDelay = const Duration(seconds: 2),
  GetIt? locator,
}) {
  final getIt = locator ?? sl;
  try {
    if (getIt
        .isRegistered<ManagedExtensionsTvCatalogSource>()) {
      final existing =
          getIt<ManagedExtensionsTvCatalogSource>();
      if (existing
          is! ManagedExtensionsFetchCatalogSource) {
        return const ManagedExtensionsBootFetchInitResult(
          status: ManagedExtensionsBootFetchInitStatus
              .blockedByExistingSource,
        );
      }
      final fetcher = startManagedExtensionsBootFetch(
        gateReader: gateReader,
        now: now,
        schedule: schedule,
        initialDelay: initialDelay,
        locator: getIt,
      );
      if (fetcher != null) {
        _attachProfileListener(getIt, fetcher);
      }
      final adapterResult =
          ManagedExtensionsBootFetchAdapterResult(
        source: existing,
        fetcher: fetcher,
        seamRegisteredNow: false,
      );
      return ManagedExtensionsBootFetchInitResult(
        status: adapterResult.bootStarted
            ? ManagedExtensionsBootFetchInitStatus.started
            : ManagedExtensionsBootFetchInitStatus
                .schedulerFailed,
        adapterResult: adapterResult,
      );
    }
    if (getIt.isRegistered<ManagedExtensionsBootFetcher>()) {
      // Penjadwal sudah hidup tanpa sumber katalog
      // terdaftar (keadaan tak lazim): pastikan
      // berjalan, jangan laporkan belum terbit.
      final fetcher = startManagedExtensionsBootFetch(
        gateReader: gateReader,
        now: now,
        schedule: schedule,
        initialDelay: initialDelay,
        locator: getIt,
      );
      final started = fetcher != null &&
          fetcher.state !=
              ManagedExtensionsBootFetchState.idle &&
          fetcher.state !=
              ManagedExtensionsBootFetchState.stopped;
      return ManagedExtensionsBootFetchInitResult(
        status: started
            ? ManagedExtensionsBootFetchInitStatus.started
            : ManagedExtensionsBootFetchInitStatus
                .schedulerFailed,
      );
    }
    if (!getIt.isRegistered<
        ManagedExtensionsProductionBootFetch>()) {
      return const ManagedExtensionsBootFetchInitResult(
        status: ManagedExtensionsBootFetchInitStatus
            .notConfigured,
      );
    }
    final production =
        getIt<ManagedExtensionsProductionBootFetch>();
    final adapterResult =
        registerManagedExtensionsBootFetchAdapter(
      fetch: production.fetch,
      gateReader: gateReader,
      onInstallCommunity: production.onInstallCommunity,
      onToggleEnabled: production.onToggleEnabled,
      now: now,
      schedule: schedule,
      initialDelay: initialDelay,
      locator: getIt,
    );
    if (adapterResult == null) {
      return const ManagedExtensionsBootFetchInitResult(
        status: ManagedExtensionsBootFetchInitStatus
            .blockedByExistingSource,
      );
    }
    final fetcher = adapterResult.fetcher;
    if (fetcher != null) {
      _attachProfileListener(getIt, fetcher);
    }
    return ManagedExtensionsBootFetchInitResult(
      status: adapterResult.bootStarted
          ? ManagedExtensionsBootFetchInitStatus.started
          : ManagedExtensionsBootFetchInitStatus
              .schedulerFailed,
      adapterResult: adapterResult,
    );
  } catch (_) {
    // Init/boot tidak boleh jatuh karena penjadwal
    // ekstensi; kegagalan dilaporkan jujur.
    return const ManagedExtensionsBootFetchInitResult(
      status: ManagedExtensionsBootFetchInitStatus
          .schedulerFailed,
    );
  }
}

/// Serahkan rantai fetch/cache produksi ke init
/// aplikasi: SATU panggilan adapter merge (di
/// `initDependencies` sebelum init adapter di
/// akhir, atau kapan pun sesudah boot). Mendaftarkan
/// holder produksi lalu langsung menjalankan init
/// adapter, jadi registrasi sesudah panggilan
/// boot/init yang lebih dulu melihat keadaan
/// belum terkonfigurasi tetap menghidupkan refresh
/// latar — tidak menunggu boot berikutnya.
///
/// Registrasi pertama yang hidup: panggilan kedua
/// tidak menimpa fetch/callback pertama diam-diam
/// dan hasilnya menandai
/// [ManagedExtensionsBootFetchInitResult
/// .productionRegisteredNow] false. Registrasi
/// sendiri nol fetch sinkron.
ManagedExtensionsBootFetchInitResult
    registerManagedExtensionsProductionBootFetch({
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
  var registeredNow = false;
  try {
    if (!getIt.isRegistered<
        ManagedExtensionsProductionBootFetch>()) {
      getIt.registerSingleton<
          ManagedExtensionsProductionBootFetch>(
        ManagedExtensionsProductionBootFetch(
          fetch: fetch,
          onInstallCommunity: onInstallCommunity,
          onToggleEnabled: onToggleEnabled,
        ),
      );
      registeredNow = true;
    }
  } catch (_) {
    return const ManagedExtensionsBootFetchInitResult(
      status: ManagedExtensionsBootFetchInitStatus
          .schedulerFailed,
    );
  }
  final result = initManagedExtensionsBootFetchAdapter(
    gateReader: gateReader,
    now: now,
    schedule: schedule,
    initialDelay: initialDelay,
    locator: getIt,
  );
  return ManagedExtensionsBootFetchInitResult(
    status: result.status,
    adapterResult: result.adapterResult,
    productionRegisteredNow: registeredNow,
  );
}
