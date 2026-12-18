/// Update terkelola ekstensi/plugin Hutatsu (antrean
/// ekstensi terkelola tahap 2.2): cek versi, pin hash
/// entry, rollback satu versi, changelog ekstensi.
///
/// Lapisan fondasi Dart murni, pola sama sideload/seam
/// eksekusi: install manager + seam UI (box5) dan seam
/// eksekusi deklaratif `entrySha256` wajib di manifest
/// (box7) belum merge ke branch ini, jadi modul ini
/// dibangun di atas gate fondasi yang sudah ada dan
/// mewajibkan pin `entrySha256` eksplisit sebagai
/// parameter terikat persetujuan. Saat merge, pin wajib
/// dicocokkan dengan `entrySha256` manifest box7 dan
/// hasil apply/rollback wajib melewati seam eksekusi
/// fase install+load sebelum aktivasi; modul ini tidak
/// menjalankan kode apa pun dan tidak mengklaimnya.
///
/// Jaminan inti:
/// - Kids/incognito/identitas belum termuat fail-closed
///   di cek, apply, dan rollback, diperiksa sebelum isi
///   kandidat/changelog ditafsirkan.
/// - Update hanya versi semver yang benar-benar lebih
///   baru untuk id+jenis yang sama; versi sama dengan
///   hash beda (republish) dan downgrade ditolak.
/// - Apply atomik dari sudut pandang pemanggil: semua
///   verifikasi (gate install penuh, hash artefak, pin
///   hash entry, identitas entry deklaratif, changelog
///   ketat berisi versi tujuan, binding persetujuan
///   manifest persis) selesai dulu; gagal apa pun
///   mengembalikan state asal yang sama persis
///   (`identical`), versi terpasang tidak rusak.
/// - Sesudah apply, versi lama menjadi satu-satunya
///   slot rollback; rollback memverifikasi ulang hash
///   slot tersimpan + gate aktivasi + binding sebelum
///   menukar, dan versi yang tergeser menjadi slot
///   rollback berikutnya (roll-forward satu versi).
/// - Plugin tanpa kredensial: field kredensial ditolak
///   di changelog, entry, dan state tersimpan; tidak
///   ada jalur kredensial di modul ini.
library;

import 'dart:convert';

import '../hutatsu_plugin_artifact.dart';
import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import '../hutatsu_plugin_strict_json.dart';
import '../hutatsu_plugin_url.dart';

/// Batas artefak update: sama sideload (16 MiB), lebih
/// ketat dari batas hash gate (64 MiB), supaya state
/// tersimpan (artefak+entry dua slot) tetap wajar.
const int hutatsuPluginUpdateArtifactMaxBytes = 16 * 1024 * 1024;

/// Batas entry deklaratif update: sama seam eksekusi.
const int hutatsuPluginUpdateEntryMaxBytes = 1024 * 1024;

/// Batas dokumen changelog ekstensi.
const int hutatsuPluginChangelogMaxBytes = 64 * 1024;
const int hutatsuPluginChangelogMaxEntries = 64;
const int hutatsuPluginChangelogMaxNotesLength = 2000;
const int hutatsuPluginChangelogSchemaVersion = 1;
const int hutatsuPluginUpdateStateSchemaVersion = 1;

/// Satu versi terpasang: manifest + byte artefak/entry
/// + pin hash entry yang disetujui saat versi ini
/// dipasang. Konstruktor publik hanya menyalin
/// defensif; integritas (hash artefak = manifest,
/// hash entry = pin, struktur manifest) diverifikasi
/// ulang di setiap operasi, jadi slot yang dibangun
/// manual/rusak tidak pernah lolos diam-diam.
class HutatsuPluginInstalledVersion {
  HutatsuPluginInstalledVersion({
    required this.manifest,
    required List<int> artifactBytes,
    required List<int> entryBytes,
    required this.entrySha256,
  })  : artifactBytes = List.unmodifiable(artifactBytes),
        entryBytes = List.unmodifiable(entryBytes);

  final HutatsuPluginManifest manifest;
  final List<int> artifactBytes;
  final List<int> entryBytes;

  /// Pin SHA-256 entry versi ini (64 hex huruf kecil).
  final String entrySha256;

  String get version => manifest.version;
}

/// State update satu plugin: versi aktif + paling
/// banyak satu slot rollback. Immutable; apply dan
/// rollback menghasilkan state baru atau state asal
/// yang sama persis bila gagal.
class HutatsuPluginUpdateState {
  HutatsuPluginUpdateState({
    required this.current,
    this.previous,
  });

  final HutatsuPluginInstalledVersion current;

  /// Satu versi rollback; null bila belum pernah
  /// update/rollback.
  final HutatsuPluginInstalledVersion? previous;

  String get pluginId => current.manifest.id;
  bool get canRollback => previous != null;

