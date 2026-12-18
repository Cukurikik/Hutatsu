/// Sideload plugin offline dari berkas bundle pilihan
/// pengguna (file picker), fail-closed.
///
/// Format bundle v1 adalah SATU dokumen JSON (tanpa
/// dekompresi dan tanpa ekstraksi ke filesystem, sehingga
/// tidak ada permukaan zip-bomb maupun path traversal
/// ekstraksi):
///
/// ```json
/// {
///   "bundleVersion": 1,
///   "files": [
///     {"path": "manifest.json", "sha256": "<hex>",
///      "base64": "<byte manifest>"},
///     {"path": "artifact.bin", "sha256": "<hex>",
///      "base64": "<byte artefak>"},
///     {"path": "entry.json", "sha256": "<hex>",
///      "base64": "<byte entry deklaratif>"}
///   ]
/// }
/// ```
///
/// Tepat tiga entri logis itu, masing-masing sekali;
/// path lain (termasuk `../`, absolut, backslash, drive
/// letter, direktori) ditolak walau tidak pernah ditulis
/// ke disk dengan nama itu — nama penyimpanan saat merge
/// wajib diturunkan dari hash, bukan dari bundle.
///
/// Alur dua fase:
/// 1. [hutatsuPluginSideloadInspect] — konteks
///    identitas/Kids/incognito diperiksa SEBELUM bundle
///    di-parse (fail-closed, tanpa bocoran isi), lalu
///    struktur, batas ukuran, base64 kanonik, hash tiap
///    berkas, manifest ketat fondasi, hash artefak
///    terhadap manifest, dan identitas entry diperiksa.
///    Hasilnya preview untuk ditampilkan ke pengguna
///    (nama, author, kind, kemampuan, hash) — belum
///    persetujuan apa pun.
/// 2. [hutatsuPluginSideloadPrepare] — gate fondasi
///    sideload penuh (peringatan diakui + persetujuan
///    eksplisit + hash eksplisit pengguna sama manifest
///    + binding persetujuan manifest persis + kemampuan
///    sensitif per kemampuan + NSFW/Kids/incognito)
///    ditambah pemeriksaan pin TOFU. Hasilnya paket
///    terverifikasi SIAP dicatat install manager saat
///    merge; modul ini tidak memasang, tidak mengaktifkan,
///    dan tidak menjalankan kode pihak ketiga apa pun.
///
/// Pin TOFU jujur: pin pertama kali (first use) hanya
/// mencatat hash manifest+artefak+entry apa adanya dan
/// TIDAK membuktikan siapa pembuatnya; UI wajib
/// menampilkan hash preview supaya pengguna bisa
/// membandingkannya lewat jalur tepercaya dan wajib
/// meminta hash eksplisit, bukan mengisinya otomatis
/// dari manifest. Pin lama yang tidak cocok menolak
/// kecuali pengguna menyetujui re-pin secara eksplisit
/// sesudah peringatan.
library;

import 'dart:convert';

import '../hutatsu_plugin_artifact.dart';
import '../hutatsu_plugin_gate.dart';
import '../hutatsu_plugin_manifest.dart';
import '../hutatsu_plugin_strict_json.dart';

const int hutatsuPluginSideloadBundleVersion = 1;

/// Batas berkas bundle utuh. Artefak maks 16 MiB dan
/// entry maks 1 MiB (selaras batas install/entry seam
/// lain); base64 mengembang 4/3, jadi 24 MiB menampung
/// keduanya plus manifest dan overhead JSON.
const int hutatsuPluginSideloadBundleMaxBytes = 24 * 1024 * 1024;
const int hutatsuPluginSideloadArtifactMaxBytes = 16 * 1024 * 1024;
const int hutatsuPluginSideloadEntryMaxBytes = 1024 * 1024;

const String hutatsuPluginSideloadManifestPath = 'manifest.json';
const String hutatsuPluginSideloadArtifactPath = 'artifact.bin';
const String hutatsuPluginSideloadEntryPath = 'entry.json';

