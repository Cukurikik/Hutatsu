/// Rute hub interpreter deklaratif Ekstensi
/// Terkelola: sambungan hub sumber ke pemanggil UI
/// interpreter produksi.
///
/// Hub hanya menampilkan record install terverifikasi
/// yang diserahkan lapisan aplikasi (install manager/
/// index): resmi terkelola otomatis berlabel resmi,
/// komunitas hanya bila pilihan eksplisit pengguna
/// dan selalu berlabel belum terverifikasi. Rute ini
/// tidak memasang apa pun, tidak mengunduh, dan
/// tidak menjalankan kode ekstensi: ketukan entri
/// membuat [HutatsuDeclarativeUiCaller] di atas
/// factory host produksi
/// ([hutatsuProductionExecutorHost]) dan layar
/// katalog yang sudah PASS menampilkan hasilnya.
/// Kode pihak ketiga arbitrer (JS/Dart/native/DEX
/// komunitas) tetap tidak dijalankan; gerbang owner
/// Tahap 4 tidak dibuka.
///
/// Gate fail-closed berlapis sebelum nama entri
/// dirender: konteks profil segar diperiksa sebelum
/// loader record dipanggil (Kids/incognito/
/// identitas belum termuat = loader nol dipanggil,
/// nol nama tampil), diperiksa ulang sesudah loader
/// selesai (flip di tengah jalan membuang hasil),
/// dan diperiksa lagi saat caller dibuat. Entri
/// manifest NSFW hanya tampil dengan toggle 18+
/// eksplisit; komunitas tanpa pilihan eksplisit
/// tidak tampil sama sekali. Persetujuan kemampuan
/// sensitif tidak diberikan membabi buta: konteks
/// per-entri hanya menyetujui `networkFetch` bila
/// record aktif untuk profil DAN consent binding
/// cocok persis manifest-nya (gate host memverifikasi
/// binding yang sama sekali lagi sebelum fetch).
library;

import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import 'hutatsu_plugin_declarative_ui_caller.dart';
import 'hutatsu_plugin_executor_host.dart';
import 'hutatsu_plugin_production_interpreters.dart';

/// Cap record dipindai dari loader hub.
const int hutatsuDeclarativeHubMaxScanned = 1000;

/// Cap entri tampil di hub.
const int hutatsuDeclarativeHubMaxEntries = 200;

/// Loader record install terverifikasi dari lapisan
/// aplikasi. Bawaan produksi kosong jujur sampai
/// install manager/index merge menyerahkan record
/// nyata; hub tidak mengarang entri.
typedef HutatsuDeclarativeHubRecordsLoader
    = Future<List<HutatsuDeclarativeUiRecord>>
        Function();

/// Factory host per pemanggil; bawaan produksi,
/// test menyuntik transport fixture lewat sini.
typedef HutatsuDeclarativeHubHostFactory
    = HutatsuExecutorHost Function(
  HutatsuPluginGateContext Function() contextProvider,
);

enum HutatsuDeclarativeHubPhase {
  /// Gate tertutup: loader tidak dipanggil / hasil
  /// dibuang, nol nama entri diekspos.
  blocked,

  /// Gate terbuka, daftar entri tampil (boleh
  /// kosong jujur).
  ready,

  /// Loader melempar: gagal jujur, nol daftar
  /// karangan.
  failed,
}

/// Satu entri hub siap render: label jujur turunan
/// record, tanpa URL/query/kredensial.
class HutatsuDeclarativeHubEntry {
  const HutatsuDeclarativeHubEntry({
    required this.record,
    required this.quarantineActive,
  });

  final HutatsuDeclarativeUiRecord record;

  /// Karantina komunitas masih berjalan menurut jam
  /// dinding saat daftar dimuat. Entri tetap tampil
  /// berlabel, tetapi host menahan panggilan sampai
  /// karantina lewat (fail-closed di host).
  final bool quarantineActive;

  String get name => record.manifest.name;
  String get pluginId => record.manifest.id;
  bool get isCommunityUnverified =>
      record.isCommunityUnverified;
  bool get isNsfw => record.manifest.nsfw;
  bool get enabledForProfile =>
      record.enabledForProfile;

  /// Label provenance jujur untuk hub.
  String get provenanceLabel => isCommunityUnverified
      ? 'Belum terverifikasi'
      : 'Resmi · dikelola otomatis';

  /// Boleh diketuk membuka katalog: aktif untuk
  /// profil dan punya hook deklaratif yang bisa
  /// dipanggil. Nonaktif/tanpa hook tampil jujur
  /// tetapi tidak membuka apa pun.
  bool get tappable =>
      enabledForProfile &&
      record.callableHooks.isNotEmpty;