  /// Serialisasi state untuk penyimpanan device-local
  /// (di luar backup, seperti artefak/consent/pin
  /// sideload). Nama penyimpanan wajib dari hash/id
  /// tervalidasi pemanggil, bukan dari isi state.
  String toJson() => jsonEncode({
        'schemaVersion': hutatsuPluginUpdateStateSchemaVersion,
        'current': _slotToMap(current),
        'previous': previous == null ? null : _slotToMap(previous!),
      });

  /// Parse ketat state tersimpan; null bila rusak apa
  /// pun (field asing/kredensial/kunci ganda, base64
  /// non-kanonik, hash artefak/entry tidak cocok,
  /// slot rollback beda plugin/jenis/versi setara).
  /// State rusak tidak pernah setengah dimuat.
  static HutatsuPluginUpdateState? tryParseJson(String raw) {
    // Dua slot artefak 16 MiB base64 + entry 1 MiB:
    // batas longgar di atas ukuran sah maksimum,
    // dicek sebelum decode apa pun.
    const maxRawLength = 48 * 1024 * 1024;
    if (raw.length > maxRawLength) return null;
    if (hutatsuPluginScanJsonKeys(raw) != HutatsuPluginJsonKeyScan.ok) {
      return null;
    }
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return null;
    }
    if (decoded is! Map<String, dynamic>) return null;
    if (hutatsuPluginHasCredentialField(decoded)) return null;
    const fields = {'schemaVersion', 'current', 'previous'};
    if (decoded.length != fields.length ||
        !decoded.keys.every(fields.contains)) {
      return null;
    }
    if (decoded['schemaVersion'] !=
        hutatsuPluginUpdateStateSchemaVersion) {
      return null;
    }
    final current = _slotFromMap(decoded['current']);
    if (current == null) return null;
    final previousRaw = decoded['previous'];
    HutatsuPluginInstalledVersion? previous;
    if (previousRaw != null) {
      previous = _slotFromMap(previousRaw);
      if (previous == null) return null;
    }
    final state = HutatsuPluginUpdateState(
      current: current,
      previous: previous,
    );
    return _stateIntegrityOk(state) ? state : null;
  }
}