enum HutatsuPluginSideloadReject {
  identityNotLoaded,
  kidsProfile,
  incognito,
  badFileName,
  bundleEmpty,
  bundleTooLarge,
  bundleInvalidBytes,
  bundleNotUtf8,
  bundleNotJsonObject,
  duplicateKey,
  credentialField,
  unknownField,
  badBundleVersion,
  badFiles,
  badPath,
  duplicatePath,
  unexpectedPath,
  missingPath,
  badFileEntry,
  badBase64,
  fileTooLarge,
  fileEmpty,
  fileHashMalformed,
  fileHashMismatch,
  manifestInvalid,
  artifactHashMismatch,
  entryNotJsonObject,
  entryIdentityMismatch,
  entryRuntimeNotDeclarative,
  entryHooksNotSubset,
  pinMismatch,
  gateRejected,
}

String hutatsuPluginSideloadRejectMessage(
  HutatsuPluginSideloadReject reject,
) {
  return switch (reject) {
    HutatsuPluginSideloadReject.identityNotLoaded =>
      'Profil belum termuat, sideload plugin ditahan.',
    HutatsuPluginSideloadReject.kidsProfile =>
      'Plugin tidak tersedia untuk profil Anak.',
    HutatsuPluginSideloadReject.incognito =>
      'Plugin tidak bisa dipasang dalam mode samaran.',
    HutatsuPluginSideloadReject.badFileName =>
      'Nama berkas bundle plugin tidak sah, sideload ditahan.',
    HutatsuPluginSideloadReject.bundleEmpty =>
      'Berkas bundle plugin kosong, sideload ditahan.',
    HutatsuPluginSideloadReject.bundleTooLarge =>
      'Berkas bundle plugin terlalu besar, sideload ditahan.',
    HutatsuPluginSideloadReject.bundleInvalidBytes =>
      'Byte bundle plugin di luar rentang 0..255, sideload ditahan.',
    HutatsuPluginSideloadReject.bundleNotUtf8 =>
      'Bundle plugin bukan teks UTF-8 sah, sideload ditahan.',
    HutatsuPluginSideloadReject.bundleNotJsonObject =>
      'Bundle plugin bukan dokumen JSON sah, sideload ditahan.',
    HutatsuPluginSideloadReject.duplicateKey =>
      'Bundle plugin memuat kunci JSON ganda, sideload ditahan.',
    HutatsuPluginSideloadReject.credentialField =>
      'Bundle plugin memuat field kredensial; plugin tanpa '
          'kredensial, sideload ditahan.',
    HutatsuPluginSideloadReject.unknownField =>
      'Bundle plugin memuat field tak dikenal, sideload ditahan.',
    HutatsuPluginSideloadReject.badBundleVersion =>
      'Versi bundle plugin tidak didukung, sideload ditahan.',
    HutatsuPluginSideloadReject.badFiles =>
      'Daftar berkas bundle plugin tidak sah, sideload ditahan.',
    HutatsuPluginSideloadReject.badPath =>
      'Path berkas di dalam bundle plugin tidak sah, '
          'sideload ditahan.',
    HutatsuPluginSideloadReject.duplicatePath =>
      'Bundle plugin memuat path berkas ganda, sideload ditahan.',
    HutatsuPluginSideloadReject.unexpectedPath =>
      'Bundle plugin memuat berkas tak terduga, sideload ditahan.',
    HutatsuPluginSideloadReject.missingPath =>
      'Bundle plugin kekurangan berkas wajib, sideload ditahan.',
    HutatsuPluginSideloadReject.badFileEntry =>
      'Entri berkas bundle plugin tidak sah, sideload ditahan.',
    HutatsuPluginSideloadReject.badBase64 =>
      'Isi berkas bundle plugin bukan base64 kanonik, '
          'sideload ditahan.',
    HutatsuPluginSideloadReject.fileTooLarge =>
      'Berkas di dalam bundle plugin terlalu besar, '
          'sideload ditahan.',
    HutatsuPluginSideloadReject.fileEmpty =>
      'Berkas di dalam bundle plugin kosong, sideload ditahan.',
    HutatsuPluginSideloadReject.fileHashMalformed =>
      'Hash berkas bundle plugin rusak, sideload ditahan.',
    HutatsuPluginSideloadReject.fileHashMismatch =>
      'Hash berkas bundle plugin tidak cocok dengan isinya, '
          'sideload ditahan.',
    HutatsuPluginSideloadReject.manifestInvalid =>
      'Manifest plugin di dalam bundle tidak sah, '
          'sideload ditahan.',
    HutatsuPluginSideloadReject.artifactHashMismatch =>
      'Hash artefak tidak cocok dengan manifest, '
          'sideload ditahan.',
    HutatsuPluginSideloadReject.entryNotJsonObject =>
      'Entry plugin bukan dokumen JSON sah, sideload ditahan.',
    HutatsuPluginSideloadReject.entryIdentityMismatch =>
      'Identitas entry plugin tidak sama dengan manifest, '
          'sideload ditahan.',
    HutatsuPluginSideloadReject.entryRuntimeNotDeclarative =>
      'Runtime entry plugin bukan deklaratif; kode pihak '
          'ketiga tidak dijalankan, sideload ditahan.',
    HutatsuPluginSideloadReject.entryHooksNotSubset =>
      'Hook entry plugin melebihi kemampuan manifest, '
          'sideload ditahan.',
    HutatsuPluginSideloadReject.pinMismatch =>
      'Hash plugin berubah dari pin pertama kali; sideload '
          'ditahan kecuali re-pin disetujui eksplisit.',
    HutatsuPluginSideloadReject.gateRejected =>
      'Gate sideload plugin menolak pemasangan ini.',
  };
}