  /// Alasan tidak bisa dibuka, untuk label hub.
  String? get disabledReason {
    if (!enabledForProfile) {
      return 'Nonaktif untuk profil ini';
    }
    if (record.callableHooks.isEmpty) {
      return 'Tidak menyediakan katalog deklaratif';
    }
    if (quarantineActive) {
      return 'Dalam masa karantina';
    }
    return null;
  }
}

/// Hasil muat hub: fase + entri tampil + hitungan
/// jujur yang disembunyikan/dibuang.
class HutatsuDeclarativeHubResult {
  const HutatsuDeclarativeHubResult({
    required this.phase,
    this.entries = const [],
    this.hiddenCount = 0,
    this.duplicateCount = 0,
    this.truncated = false,
  });

  final HutatsuDeclarativeHubPhase phase;
  final List<HutatsuDeclarativeHubEntry> entries;

  /// Record disembunyikan gate/NSFW/komunitas
  /// non-eksplisit (nama tidak diekspos).
  final int hiddenCount;

  /// Record id sama sesudah yang pertama.
  final int duplicateCount;

  /// Loader melebihi cap pindai/tampil.
  final bool truncated;
}

/// Gate hub terbuka hanya bila identitas termuat,
/// bukan Kids, dan incognito mati.
bool hutatsuDeclarativeHubGateOpen(
  HutatsuPluginGateContext context,
) =>
    context.identityLoaded &&
    !context.isKids &&
    !context.isIncognito;

/// Saring record menjadi entri hub tampil menurut
/// konteks segar. Murni dan teruji terpisah dari
/// loader/navigasi.
HutatsuDeclarativeHubResult
    hutatsuDeclarativeHubVisibleEntries(
  List<HutatsuDeclarativeUiRecord> records,
  HutatsuPluginGateContext context, {
  required int nowWallClockMs,
}) {
  if (!hutatsuDeclarativeHubGateOpen(context)) {
    return HutatsuDeclarativeHubResult(
      phase: HutatsuDeclarativeHubPhase.blocked,
      hiddenCount: records.length,
    );
  }
  var hidden = 0;
  var duplicates = 0;
  var truncated = false;
  final seenIds = <String>{};
  final entries = <HutatsuDeclarativeHubEntry>[];
  final scanned = records.length >
          hutatsuDeclarativeHubMaxScanned
      ? records.sublist(
          0,
          hutatsuDeclarativeHubMaxScanned,
        )
      : records;
  if (scanned.length < records.length) {
    truncated = true;
  }
  for (final record in scanned) {
    final manifest = record.manifest;
    // Komunitas hanya pilihan eksplisit; tanpa itu
    // tidak tampil dan tidak dipasang otomatis.
    if (record.isCommunityUnverified &&
        !record.communityExplicitlySelected) {
      hidden++;
      continue;
    }
    // NSFW hanya dengan toggle 18+ eksplisit.
    if (manifest.nsfw && !context.adultToggle18) {
      hidden++;
      continue;
    }
    if (!seenIds.add(manifest.id)) {
      duplicates++;
      continue;
    }
    if (entries.length >=
        hutatsuDeclarativeHubMaxEntries) {
      truncated = true;
      hidden++;
      continue;
    }
    final quarantineUntil =
        record.quarantineUntilWallClockMs;
    entries.add(
      HutatsuDeclarativeHubEntry(
        record: record,
        quarantineActive: record
                .isCommunityUnverified &&
            (quarantineUntil == null ||
                quarantineUntil > nowWallClockMs),
      ),
    );
  }
  entries.sort((a, b) {
    // Resmi dulu, lalu nama, lalu id: urutan stabil
    // dan label resmi tidak tenggelam komunitas.
    final byProvenance =
        (a.isCommunityUnverified ? 1 : 0)
            .compareTo(
      b.isCommunityUnverified ? 1 : 0,
    );
    if (byProvenance != 0) return byProvenance;
    final byName = a.name.toLowerCase().compareTo(
          b.name.toLowerCase(),
        );
    if (byName != 0) return byName;
    return a.pluginId.compareTo(b.pluginId);
  });
  return HutatsuDeclarativeHubResult(
    phase: HutatsuDeclarativeHubPhase.ready,
    entries: List.unmodifiable(entries),
    hiddenCount: hidden,
    duplicateCount: duplicates,
    truncated: truncated,
  );
}

