/// Seam pemasangan plugin Hutatsu: install manager di atas
/// fondasi (manifest/index/gate/hash), generik atas
/// [HutatsuPluginKind] — tidak mengasumsikan modul
/// reader/sync/extension dari branch lain.
///
/// Prinsip fail-closed:
/// - Terpasang != aktif. Install tidak mengaktifkan plugin
///   untuk profil mana pun; aktivasi per profil melewati
///   gate fondasi lagi (Kids/incognito/identitas/NSFW/
///   persetujuan sensitif terikat manifest persis).
/// - Artefak diambil dan hash-nya diverifikasi gate
///   SEBELUM tercatat terpasang; entry diambil dan hash-nya
///   di-pin (caveat fondasi), tetapi TIDAK dijalankan —
///   eksekusi kode pihak ketiga belum ada di seam ini dan
///   tidak dikarang sandbox-nya.
/// - Provenance tercatat apa adanya: index yang dimasukkan
///   pengguna adalah community, sideload manual adalah
///   sideload. Official hanya untuk index resmi bawaan
///   aplikasi ([hutatsuPluginOfficialIndexUrls], saat ini
///   kosong) — pengguna tidak bisa mengklaim official.
/// - Update = manifest baru: bila ikatan persetujuan
///   berubah (versi/kemampuan/hash/URL/nama/author/
///   minAppVersion/NSFW/jenis), wajib persetujuan eksplisit
///   baru dan plugin nonaktif di semua profil sampai
///   diaktifkan ulang.
/// - Record tersimpan yang rusak/tidak cocok pin hash
///   manifest-nya dibuang saat dimuat (dihitung, tidak
///   diam-diam dianggap terpasang). Selama ada record
///   rusak, SEMUA mutasi menolak dan dokumen tersimpan
///   dipertahankan apa adanya, supaya record rusak tidak
///   terhapus diam-diam oleh mutasi berikutnya.
/// - Gate tahap non-hash (versi/URL/NSFW/sensitif/
///   sideload ack+hash-vs-manifest) berjalan SEBELUM
///   fetch artefak/entry apa pun; hash byte artefak
///   diverifikasi gate sesudah fetch.
/// - Record NSFW disembunyikan dari daftar pada konteks
///   Kids/incognito/identitas belum termuat, dan
///   uninstall wajib konteks gate yang tidak terblokir;
///   menonaktifkan tetap selalu boleh (arah aman).
library;

import 'dart:convert';

import '../hutatsu_plugin_artifact.dart';
import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_index.dart';
import '../hutatsu_plugin_manifest.dart';
import '../hutatsu_plugin_url.dart';

/// Provenance sumber plugin yang tercatat saat install.
enum HutatsuPluginProvenance { official, community, sideload }

extension HutatsuPluginProvenanceInfo on HutatsuPluginProvenance {
  HutatsuPluginSource get gateSource => switch (this) {
        HutatsuPluginProvenance.official =>
          HutatsuPluginSource.officialIndex,
        HutatsuPluginProvenance.community =>
          HutatsuPluginSource.communityVerified,
        HutatsuPluginProvenance.sideload =>
          HutatsuPluginSource.manualSideload,
      };
}

/// Index resmi bawaan aplikasi. Kosong sampai Hutatsu
/// menerbitkan index plugin resmi; selama kosong tidak
/// ada jalur install berprovenance official.
const Set<String> hutatsuPluginOfficialIndexUrls = <String>{};

/// Maks plugin terpasang (selaras maks registry modul
/// player/metadata 32).
const int hutatsuPluginMaxInstalled = 32;

/// Cap fetch artefak pada seam pemasangan. Gate fondasi
/// menerima sampai 64 MiB, tetapi seam ini menahan byte
/// di memori untuk verifikasi; 16 MiB jauh di atas ukuran
/// plugin wajar dan menahan payload raksasa.
const int hutatsuPluginInstallArtifactMaxBytes = 16 * 1024 * 1024;

/// Cap fetch entry (hanya untuk pin hash, tidak disimpan
/// isinya dan tidak dijalankan).
const int hutatsuPluginInstallEntryMaxBytes = 1024 * 1024;

/// Cap ukuran dokumen record tersimpan saat dimuat;
/// dokumen lebih besar = korup terhitung, tidak di-parse.
const int hutatsuPluginInstallDocumentMaxChars = 1024 * 1024;

const int _maxEnabledProfiles = 16;
const int _maxProfileIdLength = 128;

/// Peta manifest kanonik: urutan field tetap, kemampuan
/// tersortir nama. Pin hash manifest dihitung dari JSON
/// peta ini, sehingga urutan field/kemampuan di sumber
/// tidak mengubah pin, tetapi perubahan isi apa pun
/// mengubahnya.
Map<String, dynamic> hutatsuPluginCanonicalManifestMap(
  HutatsuPluginManifest manifest,
) {
  final capabilities = [...manifest.capabilities]
    ..sort((a, b) => a.wireName.compareTo(b.wireName));
  return <String, dynamic>{
    'schemaVersion': manifest.schemaVersion,
    'id': manifest.id,
    'name': manifest.name,
    'version': manifest.version,
    'kind': manifest.kind.name,
    'capabilities': [for (final c in capabilities) c.wireName],
    'entry': manifest.entryUrl,
    'artifact': manifest.artifactUrl,
    'sha256': manifest.sha256,
    'nsfw': manifest.nsfw,
    'minAppVersion': manifest.minAppVersion,
    if (manifest.author != null) 'author': manifest.author,
    if (manifest.homepageUrl != null) 'homepage': manifest.homepageUrl,
  };
}

/// Pin SHA-256 manifest kanonik.
String hutatsuPluginManifestPin(HutatsuPluginManifest manifest) =>
    hutatsuPluginSha256Hex(
      utf8.encode(jsonEncode(hutatsuPluginCanonicalManifestMap(manifest))),
    );