/// Pin trust-on-first-use satu plugin sideload: hash
/// manifest + artefak + entry persis seperti pertama
/// kali disetujui. Pin tidak membuktikan pembuat;
/// ia hanya mendeteksi perubahan sesudahnya.
class HutatsuPluginSideloadPin {
  HutatsuPluginSideloadPin({
    required this.pluginId,
    required this.manifestSha256,
    required this.artifactSha256,
    required this.entrySha256,
  });

  /// Parse ketat pin tersimpan; null bila rusak apa pun
  /// (field tak dikenal/kredensial/hash rusak/id rusak).
  static HutatsuPluginSideloadPin? tryParseJson(String raw) {
    if (raw.length > 4096) return null;
    if (hutatsuPluginScanJsonKeys(raw) !=
        HutatsuPluginJsonKeyScan.ok) {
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
    const fields = {
      'pluginId',
      'manifestSha256',
      'artifactSha256',
      'entrySha256',
    };
    if (decoded.length != fields.length ||
        !decoded.keys.every(fields.contains)) {
      return null;
    }
    final pluginId = decoded['pluginId'];
    final manifestSha256 = decoded['manifestSha256'];
    final artifactSha256 = decoded['artifactSha256'];
    final entrySha256 = decoded['entrySha256'];
    if (pluginId is! String || !hutatsuPluginIsValidId(pluginId)) {
      return null;
    }
    if (manifestSha256 is! String ||
        !hutatsuPluginIsSha256(manifestSha256) ||
        artifactSha256 is! String ||
        !hutatsuPluginIsSha256(artifactSha256) ||
        entrySha256 is! String ||
        !hutatsuPluginIsSha256(entrySha256)) {
      return null;
    }
    return HutatsuPluginSideloadPin(
      pluginId: pluginId,
      manifestSha256: manifestSha256,
      artifactSha256: artifactSha256,
      entrySha256: entrySha256,
    );
  }

  final String pluginId;
  final String manifestSha256;
  final String artifactSha256;
  final String entrySha256;

  bool matches(HutatsuPluginSideloadPin other) =>
      pluginId == other.pluginId &&
      manifestSha256 == other.manifestSha256 &&
      artifactSha256 == other.artifactSha256 &&
      entrySha256 == other.entrySha256;

  String toJson() => jsonEncode({
        'pluginId': pluginId,
        'manifestSha256': manifestSha256,
        'artifactSha256': artifactSha256,
        'entrySha256': entrySha256,
      });
}

enum HutatsuPluginSideloadPinVerdict {
  /// Belum ada pin: pertama kali, belum terautentikasi.
  firstUse,

  /// Sama persis dengan pin tersimpan.
  matchesPin,

