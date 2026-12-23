/// Loader record produksi Ekstensi Terkelola:
/// penyedia record install manager untuk pemanggil
/// UI interpreter deklaratif dan rute hub.
///
/// Install manager menyerahkan record terpasang
/// mentah (byte manifest, byte entry, pin
/// `entrySha256` dari index terverifikasi,
/// provenance, opt-in profil, pilihan eksplisit
/// komunitas, karantina, consent binding) lewat
/// seam [HutatsuInstalledRecordsSource]. Loader ini
/// satu-satunya jalan record mentah itu menjadi
/// [HutatsuDeclarativeUiRecord] terverifikasi:
///
/// 1. Gate profil segar (identitas belum termuat/
///    incognito) diperiksa SEBELUM sumber
///    dipanggil dan diperiksa ulang sesudah sumber
///    selesai; flip di tengah jalan membuang hasil
///    utuh. Sumber tidak pernah dipanggil saat gate
///    tertutup.
/// 2. Pin `entrySha256` diverifikasi atas byte
///    entry SEBELUM parse apa pun (manifest maupun
///    entry): pin rusak/kosong/tidak cocok =
///    record dibuang tanpa JSON disentuh, jadi
///    byte yang tidak ter-pin tidak pernah
///    ditafsirkan.
/// 3. Manifest di-parse parser ketat fondasi;
///    manifest NSFW dibuang tanpa toggle 18+
///    eksplisit, `minAppVersion` di atas versi
///    aplikasi dibuang, consent binding yang ada
///    tetapi tidak cocok manifest dibuang.
/// 4. Entry hanya runtime deklaratif: root tertutup
///    `{schemaVersion, runtime, hooks}`, runtime
///    wajib persis `declarative`, tiap hook wajib
///    hook interpreter produksi yang juga
///    terdeklarasi manifest, dan hanya membawa
///    template endpoint tertutup. Runtime
///    JS/Dart/native/DEX, field kode/skrip, field
///    tak dikenal, dan field kredensial ditolak
///    utuh — kode pihak ketiga arbitrer tidak
///    pernah dijalankan (gerbang owner Tahap 4
///    tertutup), yang jalan hanya interpreter
///    deklaratif host.
/// 5. Komunitas hanya lolos atas pilihan eksplisit
///    pengguna dan selalu berlabel belum
///    terverifikasi di record hasil; karantina
///    diteruskan apa adanya (null = host menahan
///    fail-closed). Resmi terkelola otomatis hanya
///    klaim provenance install manager/index
///    terverifikasi, bukan klaim loader.
///
/// Record rusak dibuang per record dengan alasan
/// enum jujur (tanpa nama/URL/byte di hasil);
/// sumber yang melempar = gagal utuh, bukan daftar
/// karangan. Nol network, nol unduh, nol
/// kredensial di sini.
library;

import 'dart:convert';

import '../hutatsu_plugin_artifact.dart';
import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import '../hutatsu_plugin_strict_json.dart';
import '../runtime_quota/hutatsu_plugin_runtime_quota.dart';
import 'hutatsu_plugin_declarative_hub_route.dart';
import 'hutatsu_plugin_declarative_ui_caller.dart';
import 'hutatsu_plugin_production_interpreters.dart';

/// Cap record terpasang dipindai per muatan,
/// selaras cap pindai rute hub.
const int hutatsuDeclarativeLoaderMaxScanned = 1000;

/// Cap byte entry deklaratif; entry hanya peta
/// template endpoint, bukan artefak kode.
const int hutatsuDeclarativeLoaderMaxEntryBytes =
    256 * 1024;

/// Cap panjang template endpoint, sama dengan
/// pemanggil UI.
const int hutatsuDeclarativeLoaderMaxTemplateLength =
    2048;

/// Schema entry deklaratif yang diterima loader.
const int hutatsuDeclarativeEntrySchemaVersion = 1;

/// Record terpasang mentah dari install manager.
/// Byte disalin defensif; mutasi asal sesudah
/// record dibuat tidak mengubah byte yang
/// diverifikasi pin.
class HutatsuInstalledExtensionRecord {
  HutatsuInstalledExtensionRecord({
    required List<int> manifestBytes,
    required List<int> entryBytes,
    required this.entrySha256Pin,
    required this.provenance,
    required this.enabledForProfile,
    this.consentBinding,
    this.communityExplicitlySelected = false,
    this.quarantineUntilWallClockMs,
  })  : manifestBytes = List.unmodifiable(manifestBytes),
        entryBytes = List.unmodifiable(entryBytes);