/// Satu plugin terpasang: manifest persis yang disetujui,
/// provenance, pin hash manifest+entry, persetujuan
/// kemampuan sensitif, dan profil yang mengaktifkannya.
class HutatsuPluginInstalledRecord {
  HutatsuPluginInstalledRecord({
    required this.manifest,
    required this.manifestSha256,
    required this.entrySha256,
    required this.provenance,
    required this.indexUrl,
    required Set<HutatsuPluginCapability> approvedCapabilities,
    required Set<String> enabledProfileIds,
    required this.installedAt,
    required this.updatedAt,
    required this.sideloadWarningAcknowledged,
  })  : approvedCapabilities = Set.unmodifiable(approvedCapabilities),
        enabledProfileIds = Set.unmodifiable(enabledProfileIds);

  final HutatsuPluginManifest manifest;

  /// Pin hash manifest kanonik saat install/update.
  final String manifestSha256;

  /// Pin hash byte entry saat install/update. Entry tidak
  /// disimpan/dijalankan; seam eksekusi nanti wajib
  /// mengambil ulang dan mencocokkan pin ini.
  final String entrySha256;

  final HutatsuPluginProvenance provenance;

  /// URL index asal (community/official); null sideload.
  final String? indexUrl;

  /// Kemampuan sensitif yang disetujui eksplisit untuk
  /// manifest persis ini.
  final Set<HutatsuPluginCapability> approvedCapabilities;

  /// Profil yang mengaktifkan plugin ini. Kosong =
  /// terpasang tetapi tidak aktif di mana pun.
  final Set<String> enabledProfileIds;

  final DateTime installedAt;
  final DateTime updatedAt;

  /// Bukti peringatan sideload diakui (hanya sideload).
  final bool sideloadWarningAcknowledged;

  String get id => manifest.id;

  HutatsuPluginInstalledRecord copyWith({
    Set<String>? enabledProfileIds,
  }) {
    return HutatsuPluginInstalledRecord(
      manifest: manifest,
      manifestSha256: manifestSha256,
      entrySha256: entrySha256,
      provenance: provenance,
      indexUrl: indexUrl,
      approvedCapabilities: approvedCapabilities,
      enabledProfileIds: enabledProfileIds ?? this.enabledProfileIds,
      installedAt: installedAt,
      updatedAt: updatedAt,
      sideloadWarningAcknowledged: sideloadWarningAcknowledged,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'manifest': hutatsuPluginCanonicalManifestMap(manifest),
        'manifestSha256': manifestSha256,
        'entrySha256': entrySha256,
        'provenance': provenance.name,
        'indexUrl': indexUrl,
        'approvedCapabilities': [
          for (final c in approvedCapabilities) c.wireName,
        ]..sort(),
        'enabledProfileIds': [...enabledProfileIds]..sort(),
        'installedAt': installedAt.toUtc().toIso8601String(),
        'updatedAt': updatedAt.toUtc().toIso8601String(),
        'sideloadWarningAcknowledged': sideloadWarningAcknowledged,
      };

  /// Parse ketat record tersimpan; null bila rusak apa pun
  /// (field tak dikenal, manifest tidak sah, pin tidak
  /// cocok, provenance/index tidak konsisten). Record
  /// rusak tidak pernah dianggap terpasang.
  static HutatsuPluginInstalledRecord? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    const fields = {
      'manifest',
      'manifestSha256',
      'entrySha256',
      'provenance',
      'indexUrl',
      'approvedCapabilities',
      'enabledProfileIds',
      'installedAt',
      'updatedAt',
      'sideloadWarningAcknowledged',
    };
    if (raw.length != fields.length ||
        !raw.keys.every(fields.contains)) {
      return null;
    }
    final manifestRaw = raw['manifest'];
    if (manifestRaw is! Map<String, dynamic>) return null;
    final manifestResult = hutatsuPluginManifestFromMap(manifestRaw);
    final manifest = manifestResult.manifest;
    if (manifest == null) return null;
    final manifestSha256 = raw['manifestSha256'];
    if (manifestSha256 is! String ||
        !hutatsuPluginIsSha256(manifestSha256) ||
        manifestSha256 != hutatsuPluginManifestPin(manifest)) {
      return null;
    }
    final entrySha256 = raw['entrySha256'];
    if (entrySha256 is! String || !hutatsuPluginIsSha256(entrySha256)) {
      return null;
    }
    final provenance = switch (raw['provenance']) {
      'official' => HutatsuPluginProvenance.official,
      'community' => HutatsuPluginProvenance.community,
      'sideload' => HutatsuPluginProvenance.sideload,
      _ => null,
    };
    if (provenance == null) return null;
    final indexUrl = raw['indexUrl'];
    if (provenance == HutatsuPluginProvenance.sideload) {
      if (indexUrl != null) return null;
    } else {
      if (indexUrl is! String ||
          hutatsuPluginCanonicalHttpsUrl(
                indexUrl,
                role: HutatsuPluginUrlRole.entryOrArtifact,
              ) !=
              indexUrl ||
          hutatsuPluginClassifyUrl(
                indexUrl,
                role: HutatsuPluginUrlRole.entryOrArtifact,
              ) !=
              HutatsuPluginUrlClass.ok) {
        return null;
      }
      if (provenance == HutatsuPluginProvenance.official &&
          !hutatsuPluginOfficialIndexUrls.contains(indexUrl)) {
        return null;
      }
    }
    final approvedRaw = raw['approvedCapabilities'];
    if (approvedRaw is! List) return null;
    final approved = <HutatsuPluginCapability>{};
    for (final wire in approvedRaw) {
      if (wire is! String) return null;
      final capability = hutatsuPluginCapabilityFromWire(wire);
      if (capability == null ||
          !manifest.capabilities.contains(capability) ||
          !approved.add(capability)) {
        return null;
      }
    }
    final enabledRaw = raw['enabledProfileIds'];
    if (enabledRaw is! List || enabledRaw.length > _maxEnabledProfiles) {
      return null;
    }
    final enabled = <String>{};
    for (final profileId in enabledRaw) {
      if (profileId is! String ||
          profileId.isEmpty ||
          profileId.length > _maxProfileIdLength ||
          profileId.codeUnits.any((unit) => unit < 0x20 || unit == 0x7f) ||
          !enabled.add(profileId)) {
        return null;
      }
    }
    final installedAt = DateTime.tryParse('${raw['installedAt']}');
    final updatedAt = DateTime.tryParse('${raw['updatedAt']}');
    if (installedAt == null || updatedAt == null) return null;
    final warning = raw['sideloadWarningAcknowledged'];
    if (warning is! bool) return null;
    if (provenance == HutatsuPluginProvenance.sideload && !warning) {
      return null;
    }
    return HutatsuPluginInstalledRecord(
      manifest: manifest,
      manifestSha256: manifestSha256,
      entrySha256: entrySha256,
      provenance: provenance,
      indexUrl: indexUrl as String?,
      approvedCapabilities: approved,
      enabledProfileIds: enabled,
      installedAt: installedAt,
      updatedAt: updatedAt,
      sideloadWarningAcknowledged: warning,
    );
  }
}