  /// Beda dari pin tersimpan (atau pin plugin lain).
  pinMismatch,
}

/// Preview bundle terverifikasi strukturnya, siap
/// ditampilkan untuk persetujuan. Konstruktor privat:
/// hanya [hutatsuPluginSideloadInspect] yang bisa
/// membuatnya, dan prepare memverifikasi ulang hash
/// byte-nya sebelum gate.
class HutatsuPluginSideloadPreview {
  HutatsuPluginSideloadPreview._({
    required this.fileName,
    required this.manifest,
    required List<int> manifestBytes,
    required List<int> artifactBytes,
    required List<int> entryBytes,
    required this.pinCandidate,
  })  : manifestBytes = List.unmodifiable(manifestBytes),
        artifactBytes = List.unmodifiable(artifactBytes),
        entryBytes = List.unmodifiable(entryBytes);

  /// Nama berkas pilihan pengguna (sudah divalidasi
  /// bukan path); hanya untuk tampilan, tidak pernah
  /// dipakai sebagai path penyimpanan.
  final String fileName;
  final HutatsuPluginManifest manifest;
  final List<int> manifestBytes;
  final List<int> artifactBytes;
  final List<int> entryBytes;

  /// Pin yang akan tercatat bila pengguna menyetujui.
  final HutatsuPluginSideloadPin pinCandidate;
}

class HutatsuPluginSideloadInspectResult {
  const HutatsuPluginSideloadInspectResult.ok(this.preview)
      : reject = null,
        manifestReject = null;
  const HutatsuPluginSideloadInspectResult.rejected(
    this.reject, {
    this.manifestReject,
  }) : preview = null;

  final HutatsuPluginSideloadPreview? preview;
  final HutatsuPluginSideloadReject? reject;
  final HutatsuPluginManifestReject? manifestReject;
  bool get isOk => preview != null;
  String? get message =>
      reject == null ? null : hutatsuPluginSideloadRejectMessage(reject!);
}

/// Persetujuan sideload eksplisit pengguna. Hash
/// eksplisit wajib datang dari pengguna/jalur tepercaya;
/// pemanggil tidak boleh mengisinya otomatis dari
/// manifest (itu membatalkan gunanya).
class HutatsuPluginSideloadConsent {
  HutatsuPluginSideloadConsent({
    required this.warningAcknowledged,
    required this.explicitConsent,
    required this.expectedArtifactSha256,
    required this.consentBinding,
    this.existingPin,
    this.allowRepin = false,
  });

  final bool warningAcknowledged;
  final bool explicitConsent;
  final String? expectedArtifactSha256;

  /// Binding dari manifest yang benar-benar ditampilkan.
  final HutatsuPluginConsentBinding? consentBinding;

  /// Pin tersimpan plugin ini, bila pernah sideload.
  final HutatsuPluginSideloadPin? existingPin;

  /// Re-pin eksplisit sesudah peringatan pin berubah.
  final bool allowRepin;
}

/// Paket sideload terverifikasi penuh, siap dicatat
/// install manager (nonaktif semua profil) saat merge.
/// Bukan plugin aktif dan bukan kode yang dijalankan.
class HutatsuPluginSideloadPackage {
  HutatsuPluginSideloadPackage._({
    required this.manifest,
    required List<int> manifestBytes,
    required List<int> artifactBytes,
    required List<int> entryBytes,
    required this.pin,
    required this.pinVerdict,
  })  : manifestBytes = List.unmodifiable(manifestBytes),
        artifactBytes = List.unmodifiable(artifactBytes),
        entryBytes = List.unmodifiable(entryBytes);

  final HutatsuPluginManifest manifest;
  final List<int> manifestBytes;
  final List<int> artifactBytes;
  final List<int> entryBytes;

  /// Pin yang wajib disimpan menggantikan pin lama.
  final HutatsuPluginSideloadPin pin;
  final HutatsuPluginSideloadPinVerdict pinVerdict;

  HutatsuPluginSource get source =>
      HutatsuPluginSource.manualSideload;
}

class HutatsuPluginSideloadPrepareResult {
  const HutatsuPluginSideloadPrepareResult.ok(this.package)
      : reject = null,
        gateResult = null;
  const HutatsuPluginSideloadPrepareResult.rejected(
    this.reject, {
    this.gateResult,
  }) : package = null;

  final HutatsuPluginSideloadPackage? package;
  final HutatsuPluginSideloadReject? reject;