  /// Byte manifest terpasang (JSON ketat fondasi).
  final List<int> manifestBytes;

  /// Byte entry deklaratif terpasang; hanya
  /// dipercaya sesudah pin cocok.
  final List<int> entryBytes;

  /// Pin `entrySha256` dari index/manifest
  /// terverifikasi (anti-TOFU), bukan hash unduhan
  /// yang dihitung sendiri install manager.
  final String entrySha256Pin;

  /// Resmi terkelola otomatis vs komunitas manual
  /// belum terverifikasi (klaim install manager).
  final HutatsuExtensionProvenance provenance;

  /// Opt-in eksplisit per profil.
  final bool enabledForProfile;

  final HutatsuPluginConsentBinding? consentBinding;

  /// Komunitas hanya jalan atas pilihan eksplisit
  /// pengguna; tanpa ini record komunitas dibuang
  /// loader dan tidak pernah tampil.
  final bool communityExplicitlySelected;

  /// Akhir karantina komunitas wall-clock ms;
  /// diteruskan apa adanya ke record hasil.
  final int? quarantineUntilWallClockMs;
}

/// Sumber record terpasang install manager.
/// Bawaan produksi kosong jujur sampai install
/// manager/index merge menyerahkan sumber nyata;
/// loader tidak mengarang record.
typedef HutatsuInstalledRecordsSource
    = Future<List<HutatsuInstalledExtensionRecord>>
        Function();

enum HutatsuDeclarativeRecordLoadPhase {
  /// Gate tertutup: sumber tidak dipanggil / hasil
  /// dibuang, nol record diekspos.
  blocked,

  /// Gate terbuka; record lolos + hitungan dibuang
  /// jujur (daftar boleh kosong).
  ready,

  /// Sumber melempar: gagal utuh, nol daftar
  /// karangan.
  failed,
}

/// Alasan satu record dibuang; tanpa nama/URL/byte.
enum HutatsuDeclarativeRecordDrop {
  /// Pin rusak format/kosong/tidak cocok, atau
  /// byte entry di luar rentang/cap: dibuang
  /// sebelum parse.
  pinMismatch,

  /// Byte manifest/entry bukan UTF-8 ketat, BOM,
  /// atau melebihi cap.
  malformedBytes,

  /// Manifest ditolak parser ketat fondasi.
  manifestRejected,

  /// Manifest NSFW tanpa toggle 18+ eksplisit.
  nsfwNeedsAdultToggle,

  /// minAppVersion di atas versi aplikasi.
  appVersionTooOld,

  /// Consent binding ada tetapi tidak cocok
  /// manifest persis.
  consentBindingMismatch,

  /// Komunitas tanpa pilihan eksplisit pengguna.
  communityNotExplicit,

  /// Entry bukan runtime deklaratif tertutup:
  /// runtime arbitrer, field tak dikenal/kode/
  /// kredensial, hook tak dikenal/tidak
  /// terdeklarasi manifest, atau template tidak
  /// sah.
  entryRejected,

  /// Id sama dengan record lolos sebelumnya.
  duplicateId,

  /// Di luar cap pindai loader.
  overScanCap,
}

/// Hasil muatan loader: record terverifikasi siap
/// pemanggil UI/rute hub + hitungan dibuang jujur.
class HutatsuDeclarativeRecordLoadResult {
  HutatsuDeclarativeRecordLoadResult({
    required this.phase,
    List<HutatsuDeclarativeUiRecord> records = const [],
    Map<HutatsuDeclarativeRecordDrop, int> dropped =
        const {},
  })  : records = List.unmodifiable(records),
        dropped = Map.unmodifiable(dropped);

  final HutatsuDeclarativeRecordLoadPhase phase;
  final List<HutatsuDeclarativeUiRecord> records;

  /// Hitungan dibuang per alasan; hanya alasan
  /// yang benar-benar terjadi yang terisi.
  final Map<HutatsuDeclarativeRecordDrop, int> dropped;

  int get droppedCount =>
      dropped.values.fold(0, (sum, count) => sum + count);
}

