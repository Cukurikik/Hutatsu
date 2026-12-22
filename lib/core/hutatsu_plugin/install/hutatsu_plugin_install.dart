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
///   aplikasi ([hutatsuPluginOfficialIndexUrl]) —
///   pengguna tidak bisa mengklaim official.
/// - Update = manifest baru: bila ikatan persetujuan
///   berubah (versi/kemampuan/hash/URL/nama/author/
///   minAppVersion/NSFW/jenis), wajib persetujuan eksplisit
///   baru dan plugin nonaktif di semua profil sampai
///   diaktifkan ulang.
/// - Record tersimpan yang rusak/tidak cocok pin hash
///   manifest-nya dibuang saat dimuat (dihitung, tidak
///   diam-diam dianggap terpasang). Selama ada record
///   rusak, install/update/enable menolak
///   (storeCorrupt), tetapi arah aman tetap jalan:
///   menonaktifkan dan uninstall record SAH boleh, dan
///   penulisan ulang dokumen mempertahankan entri rusak
///   mentah apa adanya (byte persis, urutan sama) supaya
///   record rusak tidak terhapus diam-diam dan record
///   sah tidak terkunci selamanya.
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

/// Index plugin resmi Hutatsu yang diterbitkan dari
/// sumber `plugins/official/` di repo (registry +
/// generator `tool/generate_official_plugin_index.dart`,
/// publish ke R2 prefix `ext-index/plugins/`; runbook
/// `plugins/official/README.md`). Satu-satunya URL
/// berprovenance official; index URL dari pengguna
/// selalu community walau host/path-nya mirip.
const String hutatsuPluginOfficialIndexUrl =
    'https://hutatsu-assets.njirlah.workers.dev'
    '/ext-index/plugins/index.json';