/// Penyimpanan record terpasang (satu dokumen JSON).
/// Implementasi nyata memakai Hive (pola storage repo);
/// test memakai memori.
abstract interface class HutatsuPluginInstallStore {
  Future<String?> read();
  Future<void> write(String document);
}

/// Penyimpanan byte artefak terpasang per id plugin.
/// Artefak disimpan supaya aktivasi bisa memverifikasi
/// hash dari byte asli tanpa network; isinya tidak
/// pernah dijalankan seam ini.
abstract interface class HutatsuPluginArtifactStore {
  Future<void> write(String pluginId, List<int> bytes);
  Future<List<int>?> read(String pluginId);
  Future<void> delete(String pluginId);

  /// Kunci opak artefak yang ada di penyimpanan (untuk
  /// sapu artefak yatim). Kunci bukan id plugin dan
  /// tidak boleh ditafsir pemanggil selain dibandingkan
  /// dengan [keyFor].
  Future<List<String>> listKeys();

  /// Kunci opak untuk id plugin ini.
  String keyFor(String pluginId);

  /// Hapus artefak berkunci opak dari [listKeys].
  Future<void> deleteKey(String key);
}

enum HutatsuPluginFetchFailure {
  invalidUrl,
  httpStatus,
  tooLarge,
  network,
}

/// Kegagalan fetch seam pemasangan, tanpa URL di pesan
/// (URL bisa membawa apa pun dari pengguna).
class HutatsuPluginFetchException implements Exception {
  const HutatsuPluginFetchException(this.failure, {this.status});

  final HutatsuPluginFetchFailure failure;
  final int? status;

  @override
  String toString() => 'HutatsuPluginFetchException($failure, $status)';
}

/// Pengambil index/artefak/entry. Implementasi nyata
/// wajib https publik saja, cap byte selama membaca,
/// dan validasi setiap hop redirect (pola fetcher repo);
/// test menginjeksi fixture tanpa network.
abstract interface class HutatsuPluginFetcher {
  Future<List<int>> fetch(String url, {required int maxBytes});
}

enum HutatsuPluginInstallDecision {
  ok,
  gateRejected,
  alreadyInstalled,
  notInstalled,
  tooManyPlugins,
  officialIndexUnavailable,
  invalidIndexUrl,
  indexRejected,
  fetchFailed,
  updateConsentRequired,
  updateKindChanged,
  noChange,
  artifactMissingLocal,
  storeFailed,

  /// Dokumen tersimpan mengandung record rusak; mutasi
  /// ditolak dan dokumen dipertahankan apa adanya.
  storeCorrupt,
}

class HutatsuPluginInstallResult {
  const HutatsuPluginInstallResult(
    this.decision, {
    this.record,
    this.gateDecision,
    this.indexReject,
    this.manifestReject,
    this.fetchFailure,
  });

  final HutatsuPluginInstallDecision decision;
  final HutatsuPluginInstalledRecord? record;
  final HutatsuPluginGateDecision? gateDecision;
  final HutatsuPluginIndexReject? indexReject;
  final HutatsuPluginManifestReject? manifestReject;
  final HutatsuPluginFetchFailure? fetchFailure;

  bool get isOk => decision == HutatsuPluginInstallDecision.ok;
}

class HutatsuPluginIndexPreview {
  const HutatsuPluginIndexPreview({
    required this.decision,
    this.indexUrl,
    this.plugins = const [],
    this.gateDecision,
    this.indexReject,
    this.manifestReject,
    this.fetchFailure,
  });

  final HutatsuPluginInstallDecision decision;
  final String? indexUrl;
  final List<HutatsuPluginManifest> plugins;
  final HutatsuPluginGateDecision? gateDecision;
  final HutatsuPluginIndexReject? indexReject;
  final HutatsuPluginManifestReject? manifestReject;
  final HutatsuPluginFetchFailure? fetchFailure;

  bool get isOk => decision == HutatsuPluginInstallDecision.ok;
}

/// Keadaan terpasang hasil muat: record sah + jumlah
/// record rusak yang dibuang (jujur ke UI, bukan diam).
class HutatsuPluginInstallState {
  const HutatsuPluginInstallState({
    required this.records,
    required this.droppedRecords,
  });

  final List<HutatsuPluginInstalledRecord> records;
  final int droppedRecords;

  HutatsuPluginInstalledRecord? byId(String pluginId) {
    for (final record in records) {
      if (record.id == pluginId) return record;
    }
    return null;
  }

  /// Record yang boleh terlihat pada konteks ini: record
  /// NSFW disembunyikan untuk Kids/incognito/identitas
  /// belum termuat (nama/detailnya tidak bocor).
  List<HutatsuPluginInstalledRecord> visibleRecords(
    HutatsuPluginGateContext context,
  ) => [
    for (final record in records)
      if (hutatsuPluginRecordVisibleInContext(record, context)) record,
  ];
}

/// Apakah record boleh ditampilkan pada konteks ini.
/// Fail-closed: konteks terblokir (identitas belum
/// termuat/Kids/incognito) menyembunyikan record NSFW.
bool hutatsuPluginRecordVisibleInContext(
  HutatsuPluginInstalledRecord record,
  HutatsuPluginGateContext context,
) {
  final blocked =
      !context.identityLoaded || context.isKids || context.isIncognito;
  return !(blocked && record.manifest.nsfw);
}

class HutatsuPluginInstallManager {
  HutatsuPluginInstallManager({
    required HutatsuPluginInstallStore store,
    required HutatsuPluginArtifactStore artifacts,
    required HutatsuPluginFetcher fetcher,
    DateTime Function()? now,
  })  : _store = store,
        _artifacts = artifacts,
        _fetcher = fetcher,
        _now = now ?? DateTime.now;