/// Loader record produksi. Satu instans per sumber
/// install manager + penyedia konteks profil segar
/// yang sama dengan rute hub/pemanggil UI.
class HutatsuDeclarativeRecordLoader {
  HutatsuDeclarativeRecordLoader({
    required HutatsuInstalledRecordsSource source,
    required HutatsuPluginGateContext Function()
        contextProvider,
  })  : _source = source,
        _contextProvider = contextProvider;

  final HutatsuInstalledRecordsSource _source;
  final HutatsuPluginGateContext Function()
      _contextProvider;

  // Siklus102 RB6: gate Kids dicabut; identity/
  // incognito tetap fail-closed.
  bool _gateClosed(HutatsuPluginGateContext context) =>
      !context.identityLoaded ||
      context.isIncognito;

  /// Muat + verifikasi seluruh record terpasang.
  Future<HutatsuDeclarativeRecordLoadResult>
      load() async {
    HutatsuPluginGateContext? initial;
    try {
      initial = _contextProvider();
    } catch (_) {
      initial = null;
    }
    if (initial == null || _gateClosed(initial)) {
      return HutatsuDeclarativeRecordLoadResult(
        phase: HutatsuDeclarativeRecordLoadPhase.blocked,
      );
    }
    final List<HutatsuInstalledExtensionRecord> raw;
    try {
      raw = await _source();
    } catch (_) {
      // Gagal jujur tanpa detail galat sumber (bisa
      // memuat path/URL/kredensial install manager).
      return HutatsuDeclarativeRecordLoadResult(
        phase: HutatsuDeclarativeRecordLoadPhase.failed,
      );
    }
    HutatsuPluginGateContext? fresh;
    try {
      fresh = _contextProvider();
    } catch (_) {
      fresh = null;
    }
    if (fresh == null || _gateClosed(fresh)) {
      return HutatsuDeclarativeRecordLoadResult(
        phase: HutatsuDeclarativeRecordLoadPhase.blocked,
      );
    }
    final records = <HutatsuDeclarativeUiRecord>[];
    final dropped = <HutatsuDeclarativeRecordDrop, int>{};
    void drop(HutatsuDeclarativeRecordDrop reason) =>
        dropped[reason] = (dropped[reason] ?? 0) + 1;
    final seenIds = <String>{};
    var scanned = 0;
    for (final installed in raw) {
      if (scanned >= hutatsuDeclarativeLoaderMaxScanned) {
        drop(HutatsuDeclarativeRecordDrop.overScanCap);
        continue;
      }
      scanned++;
      final outcome = _verify(installed, fresh);
      final record = outcome.record;
      if (record == null) {
        drop(outcome.drop!);
        continue;
      }
      if (!seenIds.add(record.manifest.id)) {
        drop(HutatsuDeclarativeRecordDrop.duplicateId);
        continue;
      }
      records.add(record);
    }
    return HutatsuDeclarativeRecordLoadResult(
      phase: HutatsuDeclarativeRecordLoadPhase.ready,
      records: records,
      dropped: dropped,
    );
  }

  /// Loader siap rute hub: gate tertutup = daftar
  /// kosong (rute memeriksa gate sendiri lebih
  /// dulu), sumber gagal = lempar generik supaya
  /// hub menampilkan gagal jujur, bukan kosong
  /// karangan.
  HutatsuDeclarativeHubRecordsLoader get hubLoader =>
      () async {
        final result = await load();
        if (result.phase ==
            HutatsuDeclarativeRecordLoadPhase.failed) {
          throw StateError(
            'sumber record ekstensi gagal dimuat',
          );
        }
        return result.records;
      };