Map<String, dynamic> _manifestToMap(HutatsuPluginManifest manifest) {
  return {
    'schemaVersion': manifest.schemaVersion,
    'id': manifest.id,
    'name': manifest.name,
    'version': manifest.version,
    'kind': manifest.kind.name,
    'capabilities': [
      for (final capability in manifest.capabilities)
        capability.wireName,
    ],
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

Map<String, dynamic> _slotToMap(HutatsuPluginInstalledVersion slot) {
  return {
    'manifest': _manifestToMap(slot.manifest),
    'artifactBase64': base64Encode(slot.artifactBytes),
    'entryBase64': base64Encode(slot.entryBytes),
    'entrySha256': slot.entrySha256,
  };
}

List<int>? _canonicalBase64(String raw, int maxBytes) {
  // Panjang base64 dicek sebelum decode: payload
  // raksasa tidak pernah dialokasikan.
  final maxLength = ((maxBytes + 2) ~/ 3) * 4;
  if (raw.isEmpty || raw.length > maxLength) return null;
  List<int> bytes;
  try {
    bytes = base64Decode(raw);
  } on FormatException {
    return null;
  }
  if (bytes.isEmpty || bytes.length > maxBytes) return null;
  // Kanonik persis: encode ulang wajib sama, menolak
  // whitespace/padding longgar yang diterima decoder.
  if (base64Encode(bytes) != raw) return null;
  return bytes;
}

HutatsuPluginInstalledVersion? _slotFromMap(Object? raw) {
  if (raw is! Map<String, dynamic>) return null;
  const fields = {
    'manifest',
    'artifactBase64',
    'entryBase64',
    'entrySha256',
  };
  if (raw.length != fields.length || !raw.keys.every(fields.contains)) {
    return null;
  }
  final manifestRaw = raw['manifest'];
  if (manifestRaw is! Map<String, dynamic>) return null;
  final manifestResult = hutatsuPluginManifestFromMap(manifestRaw);
  final manifest = manifestResult.manifest;
  if (manifest == null) return null;
  // Manifest tersimpan wajib bentuk kanonik persis:
  // URL yang berubah bentuk saat parse ditolak supaya
  // binding persetujuan lama tidak bergeser diam-diam.
  if (jsonEncode(_manifestToMap(manifest)) != jsonEncode(manifestRaw)) {
    return null;
  }
  final artifactRaw = raw['artifactBase64'];
  final entryRaw = raw['entryBase64'];
  final entrySha256 = raw['entrySha256'];
  if (artifactRaw is! String ||
      entryRaw is! String ||
      entrySha256 is! String ||
      !hutatsuPluginIsSha256(entrySha256)) {
    return null;
  }
  final artifactBytes = _canonicalBase64(
    artifactRaw,
    hutatsuPluginUpdateArtifactMaxBytes,
  );
  final entryBytes = _canonicalBase64(
    entryRaw,
    hutatsuPluginUpdateEntryMaxBytes,
  );
  if (artifactBytes == null || entryBytes == null) return null;
  return HutatsuPluginInstalledVersion(
    manifest: manifest,
    artifactBytes: artifactBytes,
    entryBytes: entryBytes,
    entrySha256: entrySha256,
  );
}

bool _slotIntegrityOk(HutatsuPluginInstalledVersion slot) {
  if (hutatsuPluginValidateManifestStructure(slot.manifest) != null) {
    return false;
  }
  if (!hutatsuPluginIsSha256(slot.entrySha256)) return false;
  if (slot.artifactBytes.isEmpty ||
      slot.artifactBytes.length >
          hutatsuPluginUpdateArtifactMaxBytes ||
      slot.entryBytes.isEmpty ||
      slot.entryBytes.length > hutatsuPluginUpdateEntryMaxBytes) {
    return false;
  }
  if (hutatsuPluginVerifyArtifact(
        bytes: slot.artifactBytes,
        expectedSha256: slot.manifest.sha256,
      ) !=
      HutatsuPluginHashVerdict.match) {
    return false;
  }
  return hutatsuPluginVerifyArtifact(
        bytes: slot.entryBytes,
        expectedSha256: slot.entrySha256,
      ) ==
      HutatsuPluginHashVerdict.match;
}

bool _stateIntegrityOk(HutatsuPluginUpdateState state) {
  if (!_slotIntegrityOk(state.current)) return false;
  final previous = state.previous;
  if (previous == null) return true;
  if (!_slotIntegrityOk(previous)) return false;
  if (previous.manifest.id != state.current.manifest.id ||
      previous.manifest.kind != state.current.manifest.kind) {
    return false;
  }
  // Slot rollback wajib versi yang benar-benar beda
  // (build metadata saja tidak cukup): rollback ke
  // versi setara tidak bermakna dan menyamarkan
  // republish.
  final compare = hutatsuPluginCompareSemver(
    previous.version,
    state.current.version,
  );
  return compare != null && compare != 0;
}

/// Satu entri changelog ekstensi.
class HutatsuPluginChangelogEntry {
  const HutatsuPluginChangelogEntry({
    required this.version,
    required this.notes,
  });

  final String version;

  /// Catatan rilis teks tampil; baris-baris sah tanpa
  /// kontrol/bidi/invisible (divalidasi parser).
  final String notes;
}

/// Changelog ekstensi terverifikasi strukturnya:
/// entri terurut versi menurun ketat.
class HutatsuPluginChangelog {
  HutatsuPluginChangelog({
    required this.pluginId,
    required List<HutatsuPluginChangelogEntry> entries,
  }) : entries = List.unmodifiable(entries);

  final String pluginId;
  final List<HutatsuPluginChangelogEntry> entries;

  HutatsuPluginChangelogEntry? entryForVersion(String version) {
    for (final entry in entries) {
      if (hutatsuPluginCompareSemver(entry.version, version) == 0) {
        return entry;
      }
    }
    return null;
  }
}

bool _validNotes(String notes) {
  if (notes.isEmpty ||
      notes.length > hutatsuPluginChangelogMaxNotesLength) {
    return false;
  }
  if (notes.trim() != notes) return false;
  for (final line in notes.split('\n')) {
    if (line.isEmpty) return false;
    // Per baris memakai validator teks tampil yang
    // sama dengan nama/author: kontrol, bidi,
    // zero-width, klaim resmi palsu ditolak.
    if (!hutatsuPluginIsValidText(line, 500)) return false;
  }
  return true;
}

/// Parse ketat changelog ekstensi mentah; null bila
/// rusak apa pun. Format:
/// `{"schemaVersion":1,"pluginId":"...","entries":
/// [{"version":"1.2.3","notes":"..."}]}` dengan entri
/// terurut versi menurun ketat, tanpa versi setara
/// ganda, tanpa field asing/kredensial/kunci ganda.
HutatsuPluginChangelog? hutatsuPluginParseChangelog(String raw) {
  if (raw.length > hutatsuPluginChangelogMaxBytes ||
      utf8.encode(raw).length > hutatsuPluginChangelogMaxBytes) {
    return null;
  }
  if (hutatsuPluginScanJsonKeys(raw) != HutatsuPluginJsonKeyScan.ok) {
    return null;
  }
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return null;
  }
  if (decoded is! Map<String, dynamic>) return null;
  if (hutatsuPluginHasCredentialField(decoded)) return null;
  const fields = {'schemaVersion', 'pluginId', 'entries'};
  if (decoded.length != fields.length ||
      !decoded.keys.every(fields.contains)) {
    return null;
  }
  if (decoded['schemaVersion'] !=
      hutatsuPluginChangelogSchemaVersion) {
    return null;
  }
  final pluginId = decoded['pluginId'];
  if (pluginId is! String || !hutatsuPluginIsValidId(pluginId)) {
    return null;
  }
  final entriesRaw = decoded['entries'];
  if (entriesRaw is! List ||
      entriesRaw.isEmpty ||
      entriesRaw.length > hutatsuPluginChangelogMaxEntries) {
    return null;
  }
  final entries = <HutatsuPluginChangelogEntry>[];
  for (final entryRaw in entriesRaw) {
    if (entryRaw is! Map<String, dynamic>) return null;
    const entryFields = {'version', 'notes'};
    if (entryRaw.length != entryFields.length ||
        !entryRaw.keys.every(entryFields.contains)) {
      return null;
    }
    final version = entryRaw['version'];
    final notes = entryRaw['notes'];
    if (version is! String ||
        !hutatsuPluginIsSemver(version) ||
        notes is! String ||
        !_validNotes(notes)) {
      return null;
    }
    entries.add(
      HutatsuPluginChangelogEntry(version: version, notes: notes),
    );
  }
  for (var i = 1; i < entries.length; i++) {
    final compare = hutatsuPluginCompareSemver(
      entries[i - 1].version,
      entries[i].version,
    );
    // Menurun ketat: urutan acak/naik dan versi setara
    // ganda (termasuk beda build metadata) ditolak.
    if (compare == null || compare <= 0) return null;
  }
  return HutatsuPluginChangelog(pluginId: pluginId, entries: entries);
}

enum HutatsuPluginUpdateReject {
  identityNotLoaded,
  kidsProfile,
  incognito,
  installedCorrupt,
  candidateInvalid,
  pluginMismatch,
  kindMismatch,
  versionNotNewer,
  sameVersionRepublish,
  sideloadSourceNotAllowed,
  consentBindingMissing,
  consentBindingMismatch,
  changelogInvalid,
  changelogPluginMismatch,
  changelogMissingTarget,
  artifactTooLarge,
  entryPinMalformed,
  entryEmpty,
  entryTooLarge,
  entryInvalidBytes,
  entryPinMismatch,
  entryInvalid,
  gateRejected,
  noRollbackAvailable,
}

String hutatsuPluginUpdateRejectMessage(
  HutatsuPluginUpdateReject reject,
) {
  return switch (reject) {
    HutatsuPluginUpdateReject.identityNotLoaded =>
      'Profil belum termuat; update ekstensi ditolak.',
    HutatsuPluginUpdateReject.kidsProfile =>
      'Profil anak tidak bisa memperbarui ekstensi.',
    HutatsuPluginUpdateReject.incognito =>
      'Mode penyamaran tidak bisa memperbarui ekstensi.',
    HutatsuPluginUpdateReject.installedCorrupt =>
      'Versi terpasang rusak; update/rollback ditolak '
          'tanpa mengubahnya.',
    HutatsuPluginUpdateReject.candidateInvalid =>
      'Manifest versi baru rusak.',
    HutatsuPluginUpdateReject.pluginMismatch =>
      'Versi baru untuk ekstensi lain.',
    HutatsuPluginUpdateReject.kindMismatch =>
      'Jenis ekstensi versi baru berubah.',
    HutatsuPluginUpdateReject.versionNotNewer =>
      'Versi baru tidak lebih baru dari yang terpasang.',
    HutatsuPluginUpdateReject.sameVersionRepublish =>
      'Versi sama tetapi isi berubah; ditolak.',
    HutatsuPluginUpdateReject.sideloadSourceNotAllowed =>
      'Update sideload wajib lewat jalur sideload.',
    HutatsuPluginUpdateReject.consentBindingMissing =>
      'Persetujuan versi baru belum ada.',
    HutatsuPluginUpdateReject.consentBindingMismatch =>
      'Persetujuan tidak cocok dengan versi baru.',
    HutatsuPluginUpdateReject.changelogInvalid =>
      'Changelog ekstensi rusak.',
    HutatsuPluginUpdateReject.changelogPluginMismatch =>
      'Changelog untuk ekstensi lain.',
    HutatsuPluginUpdateReject.changelogMissingTarget =>
      'Changelog tidak memuat versi tujuan.',
    HutatsuPluginUpdateReject.artifactTooLarge =>
      'Artefak versi baru terlalu besar.',
    HutatsuPluginUpdateReject.entryPinMalformed =>
      'Pin hash entry versi baru rusak.',
    HutatsuPluginUpdateReject.entryEmpty =>
      'Entry versi baru kosong.',
    HutatsuPluginUpdateReject.entryTooLarge =>
      'Entry versi baru terlalu besar.',
    HutatsuPluginUpdateReject.entryInvalidBytes =>
      'Entry versi baru berisi byte tidak sah.',
    HutatsuPluginUpdateReject.entryPinMismatch =>
      'Hash entry tidak cocok dengan pin.',
    HutatsuPluginUpdateReject.entryInvalid =>
      'Entry versi baru tidak sah.',
    HutatsuPluginUpdateReject.gateRejected =>
      'Gate pemasangan menolak versi baru.',
    HutatsuPluginUpdateReject.noRollbackAvailable =>
      'Tidak ada versi rollback tersimpan.',
  };
}

HutatsuPluginUpdateReject? _contextReject(
  HutatsuPluginGateContext context,
) {
  if (!context.identityLoaded) {
    return HutatsuPluginUpdateReject.identityNotLoaded;
  }
  if (context.isKids) return HutatsuPluginUpdateReject.kidsProfile;
  if (context.isIncognito) return HutatsuPluginUpdateReject.incognito;
  return null;
}


/// URL kandidat wajib https bersih, bukan privat/
/// blacklist, dan bentuk kanonik persis — sama gate.
/// Dicek juga saat cek versi supaya UI tidak pernah
/// menampilkan update dari sumber yang pasti ditolak
/// gate saat apply.
bool _candidateUrlsOk(HutatsuPluginManifest manifest) {
  final urls = <(String, HutatsuPluginUrlRole)>[
    (manifest.entryUrl, HutatsuPluginUrlRole.entryOrArtifact),
    (manifest.artifactUrl, HutatsuPluginUrlRole.entryOrArtifact),
    if (manifest.homepageUrl != null)
      (manifest.homepageUrl!, HutatsuPluginUrlRole.homepage),
  ];
  for (final url in urls) {
    if (hutatsuPluginClassifyUrl(url.$1, role: url.$2) !=
        HutatsuPluginUrlClass.ok) {
      return false;
    }
    if (hutatsuPluginCanonicalHttpsUrl(url.$1, role: url.$2) !=
        url.$1) {
      return false;
    }
  }
  return true;
}

enum HutatsuPluginUpdateCheckStatus {
  updateAvailable,
  upToDate,
  downgradeRejected,
  sameVersionRepublish,
  blocked,
}

/// Hasil cek versi update (tanpa mengunduh/memasang
/// apa pun). Pada status blocked/downgrade/republish,
/// rincian kandidat tidak diisi supaya UI tidak
/// menampilkan update yang tidak boleh dipasang;
/// pengecualian republish hanya menandai peringatan.
class HutatsuPluginUpdateCheck {
  HutatsuPluginUpdateCheck({
    required this.status,
    this.reject,
    this.candidateVersion,
    this.changelogEntry,
    Set<HutatsuPluginCapability> addedCapabilities = const {},
    Set<HutatsuPluginCapability> removedCapabilities = const {},
    this.nsfwEscalation = false,
    this.appVersionTooOld = false,
  })  : addedCapabilities = Set.unmodifiable(addedCapabilities),
        removedCapabilities = Set.unmodifiable(removedCapabilities);

  final HutatsuPluginUpdateCheckStatus status;
  final HutatsuPluginUpdateReject? reject;
  final String? candidateVersion;
  final HutatsuPluginChangelogEntry? changelogEntry;

  /// Kemampuan baru versi kandidat (UI wajib meminta
  /// persetujuan baru, terutama yang sensitif).
  final Set<HutatsuPluginCapability> addedCapabilities;
  final Set<HutatsuPluginCapability> removedCapabilities;

  Set<HutatsuPluginCapability> get addedSensitiveCapabilities =>
      addedCapabilities.where((c) => c.isSensitive).toSet();

  /// NSFW false -> true: UI wajib peringatan + toggle
  /// 18+; gate apply tetap yang memutuskan.
  final bool nsfwEscalation;

  /// minAppVersion kandidat di atas aplikasi berjalan.
  final bool appVersionTooOld;

  bool get isUpdateAvailable =>
      status == HutatsuPluginUpdateCheckStatus.updateAvailable;
}

/// Cek versi update terhadap manifest kandidat dari
/// index. [candidateEntrySha256] adalah pin hash entry
/// kandidat dari index/manifest terverifikasi; dipakai
/// hanya untuk mendeteksi republish versi sama.
/// [changelogRaw] opsional saat cek, wajib saat apply.
HutatsuPluginUpdateCheck hutatsuPluginCheckUpdate(
  HutatsuPluginGateContext context,
  HutatsuPluginUpdateState state,
  HutatsuPluginManifest candidate, {
  String? candidateEntrySha256,
  String? changelogRaw,
}) {
  HutatsuPluginUpdateCheck blocked(
    HutatsuPluginUpdateReject reject, [
    HutatsuPluginUpdateCheckStatus status =
        HutatsuPluginUpdateCheckStatus.blocked,
  ]) {
    return HutatsuPluginUpdateCheck(status: status, reject: reject);
  }

  final contextReject = _contextReject(context);
  if (contextReject != null) return blocked(contextReject);
  if (!_stateIntegrityOk(state)) {
    return blocked(HutatsuPluginUpdateReject.installedCorrupt);
  }
  if (hutatsuPluginValidateManifestStructure(candidate) != null ||
      !_candidateUrlsOk(candidate)) {
    return blocked(HutatsuPluginUpdateReject.candidateInvalid);
  }
  final current = state.current.manifest;
  if (candidate.id != current.id) {
    return blocked(HutatsuPluginUpdateReject.pluginMismatch);
  }
  if (candidate.kind != current.kind) {
    return blocked(HutatsuPluginUpdateReject.kindMismatch);
  }
  final compare = hutatsuPluginCompareSemver(
    candidate.version,
    current.version,
  );
  if (compare == null) {
    return blocked(HutatsuPluginUpdateReject.candidateInvalid);
  }
  if (compare < 0) {
    return blocked(
      HutatsuPluginUpdateReject.versionNotNewer,
      HutatsuPluginUpdateCheckStatus.downgradeRejected,
    );
  }
  if (compare == 0) {
    final sameArtifact = candidate.sha256 == current.sha256;
    final sameEntry = candidateEntrySha256 == null ||
        candidateEntrySha256 == state.current.entrySha256;
    if (sameArtifact && sameEntry) {
      return HutatsuPluginUpdateCheck(
        status: HutatsuPluginUpdateCheckStatus.upToDate,
        candidateVersion: candidate.version,
      );
    }
    return blocked(
      HutatsuPluginUpdateReject.sameVersionRepublish,
      HutatsuPluginUpdateCheckStatus.sameVersionRepublish,
    );
  }
  HutatsuPluginChangelogEntry? changelogEntry;
  if (changelogRaw != null) {
    final changelog = hutatsuPluginParseChangelog(changelogRaw);
    if (changelog == null) {
      return blocked(HutatsuPluginUpdateReject.changelogInvalid);
    }
    if (changelog.pluginId != current.id) {
      return blocked(
        HutatsuPluginUpdateReject.changelogPluginMismatch,
      );
    }
    changelogEntry = changelog.entryForVersion(candidate.version);
    if (changelogEntry == null) {
      return blocked(
        HutatsuPluginUpdateReject.changelogMissingTarget,
      );
    }
  }
  final currentCapabilities = current.capabilities.toSet();
  final candidateCapabilities = candidate.capabilities.toSet();
  final appCompare = hutatsuPluginCompareSemver(
    context.currentAppVersion,
    candidate.minAppVersion,
  );
  return HutatsuPluginUpdateCheck(
    status: HutatsuPluginUpdateCheckStatus.updateAvailable,
    candidateVersion: candidate.version,
    changelogEntry: changelogEntry,
    addedCapabilities:
        candidateCapabilities.difference(currentCapabilities),
    removedCapabilities:
        currentCapabilities.difference(candidateCapabilities),
    nsfwEscalation: !current.nsfw && candidate.nsfw,
    appVersionTooOld: appCompare == null || appCompare < 0,
  );
}

/// Hasil apply/rollback. [state] adalah state baru
/// bila [isOk], atau state asal yang sama persis
/// (`identical`) bila gagal: versi terpasang tidak
/// pernah rusak oleh update/rollback yang gagal.
class HutatsuPluginUpdateResult {
  const HutatsuPluginUpdateResult.ok(this.state)
      : reject = null,
        gateDecision = null;
  const HutatsuPluginUpdateResult.rejected(
    this.state,
    this.reject, {
    this.gateDecision,
  });

  final HutatsuPluginUpdateState state;
  final HutatsuPluginUpdateReject? reject;

  /// Keputusan gate fondasi pada reject gateRejected.
  final HutatsuPluginGateDecision? gateDecision;

  bool get isOk => reject == null;
  String? get message => reject == null
      ? null
      : hutatsuPluginUpdateRejectMessage(reject!);
}

/// Validasi identitas entry deklaratif minimal, pola
/// sideload: dokumen JSON, id+versi sama persis
/// manifest, kind/runtime/hooks bila ada wajib cocok
/// dan deklaratif, tanpa kredensial/kunci ganda.
/// Parse deklaratif penuh adalah seam eksekusi box7
/// saat merge; ini bukan penggantinya.
bool _entryIdentityOk(
  List<int> entryBytes,
  HutatsuPluginManifest manifest,
) {
  String raw;
  try {
    raw = utf8.decode(entryBytes);
  } on FormatException {
    return false;
  }
  if (hutatsuPluginScanJsonKeys(raw) != HutatsuPluginJsonKeyScan.ok) {
    return false;
  }
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return false;
  }
  if (decoded is! Map<String, dynamic>) return false;
  if (hutatsuPluginHasCredentialField(decoded)) return false;
  if (decoded['id'] != manifest.id ||
      decoded['version'] != manifest.version) {
    return false;
  }
  final kind = decoded['kind'];
  if (kind != null && kind != manifest.kind.name) return false;
  final runtime = decoded['runtime'];
  if (runtime != null && runtime != 'declarative') return false;
  final hooks = decoded['hooks'];
  if (hooks != null) {
    if (hooks is! List || hooks.isEmpty) return false;
    final seen = <String>{};
    for (final hook in hooks) {
      if (hook is! String || !seen.add(hook)) return false;
      final capability = hutatsuPluginCapabilityFromWire(hook);
      if (capability == null ||
          !manifest.capabilities.contains(capability)) {
        return false;
      }
    }
  }
  return true;
}