  /// Rincian gate fondasi pada penolakan gateRejected.
  final HutatsuPluginGateResult? gateResult;
  bool get isOk => package != null;
  String? get message => gateResult?.message ??
      (reject == null
          ? null
          : hutatsuPluginSideloadRejectMessage(reject!));
}

HutatsuPluginSideloadReject? _contextReject(
  HutatsuPluginGateContext context,
) {
  if (!context.identityLoaded) {
    return HutatsuPluginSideloadReject.identityNotLoaded;
  }
  if (context.isKids) return HutatsuPluginSideloadReject.kidsProfile;
  if (context.isIncognito) {
    return HutatsuPluginSideloadReject.incognito;
  }
  return null;
}

/// Nama berkas tampilan sah: bukan path, tanpa
/// separator/kontrol/bidi/invisible, maks 128 karakter.
/// Ekstensi tidak dipercaya dan tidak diwajibkan; isi
/// bundle yang menentukan.
bool hutatsuPluginSideloadIsValidFileName(String name) {
  if (name.isEmpty || name.length > 128) return false;
  if (name.contains('/') || name.contains('\\')) return false;
  if (name == '.' || name == '..') return false;
  for (final unit in name.codeUnits) {
    if (unit < 0x20 || unit == 0x7f) return false;
    // Bidi controls + invisible format characters.
    if ((unit >= 0x202a && unit <= 0x202e) ||
        (unit >= 0x2066 && unit <= 0x2069) ||
        unit == 0x200b ||
        unit == 0x200e ||
        unit == 0x200f ||
        unit == 0xfeff) {
      return false;
    }
  }
  return true;
}

/// Path logis di dalam bundle sah hanya tiga nama
/// persis; fungsi ini menolak bentuk traversal apa pun
/// sebelum pencocokan nama, supaya penolakannya jelas.
bool hutatsuPluginSideloadIsSafeBundlePath(String path) {
  if (path.isEmpty || path.length > 64) return false;
  if (path.contains('\\') ||
      path.contains('\x00') ||
      path.startsWith('/') ||
      path.endsWith('/')) {
    return false;
  }
  // Drive letter / skema: "C:..." atau "x://...".
  if (path.length >= 2 && path[1] == ':') return false;
  for (final segment in path.split('/')) {
    if (segment.isEmpty || segment == '.' || segment == '..') {
      return false;
    }
  }
  return path == hutatsuPluginSideloadManifestPath ||
      path == hutatsuPluginSideloadArtifactPath ||
      path == hutatsuPluginSideloadEntryPath;
}

int _maxBytesForPath(String path) => switch (path) {
      hutatsuPluginSideloadManifestPath =>
        hutatsuPluginManifestMaxBytes,
      hutatsuPluginSideloadArtifactPath =>
        hutatsuPluginSideloadArtifactMaxBytes,
      _ => hutatsuPluginSideloadEntryMaxBytes,
    };

final RegExp _canonicalBase64 = RegExp(
  r'^(?:[A-Za-z0-9+/]{4})*(?:[A-Za-z0-9+/]{2}==|[A-Za-z0-9+/]{3}=)?$',
);

/// Fase 1: periksa bundle pilihan pengguna menjadi
/// preview. Konteks Kids/incognito/identitas diperiksa
/// sebelum byte bundle disentuh.
HutatsuPluginSideloadInspectResult hutatsuPluginSideloadInspect({
  required HutatsuPluginGateContext context,
  required String fileName,
  required List<int> bundleBytes,
}) {
  HutatsuPluginSideloadInspectResult rejected(
    HutatsuPluginSideloadReject reject, {
    HutatsuPluginManifestReject? manifestReject,
  }) =>
      HutatsuPluginSideloadInspectResult.rejected(
        reject,
        manifestReject: manifestReject,
      );

  final contextReject = _contextReject(context);
  if (contextReject != null) return rejected(contextReject);
  if (!hutatsuPluginSideloadIsValidFileName(fileName)) {
    return rejected(HutatsuPluginSideloadReject.badFileName);
  }
  if (bundleBytes.isEmpty) {
    return rejected(HutatsuPluginSideloadReject.bundleEmpty);
  }
  if (bundleBytes.length > hutatsuPluginSideloadBundleMaxBytes) {
    return rejected(HutatsuPluginSideloadReject.bundleTooLarge);
  }
  if (!hutatsuPluginHasValidByteValues(bundleBytes)) {
    return rejected(HutatsuPluginSideloadReject.bundleInvalidBytes);
  }
  final String raw;
  try {
    raw = utf8.decode(bundleBytes);
  } on FormatException {
    return rejected(HutatsuPluginSideloadReject.bundleNotUtf8);
  }
  final keyScan = hutatsuPluginScanJsonKeys(raw);
  if (keyScan == HutatsuPluginJsonKeyScan.duplicate) {
    return rejected(HutatsuPluginSideloadReject.duplicateKey);
  }
  if (keyScan == HutatsuPluginJsonKeyScan.malformed) {
    return rejected(HutatsuPluginSideloadReject.bundleNotJsonObject);
  }
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return rejected(HutatsuPluginSideloadReject.bundleNotJsonObject);
  }
  if (decoded is! Map<String, dynamic>) {
    return rejected(HutatsuPluginSideloadReject.bundleNotJsonObject);
  }
  if (hutatsuPluginHasCredentialField(decoded)) {
    return rejected(HutatsuPluginSideloadReject.credentialField);
  }
  const bundleFields = {'bundleVersion', 'files'};
  if (!decoded.keys.every(bundleFields.contains)) {
    return rejected(HutatsuPluginSideloadReject.unknownField);
  }
  if (decoded['bundleVersion'] !=
      hutatsuPluginSideloadBundleVersion) {
    return rejected(HutatsuPluginSideloadReject.badBundleVersion);
  }
  final filesRaw = decoded['files'];
  if (filesRaw is! List || filesRaw.length != 3) {
    return rejected(HutatsuPluginSideloadReject.badFiles);
  }