/// Rute hub: loader record + konteks profil segar +
/// factory host produksi, satu pintu layar hub.
class HutatsuDeclarativeHubRoute {
  HutatsuDeclarativeHubRoute({
    required HutatsuDeclarativeHubRecordsLoader
        recordsLoader,
    required HutatsuPluginGateContext Function()
        contextProvider,
    HutatsuDeclarativeHubHostFactory? hostFactory,
    int Function()? wallClockMs,
  })  : _recordsLoader = recordsLoader,
        _contextProvider = contextProvider,
        _hostFactory = hostFactory ??
            ((contextProvider) =>
                hutatsuProductionExecutorHost(
                  contextProvider: contextProvider,
                )),
        _wallClockMs = wallClockMs ??
            (() =>
                DateTime.now().millisecondsSinceEpoch);

  final HutatsuDeclarativeHubRecordsLoader
      _recordsLoader;
  final HutatsuPluginGateContext Function()
      _contextProvider;
  final HutatsuDeclarativeHubHostFactory _hostFactory;
  final int Function() _wallClockMs;

  /// Muat entri hub. Gate diperiksa sebelum loader
  /// (loader nol dipanggil saat tertutup) dan
  /// sesudah loader (flip membuang hasil utuh).
  Future<HutatsuDeclarativeHubResult>
      loadEntries() async {
    final before = _contextProvider();
    if (!hutatsuDeclarativeHubGateOpen(before)) {
      return const HutatsuDeclarativeHubResult(
        phase: HutatsuDeclarativeHubPhase.blocked,
      );
    }
    final List<HutatsuDeclarativeUiRecord> records;
    try {
      records = await _recordsLoader();
    } catch (_) {
      // Gagal jujur tanpa detail galat loader (bisa
      // memuat jalur/URL internal).
      return const HutatsuDeclarativeHubResult(
        phase: HutatsuDeclarativeHubPhase.failed,
      );
    }
    final after = _contextProvider();
    if (!hutatsuDeclarativeHubGateOpen(after)) {
      return HutatsuDeclarativeHubResult(
        phase: HutatsuDeclarativeHubPhase.blocked,
        hiddenCount: records.length,
      );
    }
    return hutatsuDeclarativeHubVisibleEntries(
      records,
      after,
      nowWallClockMs: _wallClockMs(),
    );
  }

  /// Opt-in dewasa untuk rencana katalog entri ini
  /// menurut konteks segar: hanya toggle 18+ pada
  /// gate terbuka. Host memeriksa ulang segar.
  bool contentIsAdult() {
    final context = _contextProvider();
    return hutatsuDeclarativeHubGateOpen(context) &&
        context.adultToggle18;
  }

  /// Buat pemanggil UI untuk entri yang diketuk.
  /// Mengembalikan null bila gate kini tertutup atau
  /// entri tidak lagi tampil menurut konteks segar
  /// (flip Kids/incognito/toggle sesudah daftar
  /// dimuat tidak membuka katalog). Host dibuat
  /// lewat factory produksi dengan konteks per-entri:
  /// persetujuan `networkFetch` hanya bila record
  /// aktif dan consent binding cocok persis
  /// manifest; kemampuan sensitif lain tidak
  /// disetujui rute ini.
  HutatsuDeclarativeUiCaller? createCaller(
    HutatsuDeclarativeHubEntry entry,
  ) {
    final context = _contextProvider();
    final visible = hutatsuDeclarativeHubVisibleEntries(
      [entry.record],
      context,
      nowWallClockMs: _wallClockMs(),
    );
    if (visible.phase !=
            HutatsuDeclarativeHubPhase.ready ||
        visible.entries.isEmpty ||
        !entry.tappable) {
      return null;
    }
    final record = entry.record;
    HutatsuPluginGateContext entryContext() {
      final fresh = _contextProvider();
      final binding = record.consentBinding;
      final approveFetch = record.enabledForProfile &&
          binding != null &&
          binding.matches(record.manifest) &&
          record.manifest.capabilities.contains(
            HutatsuPluginCapability.networkFetch,
          );
      return HutatsuPluginGateContext(
        identityLoaded: fresh.identityLoaded,
        isKids: fresh.isKids,
        isIncognito: fresh.isIncognito,
        adultToggle18: fresh.adultToggle18,
        currentAppVersion: fresh.currentAppVersion,
        approvedCapabilities: {
          ...fresh.approvedCapabilities,
          if (approveFetch)
            HutatsuPluginCapability.networkFetch,
        },
      );
    }

    return HutatsuDeclarativeUiCaller(
      host: _hostFactory(entryContext),
      record: record,
      wallClockMs: _wallClockMs,
    );
  }
}