/// Himpunan index resmi bawaan aplikasi (persis
/// [hutatsuPluginOfficialIndexUrl]).
const Set<String> hutatsuPluginOfficialIndexUrls = <String>{
  hutatsuPluginOfficialIndexUrl,
};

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
    'entrySha256': manifest.entrySha256,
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
    Map<String, Set<HutatsuPluginCapability>>
        consentByProfile = const {},
    required Set<String> enabledProfileIds,
    required this.installedAt,
    required this.updatedAt,
    required this.sideloadWarningAcknowledged,
  })  : approvedCapabilities = Set.unmodifiable(approvedCapabilities),
        consentByProfile =
            Map<String, Set<HutatsuPluginCapability>>.unmodifiable(
          {
            for (final entry in consentByProfile.entries)
              entry.key:
                  Set<HutatsuPluginCapability>.unmodifiable(
                entry.value,
              ),
          },
        ),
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
  /// manifest persis ini (gabungan semua profil;
  /// otoritas aktivasi adalah [consentByProfile]).
  final Set<HutatsuPluginCapability> approvedCapabilities;

  /// Persetujuan sensitif per profil (`owner:profileId`)
  /// untuk manifest persis ini. Profil tanpa entri yang
  /// mencakup semua kemampuan sensitif tidak boleh
  /// mengaktifkan; consent profil lain tidak diwarisi.
  /// Record lama tanpa field ini terbaca kosong =
  /// wajib consent ulang sebelum aktivasi sensitif.
  final Map<String, Set<HutatsuPluginCapability>>
      consentByProfile;

  /// True bila profil ini sendiri sudah menyetujui
  /// setiap kemampuan sensitif manifest persis ini
  /// (manifest tanpa sensitif selalu true).
  bool consentCoversProfile(String profileId) {
    final sensitive = manifest.sensitiveCapabilities;
    if (sensitive.isEmpty) return true;
    final approved = consentByProfile[profileId];
    return approved != null &&
        sensitive.every(approved.contains);
  }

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
    Map<String, Set<HutatsuPluginCapability>>?
        consentByProfile,
    Set<HutatsuPluginCapability>? approvedCapabilities,
  }) {
    return HutatsuPluginInstalledRecord(
      manifest: manifest,
      manifestSha256: manifestSha256,
      entrySha256: entrySha256,
      provenance: provenance,
      indexUrl: indexUrl,
      approvedCapabilities:
          approvedCapabilities ?? this.approvedCapabilities,
      consentByProfile:
          consentByProfile ?? this.consentByProfile,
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
        'consentByProfile': {
          for (final entry in consentByProfile.entries)
            entry.key: [
              for (final c in entry.value) c.wireName,
            ]..sort(),
        },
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
    // Record lama tanpa consentByProfile tetap terbaca
    // (consent per profil kosong = consent ulang untuk
    // aktivasi sensitif); field lain tetap ketat.
    final keys = raw.keys.toSet();
    final legacy = keys.length == fields.length &&
        keys.containsAll(fields);
    final current = keys.length == fields.length + 1 &&
        keys.containsAll(fields) &&
        keys.contains('consentByProfile');
    if (!legacy && !current) {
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
    final consentByProfile =
        <String, Set<HutatsuPluginCapability>>{};
    if (current) {
      final consentRaw = raw['consentByProfile'];
      if (consentRaw is! Map<String, dynamic> ||
          consentRaw.length > _maxEnabledProfiles) {
        return null;
      }
      for (final entry in consentRaw.entries) {
        final profileId = entry.key;
        if (profileId.isEmpty ||
            profileId.length > _maxProfileIdLength ||
            profileId.codeUnits
                .any((unit) => unit < 0x20 || unit == 0x7f)) {
          return null;
        }
        final wires = entry.value;
        if (wires is! List) return null;
        final caps = <HutatsuPluginCapability>{};
        for (final wire in wires) {
          if (wire is! String) return null;
          final capability =
              hutatsuPluginCapabilityFromWire(wire);
          if (capability == null ||
              !manifest.capabilities.contains(capability) ||
              !caps.add(capability)) {
            return null;
          }
        }
        consentByProfile[profileId] = caps;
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
      consentByProfile: consentByProfile,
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

  /// Dokumen tersimpan mengandung record rusak;
  /// install/update/enable ditolak. Menonaktifkan dan
  /// uninstall record sah tetap boleh dengan entri
  /// rusak dipertahankan mentah apa adanya.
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

/// Satu entri dokumen tersimpan dalam urutan dokumen:
/// record sah, atau entri rusak yang dipertahankan
/// mentah ([rawCorrupt] adalah substring persis dari
/// dokumen tersimpan, byte tidak diubah saat dokumen
/// ditulis ulang oleh disable/uninstall record sah).
class _DocumentEntry {
  const _DocumentEntry.valid(this.record)
    : rawCorrupt = null,
      parsedButDropped = null,
      wasExcess = false;

  const _DocumentEntry.corrupt(
    this.rawCorrupt, {
    this.parsedButDropped,
    this.wasExcess = false,
  }) : record = null;

  final HutatsuPluginInstalledRecord? record;
  final String? rawCorrupt;

  /// Record yang ter-parse sah tetapi dibuang saat muat
  /// karena id-nya duplikat record sah sebelumnya.
  /// Dipakai guard uninstall: duplikat id yang sama
  /// dengan plugin yang di-uninstall ikut terhapus
  /// (persetujuan uninstall id itu), bukan bangkit
  /// menjadi record sah pada muat berikutnya.
  final HutatsuPluginInstalledRecord? parsedButDropped;

  /// Entri di luar cap muat 32: tidak di-parse saat
  /// muat. Guard uninstall hanya mem-parse entri
  /// batas yang akan masuk cap sesudah penghapusan.
  final bool wasExcess;

  bool get isCorrupt => record == null;
}

/// Hasil muat internal: keadaan publik + entri dokumen
/// berurutan untuk penulisan ulang yang mempertahankan
/// entri rusak mentah. Dokumen yang rusak menyeluruh
/// (bukan JSON/skema salah/terlalu besar/gagal baca)
/// tidak punya entri dan tidak punya record sah, jadi
/// tidak ada record sah yang terkunci olehnya.
class _LoadedDocument {
  const _LoadedDocument(this.state, this.entries);

  final HutatsuPluginInstallState state;
  final List<_DocumentEntry> entries;
}

int _skipJsonWhitespace(String source, int index) {
  var i = index;
  while (i < source.length &&
      (source[i] == ' ' ||
          source[i] == '\n' ||
          source[i] == '\r' ||
          source[i] == '\t')) {
    i++;
  }
  return i;
}

/// Indeks sesudah string JSON yang mulai di [index]
/// (tanda kutip pembuka), atau null bila tidak tertutup.
int? _scanJsonString(String source, int index) {
  var i = index + 1;
  while (i < source.length) {
    final char = source[i];
    if (char == '\\') {
      i += 2;
      continue;
    }
    if (char == '"') return i + 1;
    i++;
  }
  return null;
}

/// Indeks sesudah nilai JSON yang mulai di [index].
/// Dokumen sudah lolos jsonDecode sebelum pemindai ini
/// dipakai; pemindai hanya mencari batas substring.
int? _scanJsonValue(String source, int index) {
  final start = _skipJsonWhitespace(source, index);
  if (start >= source.length) return null;
  final char = source[start];
  if (char == '"') return _scanJsonString(source, start);
  if (char == '{' || char == '[') {
    var depth = 0;
    var i = start;
    while (i < source.length) {
      final current = source[i];
      if (current == '"') {
        final end = _scanJsonString(source, i);
        if (end == null) return null;
        i = end;
        continue;
      }
      if (current == '{' || current == '[') depth++;
      if (current == '}' || current == ']') {
        depth--;
        if (depth == 0) return i + 1;
      }
      i++;
    }
    return null;
  }
  var i = start;
  while (i < source.length &&
      !',}] \t\n\r'.contains(source[i])) {
    i++;
  }
  return i > start ? i : null;
}

/// Substring mentah tiap elemen array `plugins` dalam
/// urutan dokumen, persis byte aslinya. Null bila
/// pemindaian gagal/jumlah tidak cocok; pemanggil
/// jatuh ke jsonEncode nilai ter-decode (isi sama,
/// format bisa berbeda) — hanya jalur cadangan untuk
/// dokumen yang sudah lolos jsonDecode+skema.
List<String>? _pluginEntryRawSpans(
  String document,
  int expectedCount,
) {
  try {
    var i = _skipJsonWhitespace(document, 0);
    if (i >= document.length || document[i] != '{') return null;
    i++;
    List<String>? spans;
    while (true) {
      i = _skipJsonWhitespace(document, i);
      if (i < document.length && document[i] == '}') break;
      if (i >= document.length || document[i] != '"') return null;
      final keyEnd = _scanJsonString(document, i);
      if (keyEnd == null) return null;
      final key = jsonDecode(document.substring(i, keyEnd));
      i = _skipJsonWhitespace(document, keyEnd);
      if (i >= document.length || document[i] != ':') return null;
      i = _skipJsonWhitespace(document, i + 1);
      if (key == 'plugins' &&
          i < document.length &&
          document[i] == '[') {
        // Kunci duplikat: jsonDecode memakai yang
        // terakhir, jadi span juga yang terakhir.
        spans = <String>[];
        i++;
        while (true) {
          i = _skipJsonWhitespace(document, i);
          if (i < document.length && document[i] == ']') {
            i++;
            break;
          }
          final end = _scanJsonValue(document, i);
          if (end == null) return null;
          spans.add(document.substring(i, end));
          i = _skipJsonWhitespace(document, end);
          if (i < document.length && document[i] == ',') {
            i++;
            continue;
          }
          if (i < document.length && document[i] == ']') {
            i++;
            break;
          }
          return null;
        }
      } else {
        if (key == 'plugins') spans = null;
        final end = _scanJsonValue(document, i);
        if (end == null) return null;
        i = end;
      }
      i = _skipJsonWhitespace(document, i);
      if (i < document.length && document[i] == ',') {
        i++;
        continue;
      }
      if (i < document.length && document[i] == '}') break;
      return null;
    }
    if (spans == null || spans.length != expectedCount) {
      return null;
    }
    return spans;
  } catch (_) {
    return null;
  }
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

  Future<HutatsuPluginInstallState> load() =>
      _serialized(() async => (await _load()).state);

  Future<_LoadedDocument> _load() async {
    final String? document;
    try {
      document = await _store.read();
    } catch (_) {
      return const _LoadedDocument(
        HutatsuPluginInstallState(records: [], droppedRecords: 1),
        [],
      );
    }
    if (document == null || document.isEmpty) {
      return const _LoadedDocument(
        HutatsuPluginInstallState(records: [], droppedRecords: 0),
        [],
      );
    }
    if (document.length > hutatsuPluginInstallDocumentMaxChars) {
      return const _LoadedDocument(
        HutatsuPluginInstallState(records: [], droppedRecords: 1),
        [],
      );
    }
    Object? decoded;
    try {
      decoded = jsonDecode(document);
    } on FormatException {
      return const _LoadedDocument(
        HutatsuPluginInstallState(records: [], droppedRecords: 1),
        [],
      );
    }
    if (decoded is! Map<String, dynamic> ||
        decoded.length != 2 ||
        decoded['schemaVersion'] != 1 ||
        decoded['plugins'] is! List) {
      return const _LoadedDocument(
        HutatsuPluginInstallState(records: [], droppedRecords: 1),
        [],
      );
    }
    final rawPlugins = decoded['plugins'] as List;
    final spans = _pluginEntryRawSpans(document, rawPlugins.length);
    final records = <HutatsuPluginInstalledRecord>[];
    final entries = <_DocumentEntry>[];
    final seenIds = <String>{};
    // Cap muat sama dengan cap install: kelebihan dari
    // 32 record adalah korup terhitung dan tidak
    // di-parse lebih jauh. Entri rusak (termasuk
    // kelebihan cap dan duplikat) dipertahankan mentah
    // dalam urutan dokumen untuk penulisan ulang oleh
    // disable/uninstall record sah.
    var dropped = rawPlugins.length > hutatsuPluginMaxInstalled
        ? rawPlugins.length - hutatsuPluginMaxInstalled
        : 0;
    for (var i = 0; i < rawPlugins.length; i++) {
      final rawSpan = spans?[i] ?? jsonEncode(rawPlugins[i]);
      if (i >= hutatsuPluginMaxInstalled) {
        entries.add(
          _DocumentEntry.corrupt(rawSpan, wasExcess: true),
        );
        continue;
      }
      final record =
          HutatsuPluginInstalledRecord.fromJson(rawPlugins[i]);
      if (record == null || !seenIds.add(record.id)) {
        dropped++;
        entries.add(
          _DocumentEntry.corrupt(
            rawSpan,
            parsedButDropped: record,
          ),
        );
        continue;
      }
      records.add(record);
      entries.add(_DocumentEntry.valid(record));
    }
    records.sort((a, b) => a.id.compareTo(b.id));
    return _LoadedDocument(
      HutatsuPluginInstallState(
        records: List.unmodifiable(records),
        droppedRecords: dropped,
      ),
      List.unmodifiable(entries),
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

  /// Tulis ulang dokumen dari entri berurutan: record
  /// sah di-encode dari bentuk kanoniknya, entri rusak
  /// disisipkan mentah persis byte aslinya dan urutan
  /// entri tidak berubah, sehingga klasifikasi muat
  /// berikutnya (duplikat/cap) tidak bergeser.
  Future<void> _saveEntries(List<_DocumentEntry> entries) {
    final parts = [
      for (final entry in entries)
        entry.record != null
            ? jsonEncode(entry.record!.toJson())
            : entry.rawCorrupt!,
    ];
    return _store.write(
      '{"schemaVersion":1,"plugins":[${parts.join(',')}]}',
    );
  }

  /// Install/update/enable menolak selama dokumen
  /// tersimpan mengandung record rusak. Arah aman
  /// (menonaktifkan/uninstall record sah) tidak lewat
  /// penolakan ini: keduanya menulis ulang lewat
  /// [_saveEntries] yang mempertahankan entri rusak
  /// mentah apa adanya.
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
      final state = (await _load()).state;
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
        // Plugin NSFW tidak ditampilkan di daftar pilih
        // selama toggle 18+ mati; gate install tetap
        // menolaknya juga bila manifest diteruskan
        // lewat jalur lain.
        plugins: [
          for (final plugin in index.plugins)
            if (context.adultToggle18 || !plugin.nsfw) plugin,
        ],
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
    String? consentProfileId,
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
        consentProfileId: consentProfileId,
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
    String? consentProfileId,
  }) {
    return _serialized(
      () => _install(
        manifest: manifest,
        provenance: HutatsuPluginProvenance.sideload,
        indexUrl: null,
        approvedCapabilities: approvedCapabilities,
        context: context,
        isUpdate: false,
        consentProfileId: consentProfileId,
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
    String? consentProfileId,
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
        consentProfileId: consentProfileId,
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
    String? consentProfileId,
  }) {
    return _serialized(
      () => _install(
        manifest: manifest,
        provenance: HutatsuPluginProvenance.sideload,
        indexUrl: null,
        approvedCapabilities: approvedCapabilities,
        context: context,
        isUpdate: true,
        consentProfileId: consentProfileId,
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
    String? consentProfileId,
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
    final state = (await _load()).state;
    final corrupt = _corruptRefusal(state);
    if (corrupt != null) return corrupt;
    final existing = state.byId(manifest.id);
    if (!isUpdate && existing != null) {
      // Reinstall identik dengan consent profil baru:
      // catat consent profil itu saja (manifest persis
      // sama; binding beda wajib jalur update).
      final sameBinding =
          HutatsuPluginConsentBinding.fromManifest(
            existing.manifest,
          ).matches(manifest);
      if (sameBinding &&
          consentProfileId != null &&
          consentProfileId.isNotEmpty &&
          consentProfileId.length <= _maxProfileIdLength &&
          approvedCapabilities.isNotEmpty &&
          !existing.consentCoversProfile(
            consentProfileId,
          )) {
        final updated = existing.copyWith(
          approvedCapabilities: {
            ...existing.approvedCapabilities,
            ...approvedCapabilities,
          },
          consentByProfile: {
            ...existing.consentByProfile,
            consentProfileId: approvedCapabilities,
          },
        );
        try {
          await _save([
            for (final other in state.records)
              if (other.id == manifest.id) updated else other,
          ]);
        } catch (_) {
          return HutatsuPluginInstallResult(
            HutatsuPluginInstallDecision.storeFailed,
            record: existing,
          );
        }
        return HutatsuPluginInstallResult(
          HutatsuPluginInstallDecision.alreadyInstalled,
          record: updated,
        );
      }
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
      // Consent tercatat hanya untuk profil yang
      // menyetujui manifest persis ini; update ubah
      // binding membuang consent profil lain (wajib
      // consent ulang) dan mulai nonaktif.
      consentByProfile:
          consentProfileId == null ||
                  consentProfileId.isEmpty ||
                  consentProfileId.length >
                      _maxProfileIdLength
              ? const {}
              : {consentProfileId: approvedCapabilities},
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
  /// tidak bisa mengaktifkan, dan dokumen korup menolak
  /// pengaktifan (storeCorrupt). Menonaktifkan selalu
  /// boleh (arah aman), termasuk dari profil
  /// Anak/incognito dan saat dokumen mengandung entri
  /// rusak: entri rusak dipertahankan mentah apa adanya
  /// saat dokumen ditulis ulang.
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
      final loaded = await _load();
      final state = loaded.state;
      if (enabled) {
        final corrupt = _corruptRefusal(state);
        if (corrupt != null) return corrupt;
      }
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
          if (state.droppedRecords == 0) {
            await _save([
              for (final other in state.records)
                if (other.id == pluginId) updated else other,
            ]);
          } else {
            await _saveEntries([
              for (final entry in loaded.entries)
                if (entry.record?.id == pluginId)
                  _DocumentEntry.valid(updated)
                else
                  entry,
            ]);
          }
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
      // Aktivasi sensitif wajib consent profil ini
      // sendiri untuk manifest persis ini; consent
      // profil lain / record lama tanpa scope tidak
      // cukup (wajib consent ulang).
      if (!record.consentCoversProfile(profileId)) {
        return HutatsuPluginInstallResult(
          HutatsuPluginInstallDecision.gateRejected,
          gateDecision: HutatsuPluginGateDecision
              .sensitiveCapabilityNotApproved,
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
        _contextWithConsent(
          context,
          record.consentByProfile[profileId] ??
              const <HutatsuPluginCapability>{},
        ),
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

  /// Entri dokumen sesudah uninstall [pluginId], atau
  /// null bila uninstall harus menolak storeCorrupt.
  /// Simulasi klasifikasi muat berikutnya atas entri
  /// hasil: entri rusak yang dipertahankan tidak boleh
  /// berubah menjadi record sah hanya karena
  /// penghapusan menggeser cap/duplikat. Duplikat sah
  /// ber-id sama dengan plugin yang di-uninstall ikut
  /// terhapus (persetujuan uninstall id itu mencakup
  /// salinannya; membiarkannya berarti plugin bangkit
  /// lagi). Entri kelebihan cap yang akan masuk cap
  /// dan ter-parse sah ber-id lain menolak uninstall
  /// (fail-closed; menonaktifkan tetap boleh), karena
  /// menghapusnya tanpa persetujuan atau
  /// mempromosikannya diam-diam sama-sama salah.
  /// Hanya entri batas yang bergeser masuk cap yang
  /// di-parse di sini, bukan seluruh kelebihan cap.
  List<_DocumentEntry>? _entriesAfterUninstall(
    List<_DocumentEntry> entries,
    String pluginId,
  ) {
    final next = [
      for (final entry in entries)
        if (entry.record?.id != pluginId) entry,
    ];
    while (true) {
      final seenIds = <String>{};
      _DocumentEntry? sameIdDuplicate;
      var promotesOther = false;
      final limit = next.length < hutatsuPluginMaxInstalled
          ? next.length
          : hutatsuPluginMaxInstalled;
      for (var i = 0; i < limit; i++) {
        final entry = next[i];
        final record = entry.record;
        if (record != null) {
          seenIds.add(record.id);
          continue;
        }
        var parsed = entry.parsedButDropped;
        if (parsed == null && entry.wasExcess) {
          try {
            parsed = HutatsuPluginInstalledRecord.fromJson(
              jsonDecode(entry.rawCorrupt!),
            );
          } catch (_) {
            parsed = null;
          }
        }
        if (parsed == null || seenIds.contains(parsed.id)) {
          continue;
        }
        if (parsed.id == pluginId) {
          sameIdDuplicate = entry;
        } else {
          promotesOther = true;
        }
        break;
      }
      if (promotesOther) return null;
      if (sameIdDuplicate == null) return next;
      next.remove(sameIdDuplicate);
    }
  }

  /// Uninstall: record dihapus dan disimpan DULU, baru
  /// artefak dihapus. Gagal simpan = tidak ada yang
  /// berubah (record+artefak utuh, status aktif jujur);
  /// gagal hapus artefak sesudah record hilang
  /// dilaporkan storeFailed dan artefak yatimnya
  /// dibersihkan sapuan berikutnya. Wajib konteks gate
  /// tidak terblokir: Kids/incognito/identitas belum
  /// termuat tidak bisa uninstall (menonaktifkan lewat
  /// [setEnabled] tetap selalu boleh). Dokumen yang
  /// mengandung entri rusak tidak mengunci uninstall
  /// record sah: entri rusak dipertahankan mentah apa
  /// adanya dan sapuan artefak yatim dilewati selama
  /// entri rusak masih ada (artefaknya mungkin milik
  /// data yang bisa dipulihkan).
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
      final loaded = await _load();
      final state = loaded.state;
      final record = state.byId(pluginId);
      if (record == null) {
        return const HutatsuPluginInstallResult(
          HutatsuPluginInstallDecision.notInstalled,
        );
      }
      final nextEntries = _entriesAfterUninstall(
        loaded.entries,
        pluginId,
      );
      if (nextEntries == null) {
        return HutatsuPluginInstallResult(
          HutatsuPluginInstallDecision.storeCorrupt,
          record: record,
        );
      }
      final next = [
        for (final entry in nextEntries)
          if (entry.record != null) entry.record!,
      ];
      try {
        if (state.droppedRecords == 0) {
          await _save(next);
        } else {
          await _saveEntries(nextEntries);
        }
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
      // Sapuan yatim hanya bila tidak ada entri rusak
      // tersisa; artefak entri rusak tidak boleh ikut
      // terhapus diam-diam.
      if (nextEntries.every((entry) => !entry.isCorrupt)) {
        await _sweepOrphanArtifacts(next);
      }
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