  ({HutatsuDeclarativeUiRecord? record,
      HutatsuDeclarativeRecordDrop? drop}) _verify(
    HutatsuInstalledExtensionRecord installed,
    HutatsuPluginGateContext context,
  ) {
    ({HutatsuDeclarativeUiRecord? record,
        HutatsuDeclarativeRecordDrop? drop}) rejected(
      HutatsuDeclarativeRecordDrop reason,
    ) =>
        (record: null, drop: reason);

    // 1. Pin SEBELUM parse apa pun. Entry kosong/
    // raksasa/byte tak sah/pin rusak/tidak cocok
    // dibuang tanpa JSON disentuh.
    if (installed.entryBytes.isEmpty ||
        installed.entryBytes.length >
            hutatsuDeclarativeLoaderMaxEntryBytes ||
        installed.manifestBytes.isEmpty ||
        installed.manifestBytes.length >
            hutatsuPluginManifestMaxBytes) {
      return rejected(
        installed.entryBytes.isEmpty ||
                installed.entryBytes.length >
                    hutatsuDeclarativeLoaderMaxEntryBytes
            ? HutatsuDeclarativeRecordDrop.pinMismatch
            : HutatsuDeclarativeRecordDrop.malformedBytes,
      );
    }
    final verdict = hutatsuPluginVerifyArtifact(
      bytes: installed.entryBytes,
      expectedSha256: installed.entrySha256Pin,
    );
    if (verdict != HutatsuPluginHashVerdict.match) {
      return rejected(
        HutatsuDeclarativeRecordDrop.pinMismatch,
      );
    }

    // 2. Manifest ketat sesudah pin cocok.
    final manifestRaw = _strictUtf8(
      installed.manifestBytes,
    );
    if (manifestRaw == null) {
      return rejected(
        HutatsuDeclarativeRecordDrop.malformedBytes,
      );
    }
    final parsed = hutatsuPluginParseManifest(manifestRaw);
    final manifest = parsed.manifest;
    if (manifest == null) {
      return rejected(
        HutatsuDeclarativeRecordDrop.manifestRejected,
      );
    }
    if (manifest.nsfw && !context.adultToggle18) {
      return rejected(
        HutatsuDeclarativeRecordDrop
            .nsfwNeedsAdultToggle,
      );
    }
    final versionCompare = hutatsuPluginCompareSemver(
      context.currentAppVersion,
      manifest.minAppVersion,
    );
    if (versionCompare == null || versionCompare < 0) {
      return rejected(
        HutatsuDeclarativeRecordDrop.appVersionTooOld,
      );
    }
    final binding = installed.consentBinding;
    if (binding != null && !binding.matches(manifest)) {
      return rejected(
        HutatsuDeclarativeRecordDrop
            .consentBindingMismatch,
      );
    }
    final isCommunity = installed.provenance ==
        HutatsuExtensionProvenance.communityUnverified;
    if (isCommunity &&
        !installed.communityExplicitlySelected) {
      return rejected(
        HutatsuDeclarativeRecordDrop
            .communityNotExplicit,
      );
    }

    // 3. Entry deklaratif tertutup, hanya sesudah
    // pin + manifest lolos.
    final entryRaw = _strictUtf8(installed.entryBytes);
    if (entryRaw == null) {
      return rejected(
        HutatsuDeclarativeRecordDrop.malformedBytes,
      );
    }
    final templates = _parseDeclarativeEntry(
      entryRaw,
      manifest,
    );
    if (templates == null) {
      return rejected(
        HutatsuDeclarativeRecordDrop.entryRejected,
      );
    }
    return (
      record: HutatsuDeclarativeUiRecord(
        manifest: manifest,
        declaredEntryHooks: templates.keys.toSet(),
        entrySha256Pin: installed.entrySha256Pin,
        // Pin cocok terbukti di atas; actual = pin
        // persis, gate host memeriksa ulang.
        entrySha256Actual: installed.entrySha256Pin,
        enabledForProfile: installed.enabledForProfile,
        provenance: installed.provenance,
        endpointTemplates: templates,
        consentBinding: binding,
        communityExplicitlySelected:
            installed.communityExplicitlySelected,
        quarantineUntilWallClockMs:
            installed.quarantineUntilWallClockMs,
      ),
      drop: null,
    );
  }

  /// UTF-8 ketat tanpa BOM; null = byte rusak.
  String? _strictUtf8(List<int> bytes) {
    if (bytes.length >= 3 &&
        bytes[0] == 0xef &&
        bytes[1] == 0xbb &&
        bytes[2] == 0xbf) {
      return null;
    }
    try {
      return utf8.decode(bytes);
    } on FormatException {
      return null;
    }
  }