/// Terapkan update terkelola. Semua verifikasi selesai
/// sebelum state baru dibuat; gagal apa pun
/// mengembalikan [state] asal yang sama persis.
///
/// [entrySha256] adalah pin hash entry kandidat yang
/// terikat persetujuan (dari index/manifest
/// terverifikasi, bukan dihitung dari byte yang baru
/// diunduh — menghitung pin dari byte itu sendiri
/// membatalkan gunanya). [consentBinding] wajib ada
/// dan cocok manifest kandidat persis, walau tidak ada
/// kemampuan sensitif: update mengganti isi ekstensi,
/// persetujuan lama versi sebelumnya tidak terbawa.
/// Sumber sideload ditolak di sini; update sideload
/// wajib lewat jalur sideload (peringatan + hash
/// eksplisit pengguna).
HutatsuPluginUpdateResult hutatsuPluginApplyUpdate(
  HutatsuPluginGateContext context,
  HutatsuPluginUpdateState state,
  HutatsuPluginManifest candidate, {
  required List<int> artifactBytes,
  required List<int> entryBytes,
  required String entrySha256,
  required String changelogRaw,
  required HutatsuPluginConsentBinding? consentBinding,
  HutatsuPluginSource source = HutatsuPluginSource.officialIndex,
}) {
  HutatsuPluginUpdateResult rejected(
    HutatsuPluginUpdateReject reject, {
    HutatsuPluginGateDecision? gateDecision,
  }) {
    return HutatsuPluginUpdateResult.rejected(
      state,
      reject,
      gateDecision: gateDecision,
    );
  }

  final contextReject = _contextReject(context);
  if (contextReject != null) return rejected(contextReject);
  if (!_stateIntegrityOk(state)) {
    return rejected(HutatsuPluginUpdateReject.installedCorrupt);
  }
  if (source == HutatsuPluginSource.manualSideload) {
    return rejected(
      HutatsuPluginUpdateReject.sideloadSourceNotAllowed,
    );
  }
  if (hutatsuPluginValidateManifestStructure(candidate) != null ||
      !_candidateUrlsOk(candidate)) {
    return rejected(HutatsuPluginUpdateReject.candidateInvalid);
  }
  final current = state.current.manifest;
  if (candidate.id != current.id) {
    return rejected(HutatsuPluginUpdateReject.pluginMismatch);
  }
  if (candidate.kind != current.kind) {
    return rejected(HutatsuPluginUpdateReject.kindMismatch);
  }
  final compare = hutatsuPluginCompareSemver(
    candidate.version,
    current.version,
  );
  if (compare == null) {
    return rejected(HutatsuPluginUpdateReject.candidateInvalid);
  }
  if (compare < 0) {
    return rejected(HutatsuPluginUpdateReject.versionNotNewer);
  }
  if (compare == 0) {
    final sameContent = candidate.sha256 == current.sha256 &&
        entrySha256 == state.current.entrySha256;
    return rejected(
      sameContent
          ? HutatsuPluginUpdateReject.versionNotNewer
          : HutatsuPluginUpdateReject.sameVersionRepublish,
    );
  }
  if (consentBinding == null) {
    return rejected(HutatsuPluginUpdateReject.consentBindingMissing);
  }
  if (!consentBinding.matches(candidate)) {
    return rejected(
      HutatsuPluginUpdateReject.consentBindingMismatch,
    );
  }
  final changelog = hutatsuPluginParseChangelog(changelogRaw);
  if (changelog == null) {
    return rejected(HutatsuPluginUpdateReject.changelogInvalid);
  }
  if (changelog.pluginId != current.id) {
    return rejected(
      HutatsuPluginUpdateReject.changelogPluginMismatch,
    );
  }
  if (changelog.entryForVersion(candidate.version) == null) {
    return rejected(
      HutatsuPluginUpdateReject.changelogMissingTarget,
    );
  }
  if (!hutatsuPluginIsSha256(entrySha256)) {
    return rejected(HutatsuPluginUpdateReject.entryPinMalformed);
  }
  if (artifactBytes.length > hutatsuPluginUpdateArtifactMaxBytes) {
    return rejected(HutatsuPluginUpdateReject.artifactTooLarge);
  }
  if (entryBytes.isEmpty) {
    return rejected(HutatsuPluginUpdateReject.entryEmpty);
  }
  if (entryBytes.length > hutatsuPluginUpdateEntryMaxBytes) {
    return rejected(HutatsuPluginUpdateReject.entryTooLarge);
  }
  if (!hutatsuPluginHasValidByteValues(entryBytes)) {
    return rejected(HutatsuPluginUpdateReject.entryInvalidBytes);
  }
  // Hash entry terhadap pin SEBELUM entry ditafsirkan:
  // byte tak terikat tidak pernah di-parse.
  if (hutatsuPluginVerifyArtifact(
        bytes: entryBytes,
        expectedSha256: entrySha256,
      ) !=
      HutatsuPluginHashVerdict.match) {
    return rejected(HutatsuPluginUpdateReject.entryPinMismatch);
  }
  if (!_entryIdentityOk(entryBytes, candidate)) {
    return rejected(HutatsuPluginUpdateReject.entryInvalid);
  }
  // Gate install penuh: identitas/Kids/incognito
  // diulang, URL kanonik/blacklist/privat, NSFW
  // toggle, kemampuan sensitif disetujui per
  // kemampuan, hash artefak terhadap manifest.
  final gate = hutatsuPluginGate(
    context,
    HutatsuPluginGateRequest(
      manifest: candidate,
      action: HutatsuPluginGateAction.install,
      source: source,
      artifactBytes: artifactBytes,
      consentBinding: consentBinding,
    ),
  );
  if (!gate.isAllowed) {
    return rejected(
      HutatsuPluginUpdateReject.gateRejected,
      gateDecision: gate.decision,
    );
  }
  return HutatsuPluginUpdateResult.ok(
    HutatsuPluginUpdateState(
      current: HutatsuPluginInstalledVersion(
        manifest: candidate,
        artifactBytes: artifactBytes,
        entryBytes: entryBytes,
        entrySha256: entrySha256,
      ),
      // Satu slot rollback: versi yang tergeser.
      // Slot rollback lama dibuang (satu versi saja).
      previous: state.current,
    ),
  );
}