  final files = <String, List<int>>{};
  for (final entryRaw in filesRaw) {
    if (entryRaw is! Map<String, dynamic>) {
      return rejected(HutatsuPluginSideloadReject.badFileEntry);
    }
    const entryFields = {'path', 'sha256', 'base64'};
    if (entryRaw.length != entryFields.length ||
        !entryRaw.keys.every(entryFields.contains)) {
      return rejected(HutatsuPluginSideloadReject.badFileEntry);
    }
    final path = entryRaw['path'];
    final sha256 = entryRaw['sha256'];
    final base64Raw = entryRaw['base64'];
    if (path is! String || sha256 is! String || base64Raw is! String) {
      return rejected(HutatsuPluginSideloadReject.badFileEntry);
    }
    if (!hutatsuPluginSideloadIsSafeBundlePath(path)) {
      // Bedakan traversal/bentuk rusak dari nama asing
      // yang bentuknya aman tetapi tidak terduga.
      final traversalLike = path.contains('/') ||
          path.contains('..') ||
          path.contains('\\') ||
          path.startsWith('/') ||
          (path.length >= 2 && path[1] == ':');
      return rejected(
        traversalLike
            ? HutatsuPluginSideloadReject.badPath
            : HutatsuPluginSideloadReject.unexpectedPath,
      );
    }
    if (files.containsKey(path)) {
      return rejected(HutatsuPluginSideloadReject.duplicatePath);
    }
    if (!hutatsuPluginIsSha256(sha256)) {
      return rejected(HutatsuPluginSideloadReject.fileHashMalformed);
    }
    // Batas base64 sebelum decode: string raksasa tidak
    // pernah di-decode hanya untuk ditolak sesudahnya.
    final maxBytes = _maxBytesForPath(path);
    final maxBase64Length = ((maxBytes + 2) ~/ 3) * 4;
    if (base64Raw.length > maxBase64Length) {
      return rejected(HutatsuPluginSideloadReject.fileTooLarge);
    }
    if (base64Raw.isEmpty || !_canonicalBase64.hasMatch(base64Raw)) {
      return rejected(HutatsuPluginSideloadReject.badBase64);
    }
    final List<int> bytes;
    try {
      bytes = base64Decode(base64Raw);
    } on FormatException {
      return rejected(HutatsuPluginSideloadReject.badBase64);
    }
    // Kanonik persis: encode ulang wajib sama, sehingga
    // padding bit tak-nol dan varian longgar ditolak.
    if (base64Encode(bytes) != base64Raw) {
      return rejected(HutatsuPluginSideloadReject.badBase64);
    }
    if (bytes.isEmpty) {
      return rejected(HutatsuPluginSideloadReject.fileEmpty);
    }
    if (bytes.length > maxBytes) {
      return rejected(HutatsuPluginSideloadReject.fileTooLarge);
    }
    if (hutatsuPluginSha256Hex(bytes) != sha256) {
      return rejected(HutatsuPluginSideloadReject.fileHashMismatch);
    }
    files[path] = bytes;
  }
  for (final required in const [
    hutatsuPluginSideloadManifestPath,
    hutatsuPluginSideloadArtifactPath,
    hutatsuPluginSideloadEntryPath,
  ]) {
    if (!files.containsKey(required)) {
      return rejected(HutatsuPluginSideloadReject.missingPath);
    }
  }