  final HutatsuPluginInstallStore _store;
  final HutatsuPluginArtifactStore _artifacts;
  final HutatsuPluginFetcher _fetcher;
  final DateTime Function() _now;

  // Operasi diserialkan per instance: dua install/enable
  // bersamaan tidak saling menimpa dokumen tersimpan.
  Future<void> _tail = Future<void>.value();

  Future<T> _serialized<T>(Future<T> Function() operation) {
    final result = _tail.then((_) => operation());
    _tail = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<HutatsuPluginInstallState> load() => _serialized(_load);

  Future<HutatsuPluginInstallState> _load() async {
    final String? document;
    try {
      document = await _store.read();
    } catch (_) {
      return const HutatsuPluginInstallState(
        records: [],
        droppedRecords: 1,
      );
    }
    if (document == null || document.isEmpty) {
      return const HutatsuPluginInstallState(
        records: [],
        droppedRecords: 0,
      );
    }
    if (document.length > hutatsuPluginInstallDocumentMaxChars) {
      return const HutatsuPluginInstallState(
        records: [],
        droppedRecords: 1,
      );
    }
    Object? decoded;
    try {
      decoded = jsonDecode(document);
    } on FormatException {
      return const HutatsuPluginInstallState(
        records: [],
        droppedRecords: 1,
      );
    }
    if (decoded is! Map<String, dynamic> ||
        decoded.length != 2 ||
        decoded['schemaVersion'] != 1 ||
        decoded['plugins'] is! List) {
      return const HutatsuPluginInstallState(
        records: [],
        droppedRecords: 1,
      );
    }
    final rawPlugins = decoded['plugins'] as List;
    final records = <HutatsuPluginInstalledRecord>[];
    final seenIds = <String>{};
    // Cap muat sama dengan cap install: kelebihan dari
    // 32 record adalah korup terhitung dan tidak
    // di-parse lebih jauh.
    var dropped = rawPlugins.length > hutatsuPluginMaxInstalled
        ? rawPlugins.length - hutatsuPluginMaxInstalled
        : 0;
    for (final raw in rawPlugins.take(hutatsuPluginMaxInstalled)) {
      final record = HutatsuPluginInstalledRecord.fromJson(raw);
      if (record == null || !seenIds.add(record.id)) {
        dropped++;
        continue;
      }
      records.add(record);
    }
    records.sort((a, b) => a.id.compareTo(b.id));
    return HutatsuPluginInstallState(
      records: List.unmodifiable(records),
      droppedRecords: dropped,
    );
  }

  Future<void> _save(List<HutatsuPluginInstalledRecord> records) {
    final sorted = [...records]..sort((a, b) => a.id.compareTo(b.id));
    return _store.write(
      jsonEncode(<String, dynamic>{
        'schemaVersion': 1,
        'plugins': [for (final record in sorted) record.toJson()],
      }),
    );
  }

  /// Mutasi menolak selama dokumen tersimpan mengandung
  /// record rusak: menulis ulang dari record sah saja
  /// akan menghapus record rusak diam-diam. Dokumen
  /// dipertahankan apa adanya sampai diperbaiki/dihapus
  /// di luar seam ini.
  HutatsuPluginInstallResult? _corruptRefusal(
    HutatsuPluginInstallState state,
  ) {
    if (state.droppedRecords == 0) return null;
    return const HutatsuPluginInstallResult(
      HutatsuPluginInstallDecision.storeCorrupt,
    );
  }

  /// Sapu artefak yatim (berkunci tanpa record) secara
  /// best-effort. Hanya aman dipanggil dengan daftar
  /// record lengkap dari dokumen tidak korup; kegagalan
  /// sapu tidak menggagalkan operasi utama dan artefak
  /// yatim tidak pernah aktif tanpa record.
  Future<int> _sweepOrphanArtifacts(
    List<HutatsuPluginInstalledRecord> records,
  ) async {
    try {
      final expected = {
        for (final record in records) _artifacts.keyFor(record.id),
      };
      var removed = 0;
      for (final key in await _artifacts.listKeys()) {
        if (expected.contains(key)) continue;
        try {
          await _artifacts.deleteKey(key);
          removed++;
        } catch (_) {
          // Yatim yang gagal dihapus dicoba lagi sapuan
          // berikutnya; tidak pernah aktif tanpa record.
        }
      }
      return removed;
    } catch (_) {
      return 0;
    }
  }

  /// Bersihkan artefak yatim bila dokumen tersimpan
  /// utuh. Menolak menyapu (0) bila ada record rusak,
  /// karena artefak record rusak itu masih mungkin
  /// milik data yang bisa dipulihkan.
  Future<int> cleanupOrphanArtifacts() {
    return _serialized(() async {
      final state = await _load();
      if (state.droppedRecords > 0) return 0;
      return _sweepOrphanArtifacts(state.records);
    });
  }

  /// Gate tahap non-hash sebelum fetch apa pun: gate
  /// fondasi dengan artefak belum ada berhenti di
  /// artifactMissing sesudah semua cek konteks/versi/
  /// URL/NSFW/sensitif/sideload ack+consent; cek
  /// hash-vs-manifest (yang di gate berjalan sesudah cek
  /// keberadaan artefak) dilakukan di sini supaya hash
  /// sideload yang salah juga nol fetch. Hasil
  /// artifactMissing berarti lolos tahap ini.
  HutatsuPluginGateResult _preFetchGate({
    required HutatsuPluginManifest manifest,
    required HutatsuPluginProvenance provenance,
    required Set<HutatsuPluginCapability> approvedCapabilities,
    required HutatsuPluginGateContext context,
    required bool sideloadWarningAcknowledged,
    required bool sideloadExplicitConsent,
    required String? sideloadExpectedSha256,
  }) {
    final isSideload = provenance == HutatsuPluginProvenance.sideload;
    final gate = hutatsuPluginGate(
      _contextWithConsent(context, approvedCapabilities),
      HutatsuPluginGateRequest(
        manifest: manifest,
        action: isSideload
            ? HutatsuPluginGateAction.sideload
            : HutatsuPluginGateAction.install,
        source: provenance.gateSource,
        consentBinding: HutatsuPluginConsentBinding.fromManifest(manifest),
        sideloadWarningAcknowledged: sideloadWarningAcknowledged,
        sideloadExplicitConsent: sideloadExplicitConsent,
        sideloadExpectedSha256: sideloadExpectedSha256,
      ),
    );
    if (gate.decision != HutatsuPluginGateDecision.artifactMissing) {
      return gate;
    }
    if (manifest.sha256.isEmpty) {
      return HutatsuPluginGateResult(
        HutatsuPluginGateDecision.hashMissing,
      );
    }
    if (!hutatsuPluginIsSha256(manifest.sha256)) {
      return HutatsuPluginGateResult(
        HutatsuPluginGateDecision.hashMalformed,
      );
    }
    if (isSideload) {
      final expected = sideloadExpectedSha256;
      if (expected == null || expected.isEmpty) {
        return HutatsuPluginGateResult(
          HutatsuPluginGateDecision.sideloadHashMissing,
        );
      }
      if (!hutatsuPluginIsSha256(expected)) {
        return HutatsuPluginGateResult(
          HutatsuPluginGateDecision.sideloadHashMalformed,
        );
      }
      if (expected != manifest.sha256) {
        return HutatsuPluginGateResult(
          HutatsuPluginGateDecision.sideloadHashMismatch,
        );
      }
    }
    return gate;
  }

  /// Penolakan konteks sebelum network apa pun: profil
  /// Anak/incognito/identitas belum termuat tidak boleh
  /// memicu fetch index/artefak sama sekali.
  HutatsuPluginGateDecision? _contextBlock(
    HutatsuPluginGateContext context,
  ) {
    if (!context.identityLoaded) {
      return HutatsuPluginGateDecision.identityNotLoaded;
    }
    if (context.isKids) return HutatsuPluginGateDecision.kidsProfile;
    if (context.isIncognito) return HutatsuPluginGateDecision.incognito;
    return null;
  }

  HutatsuPluginGateContext _contextWithConsent(
    HutatsuPluginGateContext context,
    Set<HutatsuPluginCapability> approvedCapabilities,
  ) {
    return HutatsuPluginGateContext(
      identityLoaded: context.identityLoaded,
      isKids: context.isKids,
      isIncognito: context.isIncognito,
      adultToggle18: context.adultToggle18,
      currentAppVersion: context.currentAppVersion,
      approvedCapabilities: approvedCapabilities,
    );
  }

  /// URL index wajib https kanonik bersih (tanpa query/
  /// user-info/fragmen), host publik, bukan blacklist —
  /// klasifikasi yang sama dengan entry/artefak manifest.
  String? _canonicalIndexUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.length > 2048) return null;
    final canonical = hutatsuPluginCanonicalHttpsUrl(
      trimmed,
      role: HutatsuPluginUrlRole.entryOrArtifact,
    );
    if (canonical == null || canonical != trimmed) return null;
    if (hutatsuPluginClassifyUrl(
          trimmed,
          role: HutatsuPluginUrlRole.entryOrArtifact,
        ) !=
        HutatsuPluginUrlClass.ok) {
      return null;
    }
    return trimmed;
  }

  /// Ambil + parse index dari URL pengguna. Provenance
  /// hasil preview selalu community (atau official hanya
  /// bila URL-nya index resmi bawaan).
  Future<HutatsuPluginIndexPreview> previewIndex(
    String indexUrl,
    HutatsuPluginGateContext context,
  ) {
    return _serialized(() async {
      final block = _contextBlock(context);
      if (block != null) {
        return HutatsuPluginIndexPreview(
          decision: HutatsuPluginInstallDecision.gateRejected,
          gateDecision: block,
        );
      }
      final canonical = _canonicalIndexUrl(indexUrl);
      if (canonical == null) {
        return const HutatsuPluginIndexPreview(
          decision: HutatsuPluginInstallDecision.invalidIndexUrl,
        );
      }
      final List<int> bytes;
      try {
        bytes = await _fetcher.fetch(
          canonical,
          maxBytes: hutatsuPluginIndexMaxBytes,
        );
      } on HutatsuPluginFetchException catch (error) {
        return HutatsuPluginIndexPreview(
          decision: HutatsuPluginInstallDecision.fetchFailed,
          fetchFailure: error.failure,
        );
      }
      final String raw;
      try {
        raw = utf8.decode(bytes);
      } on FormatException {
        return const HutatsuPluginIndexPreview(
          decision: HutatsuPluginInstallDecision.indexRejected,
          indexReject: HutatsuPluginIndexReject.notJsonObject,
        );
      }
      final parsed = hutatsuPluginParseIndex(raw, now: _now());
      final index = parsed.index;
      if (index == null) {
        return HutatsuPluginIndexPreview(
          decision: HutatsuPluginInstallDecision.indexRejected,
          indexReject: parsed.reject,
          manifestReject: parsed.manifestReject,
        );
      }
      return HutatsuPluginIndexPreview(
        decision: HutatsuPluginInstallDecision.ok,
        indexUrl: canonical,
        plugins: index.plugins,
      );
    });
  }

  HutatsuPluginProvenance provenanceForIndex(String indexUrl) =>
      hutatsuPluginOfficialIndexUrls.contains(indexUrl)
          ? HutatsuPluginProvenance.official
          : HutatsuPluginProvenance.community;

  /// Install manifest dari index (community/official).
  /// Hasil install tidak aktif untuk profil mana pun.
  Future<HutatsuPluginInstallResult> installFromIndex({
    required HutatsuPluginManifest manifest,
    required String indexUrl,
    required Set<HutatsuPluginCapability> approvedCapabilities,
    required HutatsuPluginGateContext context,
  }) {
    return _serialized(
      () => _install(
        manifest: manifest,
        provenance: provenanceForIndex(indexUrl),
        indexUrl: indexUrl,
        approvedCapabilities: approvedCapabilities,
        context: context,
        isUpdate: false,
        explicitUpdateConsent: false,
      ),
    );
  }

  /// Sideload manual: manifest dari tempelan pengguna,
  /// wajib peringatan diakui + persetujuan eksplisit +
  /// hash eksplisit sama manifest (gate fondasi).
  Future<HutatsuPluginInstallResult> sideload({
    required HutatsuPluginManifest manifest,
    required Set<HutatsuPluginCapability> approvedCapabilities,
    required HutatsuPluginGateContext context,
    required bool warningAcknowledged,
    required bool explicitConsent,
    required String? expectedSha256,
  }) {
    return _serialized(
      () => _install(
        manifest: manifest,
        provenance: HutatsuPluginProvenance.sideload,
        indexUrl: null,
        approvedCapabilities: approvedCapabilities,
        context: context,
        isUpdate: false,
        explicitUpdateConsent: false,
        sideloadWarningAcknowledged: warningAcknowledged,
        sideloadExplicitConsent: explicitConsent,
        sideloadExpectedSha256: expectedSha256,
      ),
    );
  }

  /// Update plugin terpasang ke manifest baru dari index.
  /// Ikatan persetujuan yang berubah wajib
  /// [explicitConsent] baru; hasil update nonaktif di
  /// semua profil.
  Future<HutatsuPluginInstallResult> updateFromIndex({
    required HutatsuPluginManifest manifest,
    required String indexUrl,
    required Set<HutatsuPluginCapability> approvedCapabilities,
    required bool explicitConsent,
    required HutatsuPluginGateContext context,
  }) {
    return _serialized(
      () => _install(
        manifest: manifest,
        provenance: provenanceForIndex(indexUrl),
        indexUrl: indexUrl,
        approvedCapabilities: approvedCapabilities,
        context: context,
        isUpdate: true,
        explicitUpdateConsent: explicitConsent,
      ),
    );
  }

  /// Update lewat sideload manual (gerbang sideload penuh).
  Future<HutatsuPluginInstallResult> updateViaSideload({
    required HutatsuPluginManifest manifest,
    required Set<HutatsuPluginCapability> approvedCapabilities,
    required HutatsuPluginGateContext context,
    required bool warningAcknowledged,
    required bool explicitConsent,
    required String? expectedSha256,
  }) {
    return _serialized(
      () => _install(
        manifest: manifest,
        provenance: HutatsuPluginProvenance.sideload,
        indexUrl: null,
        approvedCapabilities: approvedCapabilities,
        context: context,
        isUpdate: true,
        explicitUpdateConsent: explicitConsent,
        sideloadWarningAcknowledged: warningAcknowledged,
        sideloadExplicitConsent: explicitConsent,
        sideloadExpectedSha256: expectedSha256,
      ),
    );
  }

  Future<HutatsuPluginInstallResult> _install({
    required HutatsuPluginManifest manifest,
    required HutatsuPluginProvenance provenance,
    required String? indexUrl,
    required Set<HutatsuPluginCapability> approvedCapabilities,
    required HutatsuPluginGateContext context,
    required bool isUpdate,
    required bool explicitUpdateConsent,
    bool sideloadWarningAcknowledged = false,
    bool sideloadExplicitConsent = false,
    String? sideloadExpectedSha256,
  }) async {
    final block = _contextBlock(context);
    if (block != null) {
      return HutatsuPluginInstallResult(
        HutatsuPluginInstallDecision.gateRejected,
        gateDecision: block,
      );
    }
    if (provenance == HutatsuPluginProvenance.official &&
        (indexUrl == null ||
            !hutatsuPluginOfficialIndexUrls.contains(indexUrl))) {
      return const HutatsuPluginInstallResult(
        HutatsuPluginInstallDecision.officialIndexUnavailable,
      );
    }
    if (provenance != HutatsuPluginProvenance.sideload &&
        (indexUrl == null || _canonicalIndexUrl(indexUrl) != indexUrl)) {
      return const HutatsuPluginInstallResult(
        HutatsuPluginInstallDecision.invalidIndexUrl,
      );
    }
    // Persetujuan hanya boleh menyebut kemampuan manifest
    // ini; kemampuan asing ditolak, bukan disimpan.
    if (!approvedCapabilities.every(manifest.capabilities.contains)) {
      return const HutatsuPluginInstallResult(
        HutatsuPluginInstallDecision.gateRejected,
        gateDecision:
            HutatsuPluginGateDecision.sensitiveCapabilityNotApproved,
      );
    }
    final state = await _load();
    final corrupt = _corruptRefusal(state);
    if (corrupt != null) return corrupt;
    final existing = state.byId(manifest.id);
    if (!isUpdate && existing != null) {
      return HutatsuPluginInstallResult(
        HutatsuPluginInstallDecision.alreadyInstalled,
        record: existing,
      );
    }
    if (isUpdate && existing == null) {
      return const HutatsuPluginInstallResult(
        HutatsuPluginInstallDecision.notInstalled,
      );
    }
    if (!isUpdate && state.records.length >= hutatsuPluginMaxInstalled) {
      return const HutatsuPluginInstallResult(
        HutatsuPluginInstallDecision.tooManyPlugins,
      );
    }
    if (existing != null) {
      if (existing.manifest.kind != manifest.kind) {
        return HutatsuPluginInstallResult(
          HutatsuPluginInstallDecision.updateKindChanged,
          record: existing,
        );
      }
      final bindingChanged = !HutatsuPluginConsentBinding.fromManifest(
        existing.manifest,
      ).matches(manifest);
      // Ganti sumber (index/provenance) walau manifest
      // identik adalah perubahan kepercayaan: wajib
      // persetujuan eksplisit, tidak diam-diam pindah.
      final sourceChanged =
          existing.provenance != provenance ||
          existing.indexUrl != indexUrl;
      if (!bindingChanged && !sourceChanged) {
        return HutatsuPluginInstallResult(
          HutatsuPluginInstallDecision.noChange,
          record: existing,
        );
      }
      if ((bindingChanged || sourceChanged) && !explicitUpdateConsent) {
        return HutatsuPluginInstallResult(
          HutatsuPluginInstallDecision.updateConsentRequired,
          record: existing,
        );
      }
    }

    // Gate tahap non-hash dulu: NSFW tanpa toggle,
    // sensitif tanpa consent, minAppVersion terlalu baru,
    // URL terlarang, dan sideload ack/hash salah ditolak
    // dengan NOL fetch artefak/entry.
    final preGate = _preFetchGate(
      manifest: manifest,
      provenance: provenance,
      approvedCapabilities: approvedCapabilities,
      context: context,
      sideloadWarningAcknowledged: sideloadWarningAcknowledged,
      sideloadExplicitConsent: sideloadExplicitConsent,
      sideloadExpectedSha256: sideloadExpectedSha256,
    );
    if (preGate.decision != HutatsuPluginGateDecision.artifactMissing) {
      return HutatsuPluginInstallResult(
        HutatsuPluginInstallDecision.gateRejected,
        gateDecision: preGate.decision,
        manifestReject: preGate.manifestReject,
      );
    }

    // Ambil artefak + entry, verifikasi hash lewat gate,
    // baru catat. Kegagalan apa pun sebelum ini tidak
    // mengubah keadaan terpasang (termasuk update: versi
    // lama utuh).
    final List<int> artifactBytes;
    final List<int> entryBytes;
    try {
      artifactBytes = await _fetcher.fetch(
        manifest.artifactUrl,
        maxBytes: hutatsuPluginInstallArtifactMaxBytes,
      );
      entryBytes = await _fetcher.fetch(
        manifest.entryUrl,
        maxBytes: hutatsuPluginInstallEntryMaxBytes,
      );
    } on HutatsuPluginFetchException catch (error) {
      return HutatsuPluginInstallResult(
        HutatsuPluginInstallDecision.fetchFailed,
        fetchFailure: error.failure,
      );
    }
    if (entryBytes.isEmpty) {
      // Entry kosong tidak bisa di-pin bermakna; tolak
      // sebelum tercatat, sama seperti artefak kosong.
      return const HutatsuPluginInstallResult(
        HutatsuPluginInstallDecision.gateRejected,
        gateDecision: HutatsuPluginGateDecision.artifactEmpty,
      );
    }
    final isSideload = provenance == HutatsuPluginProvenance.sideload;
    final gate = hutatsuPluginGate(
      _contextWithConsent(context, approvedCapabilities),
      HutatsuPluginGateRequest(
        manifest: manifest,
        action: isSideload
            ? HutatsuPluginGateAction.sideload
            : HutatsuPluginGateAction.install,
        source: provenance.gateSource,
        artifactBytes: artifactBytes,
        consentBinding: HutatsuPluginConsentBinding.fromManifest(manifest),
        sideloadWarningAcknowledged: sideloadWarningAcknowledged,
        sideloadExplicitConsent: sideloadExplicitConsent,
        sideloadExpectedSha256: sideloadExpectedSha256,
      ),
    );
    if (!gate.isAllowed) {
      return HutatsuPluginInstallResult(
        HutatsuPluginInstallDecision.gateRejected,
        gateDecision: gate.decision,
        manifestReject: gate.manifestReject,
      );
    }

    final now = _now();
    final record = HutatsuPluginInstalledRecord(
      manifest: manifest,
      manifestSha256: hutatsuPluginManifestPin(manifest),
      entrySha256: hutatsuPluginSha256Hex(entryBytes),
      provenance: provenance,
      indexUrl: indexUrl,
      approvedCapabilities: approvedCapabilities,
      // Terpasang != aktif, termasuk sesudah update.
      enabledProfileIds: const {},
      installedAt: existing?.installedAt ?? now,
      updatedAt: now,
      sideloadWarningAcknowledged:
          isSideload && sideloadWarningAcknowledged,
    );
    // Byte artefak lama dibaca dulu supaya update yang
    // gagal simpan bisa mengembalikan artefak lama:
    // record lama tidak boleh mengklaim aktif dengan
    // artefak versi baru yang tidak cocok hash-nya.
    List<int>? previousArtifact;
    if (existing != null) {
      try {
        previousArtifact = await _artifacts.read(manifest.id);
      } catch (_) {
        return const HutatsuPluginInstallResult(
          HutatsuPluginInstallDecision.storeFailed,
        );
      }
    }
    try {
      await _artifacts.write(manifest.id, artifactBytes);
    } catch (_) {
      return const HutatsuPluginInstallResult(
        HutatsuPluginInstallDecision.storeFailed,
      );
    }
    final next = [
      for (final other in state.records)
        if (other.id != manifest.id) other,
      record,
    ];
    try {
      await _save(next);
    } catch (_) {
      // Rollback artefak: install baru dihapus, update
      // dikembalikan ke byte lama (atau dihapus bila
      // sebelumnya memang tidak ada) supaya record lama
      // yang dipertahankan tetap jujur soal artefaknya.
      // Rollback yang ikut gagal meninggalkan artefak
      // yatim/tidak cocok: aktivasi memverifikasi hash
      // dan fail-closed, sapuan berikutnya membersihkan
      // yang yatim.
      try {
        if (existing != null && previousArtifact != null) {
          await _artifacts.write(manifest.id, previousArtifact);
        } else {
          await _artifacts.delete(manifest.id);
        }
      } catch (_) {
        // Lihat catatan di atas; keadaan tercatat tetap
        // record lama/tidak ada record.
      }
      return const HutatsuPluginInstallResult(
        HutatsuPluginInstallDecision.storeFailed,
      );
    }
    await _sweepOrphanArtifacts(next);
    return HutatsuPluginInstallResult(
      HutatsuPluginInstallDecision.ok,
      record: record,
    );
  }

  /// Aktif/nonaktif per profil. Mengaktifkan melewati
  /// gate fondasi dari byte artefak tersimpan + persetujuan
  /// tercatat; Kids/incognito/identitas belum termuat
  /// tidak bisa mengaktifkan. Menonaktifkan selalu boleh
  /// (arah aman), termasuk dari profil Anak/incognito.
  Future<HutatsuPluginInstallResult> setEnabled({
    required String pluginId,
    required String profileId,
    required bool enabled,
    required HutatsuPluginGateContext context,
  }) {
    return _serialized(() async {
      if (profileId.isEmpty ||
          profileId.length > _maxProfileIdLength ||
          profileId.codeUnits.any((unit) => unit < 0x20 || unit == 0x7f)) {
        return const HutatsuPluginInstallResult(
          HutatsuPluginInstallDecision.notInstalled,
        );
      }
      final state = await _load();
      final corrupt = _corruptRefusal(state);
      if (corrupt != null) return corrupt;
      final record = state.byId(pluginId);
      if (record == null) {
        return const HutatsuPluginInstallResult(
          HutatsuPluginInstallDecision.notInstalled,
        );
      }
      if (!enabled) {
        if (!record.enabledProfileIds.contains(profileId)) {
          return HutatsuPluginInstallResult(
            HutatsuPluginInstallDecision.ok,
            record: record,
          );
        }
        final updated = record.copyWith(
          enabledProfileIds: {...record.enabledProfileIds}
            ..remove(profileId),
        );
        try {
          await _save([
            for (final other in state.records)
              if (other.id == pluginId) updated else other,
          ]);
        } catch (_) {
          return const HutatsuPluginInstallResult(
            HutatsuPluginInstallDecision.storeFailed,
          );
        }
        return HutatsuPluginInstallResult(
          HutatsuPluginInstallDecision.ok,
          record: updated,
        );
      }
      final block = _contextBlock(context);
      if (block != null) {
        return HutatsuPluginInstallResult(
          HutatsuPluginInstallDecision.gateRejected,
          gateDecision: block,
          record: record,
        );
      }
      if (record.enabledProfileIds.length >= _maxEnabledProfiles &&
          !record.enabledProfileIds.contains(profileId)) {
        return HutatsuPluginInstallResult(
          HutatsuPluginInstallDecision.tooManyPlugins,
          record: record,
        );
      }
      final List<int>? artifactBytes;
      try {
        artifactBytes = await _artifacts.read(pluginId);
      } catch (_) {
        return HutatsuPluginInstallResult(
          HutatsuPluginInstallDecision.storeFailed,
          record: record,
        );
      }
      if (artifactBytes == null) {
        return HutatsuPluginInstallResult(
          HutatsuPluginInstallDecision.artifactMissingLocal,
          record: record,
        );
      }
      final isSideload =
          record.provenance == HutatsuPluginProvenance.sideload;
      // Aktivasi sideload memakai bukti persetujuan
      // tercatat (peringatan diakui + hash manifest) pada
      // aksi sideload gate; aktivasi index memakai aksi
      // activate. Keduanya memverifikasi hash artefak
      // tersimpan dan persetujuan sensitif tercatat.
      final gate = hutatsuPluginGate(
        _contextWithConsent(context, record.approvedCapabilities),
        HutatsuPluginGateRequest(
          manifest: record.manifest,
          action: isSideload
              ? HutatsuPluginGateAction.sideload
              : HutatsuPluginGateAction.activate,
          source: record.provenance.gateSource,
          artifactBytes: artifactBytes,
          consentBinding:
              HutatsuPluginConsentBinding.fromManifest(record.manifest),
          sideloadWarningAcknowledged:
              record.sideloadWarningAcknowledged,
          sideloadExplicitConsent: isSideload,
          sideloadExpectedSha256: isSideload ? record.manifest.sha256 : null,
        ),
      );
      if (!gate.isAllowed) {
        return HutatsuPluginInstallResult(
          HutatsuPluginInstallDecision.gateRejected,
          gateDecision: gate.decision,
          manifestReject: gate.manifestReject,
          record: record,
        );
      }
      final updated = record.copyWith(
        enabledProfileIds: {...record.enabledProfileIds, profileId},
      );
      try {
        await _save([
          for (final other in state.records)
            if (other.id == pluginId) updated else other,
        ]);
      } catch (_) {
        return const HutatsuPluginInstallResult(
          HutatsuPluginInstallDecision.storeFailed,
        );
      }
      return HutatsuPluginInstallResult(
        HutatsuPluginInstallDecision.ok,
        record: updated,
      );
    });
  }

  /// Uninstall: record dihapus dan disimpan DULU, baru
  /// artefak dihapus. Gagal simpan = tidak ada yang
  /// berubah (record+artefak utuh, status aktif jujur);
  /// gagal hapus artefak sesudah record hilang
  /// dilaporkan storeFailed dan artefak yatimnya
  /// dibersihkan sapuan berikutnya. Wajib konteks gate
  /// tidak terblokir: Kids/incognito/identitas belum
  /// termuat tidak bisa uninstall (menonaktifkan lewat
  /// [setEnabled] tetap selalu boleh).
  Future<HutatsuPluginInstallResult> uninstall(
    String pluginId, {
    required HutatsuPluginGateContext context,
  }) {
    return _serialized(() async {
      final block = _contextBlock(context);
      if (block != null) {
        return HutatsuPluginInstallResult(
          HutatsuPluginInstallDecision.gateRejected,
          gateDecision: block,
        );
      }
      final state = await _load();
      final corrupt = _corruptRefusal(state);
      if (corrupt != null) return corrupt;
      final record = state.byId(pluginId);
      if (record == null) {
        return const HutatsuPluginInstallResult(
          HutatsuPluginInstallDecision.notInstalled,
        );
      }
      final next = [
        for (final other in state.records)
          if (other.id != pluginId) other,
      ];
      try {
        await _save(next);
      } catch (_) {
        return HutatsuPluginInstallResult(
          HutatsuPluginInstallDecision.storeFailed,
          record: record,
        );
      }
      try {
        await _artifacts.delete(pluginId);
      } catch (_) {
        return HutatsuPluginInstallResult(
          HutatsuPluginInstallDecision.storeFailed,
          record: record,
        );
      }
      await _sweepOrphanArtifacts(next);
      return HutatsuPluginInstallResult(
        HutatsuPluginInstallDecision.ok,
        record: record,
      );
    });
  }

  /// Apakah plugin aktif untuk profil pada konteks ini.
  /// Ini cek sinkron untuk UI; seam eksekusi nanti wajib
  /// melewati gate fondasi penuh (termasuk hash artefak
  /// dan minAppVersion) sebelum menjalankan apa pun.
  /// Fail-closed: Kids/incognito/identitas belum termuat,
  /// NSFW tanpa toggle 18+, atau persetujuan sensitif
  /// tercatat tidak lagi mencakup manifest = tidak aktif,
  /// walau profil tercatat mengaktifkannya.
  bool isActiveFor(
    HutatsuPluginInstalledRecord record, {
    required String profileId,
    required HutatsuPluginGateContext context,
  }) {
    if (!record.enabledProfileIds.contains(profileId)) return false;
    if (_contextBlock(context) != null) return false;
    if (record.manifest.nsfw && !context.adultToggle18) return false;
    if (!record.approvedCapabilities
        .containsAll(record.manifest.sensitiveCapabilities)) {
      return false;
    }
    return record.manifestSha256 ==
        hutatsuPluginManifestPin(record.manifest);
  }
}