/// Rollback satu versi ke slot tersimpan. Hash slot
/// diverifikasi ulang (byte tersimpan yang berubah
/// tidak pernah diaktifkan), gate aktivasi penuh +
/// binding persetujuan manifest rollback wajib cocok,
/// kemampuan sensitif versi lama wajib disetujui
/// konteks sekarang (persetujuan tidak bangkit
/// diam-diam), NSFW mengikuti toggle sekarang.
/// Gagal apa pun mengembalikan [state] asal yang sama
/// persis. Sesudah rollback, versi yang tergeser
/// menjadi slot rollback (roll-forward satu versi).
HutatsuPluginUpdateResult hutatsuPluginRollback(
  HutatsuPluginGateContext context,
  HutatsuPluginUpdateState state, {
  required HutatsuPluginConsentBinding? consentBinding,
}) {
  HutatsuPluginUpdateResult rejected(
    HutatsuPluginUpdateReject reject, {
    HutatsuPluginGateDecision? gateDecision,
  }) {
    return HutatsuPluginUpdateResult.rejected(
      state,
      reject,
      gateDecision: gateDecision,
    );
  }

  final contextReject = _contextReject(context);
  if (contextReject != null) return rejected(contextReject);
  if (!_stateIntegrityOk(state)) {
    return rejected(HutatsuPluginUpdateReject.installedCorrupt);
  }
  final previous = state.previous;
  if (previous == null) {
    return rejected(HutatsuPluginUpdateReject.noRollbackAvailable);
  }
  if (consentBinding == null) {
    return rejected(HutatsuPluginUpdateReject.consentBindingMissing);
  }
  if (!consentBinding.matches(previous.manifest)) {
    return rejected(
      HutatsuPluginUpdateReject.consentBindingMismatch,
    );
  }
  final gate = hutatsuPluginGate(
    context,
    HutatsuPluginGateRequest(
      manifest: previous.manifest,
      action: HutatsuPluginGateAction.activate,
      // Tidak ada byte baru masuk sistem: provenance
      // slot sudah ditetapkan saat versi itu dipasang
      // (termasuk sideload), dan gate memberi
      // pemeriksaan identik official/community.
      source: HutatsuPluginSource.communityVerified,
      artifactBytes: previous.artifactBytes,
      consentBinding: consentBinding,
    ),
  );
  if (!gate.isAllowed) {
    return rejected(
      HutatsuPluginUpdateReject.gateRejected,
      gateDecision: gate.decision,
    );
  }
  return HutatsuPluginUpdateResult.ok(
    HutatsuPluginUpdateState(
      current: previous,
      previous: state.current,
    ),
  );
}