  final manifestBytes = files[hutatsuPluginSideloadManifestPath]!;
  final artifactBytes = files[hutatsuPluginSideloadArtifactPath]!;
  final entryBytes = files[hutatsuPluginSideloadEntryPath]!;

  final String manifestRaw;
  try {
    manifestRaw = utf8.decode(manifestBytes);
  } on FormatException {
    return rejected(
      HutatsuPluginSideloadReject.manifestInvalid,
      manifestReject: HutatsuPluginManifestReject.notJsonObject,
    );
  }
  final manifestResult = hutatsuPluginParseManifest(manifestRaw);
  final manifest = manifestResult.manifest;
  if (manifest == null) {
    return rejected(
      HutatsuPluginSideloadReject.manifestInvalid,
      manifestReject: manifestResult.reject,
    );
  }
  if (hutatsuPluginSha256Hex(artifactBytes) != manifest.sha256) {
    return rejected(HutatsuPluginSideloadReject.artifactHashMismatch);
  }

  final entryReject = _validateEntryIdentity(manifest, entryBytes);
  if (entryReject != null) return rejected(entryReject);

  return HutatsuPluginSideloadInspectResult.ok(
    HutatsuPluginSideloadPreview._(
      fileName: fileName,
      manifest: manifest,
      manifestBytes: manifestBytes,
      artifactBytes: artifactBytes,
      entryBytes: entryBytes,
      pinCandidate: HutatsuPluginSideloadPin(
        pluginId: manifest.id,
        manifestSha256: hutatsuPluginSha256Hex(manifestBytes),
        artifactSha256: manifest.sha256,
        entrySha256: hutatsuPluginSha256Hex(entryBytes),
      ),
    ),
  );
}

/// Identitas entry minimal tanpa menduplikasi seam
/// eksekusi: entry wajib dokumen JSON deklaratif yang
/// id+versinya sama persis manifest, kind (bila ada)
/// sama, runtime (bila ada) persis `declarative`, dan
/// hooks (bila ada) subset kemampuan manifest. Parse
/// deklaratif penuh + verifikasi load adalah wilayah
/// seam eksekusi saat merge.
HutatsuPluginSideloadReject? _validateEntryIdentity(
  HutatsuPluginManifest manifest,
  List<int> entryBytes,
) {
  final String raw;
  try {
    raw = utf8.decode(entryBytes);
  } on FormatException {
    return HutatsuPluginSideloadReject.entryNotJsonObject;
  }
  final keyScan = hutatsuPluginScanJsonKeys(raw);
  if (keyScan == HutatsuPluginJsonKeyScan.duplicate) {
    return HutatsuPluginSideloadReject.duplicateKey;
  }
  if (keyScan == HutatsuPluginJsonKeyScan.malformed) {
    return HutatsuPluginSideloadReject.entryNotJsonObject;
  }
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return HutatsuPluginSideloadReject.entryNotJsonObject;
  }
  if (decoded is! Map<String, dynamic>) {
    return HutatsuPluginSideloadReject.entryNotJsonObject;
  }
  if (hutatsuPluginHasCredentialField(decoded)) {
    return HutatsuPluginSideloadReject.credentialField;
  }
  if (decoded['id'] != manifest.id ||
      decoded['version'] != manifest.version) {
    return HutatsuPluginSideloadReject.entryIdentityMismatch;
  }
  final kind = decoded['kind'];
  if (kind != null && kind != manifest.kind.name) {
    return HutatsuPluginSideloadReject.entryIdentityMismatch;
  }
  final runtime = decoded['runtime'];
  if (runtime != null && runtime != 'declarative') {
    return HutatsuPluginSideloadReject.entryRuntimeNotDeclarative;
  }
  final hooks = decoded['hooks'];
  if (hooks != null) {
    if (hooks is! List) {
      return HutatsuPluginSideloadReject.entryHooksNotSubset;
    }
    final allowed =
        manifest.capabilities.map((c) => c.wireName).toSet();
    final seen = <String>{};
    for (final hook in hooks) {
      if (hook is! String ||
          !allowed.contains(hook) ||
          !seen.add(hook)) {
        return HutatsuPluginSideloadReject.entryHooksNotSubset;
      }
    }
  }
  return null;
}