  /// Parse entry deklaratif tertutup. Null = tolak
  /// utuh (tidak ada hook/template parsial yang
  /// dipercaya dari entry rusak).
  Map<HutatsuPluginCapability, String>?
      _parseDeclarativeEntry(
    String raw,
    HutatsuPluginManifest manifest,
  ) {
    if (hutatsuPluginScanJsonKeys(raw) !=
        HutatsuPluginJsonKeyScan.ok) {
      return null;
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return null;
    }
    if (decoded is! Map<String, dynamic>) return null;
    if (hutatsuPluginHasCredentialField(decoded)) {
      return null;
    }
    const rootFields = {'schemaVersion', 'runtime', 'hooks'};
    if (decoded.length != rootFields.length ||
        !decoded.keys.every(rootFields.contains)) {
      return null;
    }
    if (decoded['schemaVersion'] is! int ||
        decoded['schemaVersion'] !=
            hutatsuDeclarativeEntrySchemaVersion) {
      return null;
    }
    // Hanya runtime deklaratif host. JS/Dart/
    // native/DEX dan runtime lain ditolak utuh;
    // gerbang owner Tahap 4 tidak dibuka loader.
    if (decoded['runtime'] != 'declarative') return null;
    final hooks = decoded['hooks'];
    if (hooks is! Map<String, dynamic> ||
        hooks.isEmpty ||
        hooks.length >
            hutatsuProductionInterpreterHooks.length) {
      return null;
    }
    final manifestHooks = manifest.capabilities.toSet();
    final templates = <HutatsuPluginCapability, String>{};
    for (final entry in hooks.entries) {
      final hook =
          hutatsuPluginCapabilityFromWire(entry.key);
      if (hook == null ||
          !hutatsuProductionInterpreterHooks
              .contains(hook) ||
          !manifestHooks.contains(hook)) {
        return null;
      }
      final spec = entry.value;
      if (spec is! Map<String, dynamic> ||
          spec.length != 1 ||
          !spec.containsKey('endpoint')) {
        return null;
      }
      final template = spec['endpoint'];
      if (template is! String ||
          !_templateValid(template, hook, manifest)) {
        return null;
      }
      templates[hook] = template;
    }
    return templates;
  }

  /// Template endpoint tertutup, cermin aturan
  /// pemanggil UI + host persis entry/artefak
  /// manifest: HTTPS, tanpa user-info/port/fragment/
  /// kontrol, placeholder per hook masing-masing
  /// maks sekali, placeholder wajib tidak hilang.
  bool _templateValid(
    String template,
    HutatsuPluginCapability hook,
    HutatsuPluginManifest manifest,
  ) {
    if (template.isEmpty ||
        template.length >
            hutatsuDeclarativeLoaderMaxTemplateLength ||
        template.contains('#') ||
        template.contains('\\') ||
        template.contains(RegExp(r'[\s\x00-\x1f\x7f]')) ||
        !template.startsWith('https://')) {
      return false;
    }
    final authorityEnd = template.indexOf(
      RegExp(r'[/?]'),
      'https://'.length,
    );
    final authority = authorityEnd < 0
        ? template.substring('https://'.length)
        : template.substring(
            'https://'.length,
            authorityEnd,
          );
    final allowedHosts = {
      Uri.parse(manifest.entryUrl).host,
      Uri.parse(manifest.artifactUrl).host,
    };
    // Otoritas persis host manifest: user-info,
    // port, dan subdomain lain semua tertolak di
    // sini sebelum rencana dibuat; host executor
    // memeriksa ulang saat fetch.
    if (!allowedHosts.contains(authority)) return false;
    final allowed = switch (hook) {
      HutatsuPluginCapability.catalogProvide => {'page'},
      HutatsuPluginCapability.searchProvide =>
        {'query', 'page'},
      HutatsuPluginCapability.metadataProvide ||
      HutatsuPluginCapability.chapterProvide ||
      HutatsuPluginCapability.subtitleProvide =>
        {'id'},
      HutatsuPluginCapability.pageProvide =>
        {'id', 'page'},
      _ => const <String>{},
    };
    final seen = <String>{};
    var i = 0;
    while (i < template.length) {
      final char = template[i];
      if (char == '{') {
        final close = template.indexOf('}', i + 1);
        if (close < 0) return false;
        final name = template.substring(i + 1, close);
        if (!allowed.contains(name) ||
            !seen.add(name)) {
          return false;
        }
        i = close + 1;
      } else if (char == '}') {
        return false;
      } else {
        i++;
      }
    }
    if (allowed.contains('query') &&
        !seen.contains('query')) {
      return false;
    }
    if (allowed.contains('id') && !seen.contains('id')) {
      return false;
    }
    return true;
  }
}