/// Fase 2: gate sideload penuh + pin TOFU atas preview.
/// Konteks diperiksa ulang di sini (profil bisa berganti
/// sesudah preview), byte preview di-hash ulang, dan
/// tidak ada persetujuan yang dibuatkan otomatis.
HutatsuPluginSideloadPrepareResult hutatsuPluginSideloadPrepare({
  required HutatsuPluginGateContext context,
  required HutatsuPluginSideloadPreview preview,
  required HutatsuPluginSideloadConsent consent,
}) {
  final contextReject = _contextReject(context);
  if (contextReject != null) {
    return HutatsuPluginSideloadPrepareResult.rejected(contextReject);
  }
  // Byte preview wajib masih persis yang di-inspect.
  if (hutatsuPluginSha256Hex(preview.manifestBytes) !=
          preview.pinCandidate.manifestSha256 ||
      hutatsuPluginSha256Hex(preview.artifactBytes) !=
          preview.manifest.sha256 ||
      hutatsuPluginSha256Hex(preview.entryBytes) !=
          preview.pinCandidate.entrySha256 ||
      preview.pinCandidate.pluginId != preview.manifest.id ||
      preview.pinCandidate.artifactSha256 !=
          preview.manifest.sha256) {
    return const HutatsuPluginSideloadPrepareResult.rejected(
      HutatsuPluginSideloadReject.fileHashMismatch,
    );
  }

  final existingPin = consent.existingPin;
  final HutatsuPluginSideloadPinVerdict pinVerdict;
  if (existingPin == null) {
    pinVerdict = HutatsuPluginSideloadPinVerdict.firstUse;
  } else if (existingPin.matches(preview.pinCandidate)) {
    pinVerdict = HutatsuPluginSideloadPinVerdict.matchesPin;
  } else {
    pinVerdict = HutatsuPluginSideloadPinVerdict.pinMismatch;
    if (!consent.allowRepin) {
      return const HutatsuPluginSideloadPrepareResult.rejected(
        HutatsuPluginSideloadReject.pinMismatch,
      );
    }
  }

  final gateResult = hutatsuPluginGate(
    context,
    HutatsuPluginGateRequest(
      manifest: preview.manifest,
      action: HutatsuPluginGateAction.sideload,
      source: HutatsuPluginSource.manualSideload,
      artifactBytes: preview.artifactBytes,
      consentBinding: consent.consentBinding,
      sideloadWarningAcknowledged: consent.warningAcknowledged,
      sideloadExplicitConsent: consent.explicitConsent,
      sideloadExpectedSha256: consent.expectedArtifactSha256,
    ),
  );
  if (!gateResult.isAllowed) {
    return HutatsuPluginSideloadPrepareResult.rejected(
      HutatsuPluginSideloadReject.gateRejected,
      gateResult: gateResult,
    );
  }

  return HutatsuPluginSideloadPrepareResult.ok(
    HutatsuPluginSideloadPackage._(
      manifest: preview.manifest,
      manifestBytes: preview.manifestBytes,
      artifactBytes: preview.artifactBytes,
      entryBytes: preview.entryBytes,
      pin: preview.pinCandidate,
      pinVerdict: pinVerdict,
    ),
  );
}
