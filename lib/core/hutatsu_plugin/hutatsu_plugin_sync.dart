/// Plugin sync Hutatsu di atas fondasi plugin:
/// manifest `kind=sync` dengan izin per kemampuan
/// untuk sinkronisasi tracker dan backup; kontrak
/// data minimal; dan gate pemanggilan fail-closed.
///
/// TANPA KREDENSIAL, TANPA PENGECUALIAN: plugin sync
/// tidak pernah menerima token/password/apiKey/
/// kredensial apa pun — field semacam itu (termasuk
/// senyawa ternormalisasi pola fondasi, bersarang di
/// kedalaman mana pun) ditolak parser. Autentikasi ke
/// layanan eksternal (tracker/backup) adalah urusan
/// seam host di LUAR plugin nanti; kontrak ini tidak
/// punya field untuk membawanya dan enum kemampuan
/// fondasi tidak punya akses kredensial/profil mentah.
///
/// Data yang boleh menyeberang HANYA yang disetujui
/// eksplisit per operasi ([HutatsuPluginSyncRequest]
/// `.dataApproved` wajib true, diperiksa sebelum isi):
/// - Tracker: status per item yang disetujui satu per
///   satu (id eksternal opaque terbatas, jenis media,
///   status enum tertutup, progres angka terbatas,
///   skor persen opsional, cap waktu opsional). Tanpa
///   judul bebas, tanpa catatan/ulasan, tanpa riwayat,
///   tanpa library utuh: pull hanya boleh mengembalikan
///   item yang ref-nya diminta persis.
/// - Backup: HANYA blob opaque terenkripsi format
///   tertutup [HutatsuPluginSyncBackupFormat] + sha256
///   yang wajib cocok dengan byte blob + ukuran yang
///   wajib cocok dan ter-cap. Plaintext library tidak
///   pernah sah di kontrak ini; format selain
///   terenkripsi ditolak. Kontrak murni ini tidak bisa
///   membuktikan blob benar-benar terenkripsi —
///   seam host WAJIB mengenkripsi dengan kunci yang
///   tidak pernah dilihat plugin sebelum export, dan
///   mendekripsi + memvalidasi isi sesudah import
///   hanya sesudah hash cocok dan pengguna menyetujui
///   eksplisit (hash yang ditampilkan ke pengguna
///   wajib hash yang diverifikasi di sini).
///
/// Kedua kemampuan sync ([HutatsuPluginCapability]
/// `.trackerSyncProvide` / `.backupProvide`) sensitif:
/// wajib persetujuan eksplisit per kemampuan yang
/// terikat manifest persis lewat
/// [HutatsuPluginConsentBinding]. Kemampuan generik
/// lama syncRead/syncWrite tidak mengizinkan operasi
/// apa pun di kontrak ini.
///
/// CAVEAT SEAM: ini kontrak + gate murni, belum ada
/// seam UI/eksekusi/fetch/auth. Gate pemanggilan tidak
/// memeriksa ulang byte/hash artefak: seam wajib hanya
/// memanggil plugin yang sudah lolos gate pasang/
/// aktifkan fondasi dengan binding yang sama, dan
/// memverifikasi ulang bila artefak berubah. Respons
/// belum boleh diterapkan (status tracker ditulis,
/// backup diimpor, URL dibuka) hanya karena terparse:
/// seam WAJIB memanggil
/// [hutatsuPluginSyncValidateResponseForRequest]
/// dengan konteks + manifest + binding TERKINI —
/// fungsi itu menjalankan ulang gate (Kids/incognito/
/// persetujuan bisa berubah sesudah request), mengikat
/// respons ke request persis (subset ref, hash backup
/// persis), dan hanya mengizinkan egress URL ke host
/// entry/artifact manifest yang disetujui bila
/// networkFetch dinyatakan DAN disetujui. Fetcher seam
/// tetap wajib cek resolusi DNS/IP, port 443 saja,
/// redirect = egress baru wajib validasi ulang.
library;

import 'dart:convert';

import 'hutatsu_plugin_artifact.dart';
import 'hutatsu_plugin_gate.dart';
import 'hutatsu_plugin_manifest.dart';
import 'hutatsu_plugin_strict_json.dart';
import 'hutatsu_plugin_url.dart';

/// Operasi sync yang boleh diminta host ke plugin.
/// Tiap operasi terikat tepat satu kemampuan sensitif.
enum HutatsuPluginSyncOperation {
  trackerPush,
  trackerPull,
  backupExport,
  backupImport,
}

extension HutatsuPluginSyncOperationInfo
    on HutatsuPluginSyncOperation {
  String get wireName => name;

  /// Kemampuan manifest yang wajib dinyatakan plugin
  /// dan disetujui eksplisit untuk operasi ini.
  HutatsuPluginCapability get capability => switch (this) {
        HutatsuPluginSyncOperation.trackerPush ||
        HutatsuPluginSyncOperation.trackerPull =>
          HutatsuPluginCapability.trackerSyncProvide,
        HutatsuPluginSyncOperation.backupExport ||
        HutatsuPluginSyncOperation.backupImport =>
          HutatsuPluginCapability.backupProvide,
      };

  String get labelId => switch (this) {
        HutatsuPluginSyncOperation.trackerPush =>
          'Kirim status ke tracker',
        HutatsuPluginSyncOperation.trackerPull =>
          'Ambil status dari tracker',
        HutatsuPluginSyncOperation.backupExport =>
          'Ekspor backup terenkripsi',
        HutatsuPluginSyncOperation.backupImport =>
          'Impor backup terenkripsi',
      };
}

HutatsuPluginSyncOperation? hutatsuPluginSyncOperationFromWire(
  String wire,
) {
  for (final operation in HutatsuPluginSyncOperation.values) {
    if (operation.wireName == wire) return operation;
  }
  return null;
}

/// Kemampuan yang membuat manifest sync masuk kontrak
/// ini; minimal satu wajib dinyatakan. syncRead/
/// syncWrite generik fondasi sengaja tidak termasuk:
/// keduanya tidak mengizinkan operasi tracker/backup.
const Set<HutatsuPluginCapability> hutatsuPluginSyncCapabilities = {
  HutatsuPluginCapability.trackerSyncProvide,
  HutatsuPluginCapability.backupProvide,
};

/// Jenis media item tracker; enum tertutup, tanpa
/// judul/jenis bebas.
enum HutatsuPluginSyncMediaKind { anime, movie, manga, novel }

HutatsuPluginSyncMediaKind? hutatsuPluginSyncMediaKindFromWire(
  String wire,
) {
  for (final kind in HutatsuPluginSyncMediaKind.values) {
    if (kind.name == wire) return kind;
  }
  return null;
}

/// Status tontonan/baca per item; enum tertutup
/// netral tracker, tanpa status teks bebas.
enum HutatsuPluginSyncTrackerStatus {
  planned,
  current,
  paused,
  completed,
  dropped,
  repeating,
}

HutatsuPluginSyncTrackerStatus?
    hutatsuPluginSyncTrackerStatusFromWire(String wire) {
  for (final status in HutatsuPluginSyncTrackerStatus.values) {
    if (status.name == wire) return status;
  }
  return null;
}

/// Format blob backup yang sah: hanya blob opaque
/// terenkripsi Hutatsu v1. Tidak ada nilai plaintext/
/// JSON mentah di enum ini, jadi backup plaintext
/// library tidak bisa dinyatakan sah sama sekali.
enum HutatsuPluginSyncBackupFormat { hutatsuEncryptedV1 }

HutatsuPluginSyncBackupFormat?
    hutatsuPluginSyncBackupFormatFromWire(String wire) {
  for (final format in HutatsuPluginSyncBackupFormat.values) {
    if (format.name == wire) return format;
  }
  return null;
}

const int hutatsuPluginSyncSchemaVersion = 1;

/// Cap byte JSON request/respons: menampung blob
/// backup base64 maksimum (2 MiB byte ≈ 2,8 MiB
/// base64) + field lain; payload tracker jauh di
/// bawah ini dan di-cap per item di bawah.
const int hutatsuPluginSyncRequestMaxBytes = 4 * 1024 * 1024;
const int hutatsuPluginSyncResponseMaxBytes = 4 * 1024 * 1024;

/// Item tracker per request/respons: persetujuan per
/// item, bukan library utuh — 50 item sekali jalan
/// sudah besar untuk satu persetujuan eksplisit.
const int hutatsuPluginSyncMaxItems = 50;
const int hutatsuPluginSyncMaxExternalIdLength = 64;

/// Progres episode/chapter maksimum yang wajar.
const int hutatsuPluginSyncMaxProgress = 100000;
const int hutatsuPluginSyncMaxScorePercent = 100;

/// Cap waktu epoch detik maksimum (2100-01-01 UTC);
/// nilai raksasa/negatif ditolak.
const int hutatsuPluginSyncMaxUpdatedAtEpochSeconds = 4102444800;

/// Blob backup: minimum menampung nonce+tag enkripsi
/// (blob mungil bukan backup terenkripsi yang sah),
/// maksimum 2 MiB byte terdekode.
const int hutatsuPluginSyncBackupMinBytes = 32;
const int hutatsuPluginSyncBackupMaxBytes = 2 * 1024 * 1024;

/// Panjang base64 kanonik maksimum untuk blob di atas;
/// dicek sebelum dekode apa pun.
const int hutatsuPluginSyncBackupMaxBase64Length =
    ((hutatsuPluginSyncBackupMaxBytes + 2) ~/ 3) * 4;

/// Cap URL respons, pola reader: path/query adalah
/// kanal egress, dibatasi jauh di bawah 4096.
const int hutatsuPluginSyncMaxUrlLength = 512;
const int hutatsuPluginSyncMaxUrlPathLength = 256;
const int hutatsuPluginSyncMaxUrlQueryLength = 128;

// ---------------------------------------------------------------------------
// Manifest sync
// ---------------------------------------------------------------------------

enum HutatsuPluginSyncManifestReject {
  /// Ditolak fondasi (parser/struktur); rincian di
  /// [HutatsuPluginSyncManifestResult.foundationReject].
  foundation,
  notSyncKind,
  noSyncCapability,
}

class HutatsuPluginSyncManifestResult {
  const HutatsuPluginSyncManifestResult.ok(this.manifest)
      : reject = null,
        foundationReject = null;
  const HutatsuPluginSyncManifestResult.rejected(
    this.reject, {
    this.foundationReject,
  }) : manifest = null;

  final HutatsuPluginManifest? manifest;
  final HutatsuPluginSyncManifestReject? reject;
  final HutatsuPluginManifestReject? foundationReject;
  bool get isOk => manifest != null;
}

HutatsuPluginSyncManifestResult _syncManifestCheck(
  HutatsuPluginManifest manifest,
) {
  if (manifest.kind != HutatsuPluginKind.sync) {
    return const HutatsuPluginSyncManifestResult.rejected(
      HutatsuPluginSyncManifestReject.notSyncKind,
    );
  }
  final hasSyncCapability = manifest.capabilities.any(
    hutatsuPluginSyncCapabilities.contains,
  );
  if (!hasSyncCapability) {
    return const HutatsuPluginSyncManifestResult.rejected(
      HutatsuPluginSyncManifestReject.noSyncCapability,
    );
  }
  return HutatsuPluginSyncManifestResult.ok(manifest);
}

/// Parser manifest plugin sync dari teks mentah:
/// seluruh validasi ketat fondasi (field tak dikenal,
/// kredensial tersembunyi termasuk senyawa, URL
/// privat/blacklist, duplikat kunci, batas ukuran)
/// berlaku dulu, lalu kind wajib `sync` dan minimal
/// satu kemampuan tracker/backup wajib dinyatakan.
HutatsuPluginSyncManifestResult hutatsuPluginParseSyncManifest(
  String raw,
) {
  final parsed = hutatsuPluginParseManifest(raw);
  final manifest = parsed.manifest;
  if (manifest == null) {
    return HutatsuPluginSyncManifestResult.rejected(
      HutatsuPluginSyncManifestReject.foundation,
      foundationReject: parsed.reject,
    );
  }
  return _syncManifestCheck(manifest);
}

/// Validasi manifest sync yang dibangun manual
/// (melewati parser): struktur fondasi diperiksa
/// ulang, lalu kind + kemampuan sync. URL/hash
/// diperiksa gate pada tahapnya sendiri.
HutatsuPluginSyncManifestResult hutatsuPluginValidateSyncManifest(
  HutatsuPluginManifest manifest,
) {
  final structureReject =
      hutatsuPluginValidateManifestStructure(manifest);
  if (structureReject != null) {
    return HutatsuPluginSyncManifestResult.rejected(
      HutatsuPluginSyncManifestReject.foundation,
      foundationReject: structureReject,
    );
  }
  return _syncManifestCheck(manifest);
}

String hutatsuPluginSyncManifestRejectMessage(
  HutatsuPluginSyncManifestResult result,
) {
  return switch (result.reject) {
    null => 'Manifest plugin sync sah.',
    HutatsuPluginSyncManifestReject.foundation =>
      result.foundationReject == null
          ? 'Manifest plugin sync tidak sah, ditolak.'
          : hutatsuPluginManifestRejectMessage(
              result.foundationReject!,
            ),
    HutatsuPluginSyncManifestReject.notSyncKind =>
      'Plugin ini bukan plugin sync, ditolak.',
    HutatsuPluginSyncManifestReject.noSyncCapability =>
      'Plugin sync wajib menyatakan kemampuan tracker '
          'atau backup, ditolak.',
  };
}

// ---------------------------------------------------------------------------
// Pemeriksaan bersama: field terlarang + id + blob
// ---------------------------------------------------------------------------

/// Nama field data pribadi/riwayat/library yang tidak
/// pernah boleh menyeberang ke plugin sync, di
/// kedalaman mana pun. Dicek per token (pemisah +
/// camelCase) dan bentuk gabungan ternormalisasi,
/// pola reader/fondasi. `progress` sengaja TIDAK di
/// sini: progres angka per item yang disetujui adalah
/// inti kontrak tracker — tetapi senyawanya yang
/// membawa riwayat (progressHistory dsb.) tertangkap
/// token/needle riwayat, dan field progres utuh di
/// luar item tertangkap field-tak-dikenal per operasi.
/// Judul bebas (title/judul), catatan, dan ulasan
/// juga terlarang: kontrak ini tanpa teks bebas.
const Set<String> _forbiddenDataTokens = {
  'history',
  'histories',
  'profile',
  'profiles',
  'account',
  'accounts',
  'email',
  'emails',
  'library',
  'libraries',
  'bookmark',
  'bookmarks',
  'device',
  'devices',
  'location',
  'locations',
  'contact',
  'contacts',
  'phone',
  'user',
  'users',
  'username',
  'userid',
  'birthdate',
  'dob',
  'title',
  'titles',
  'judul',
  'note',
  'notes',
  'comment',
  'comments',
  'review',
  'reviews',
  'cover',
  'poster',
  'avatar',
  'genre',
  'genres',
  'friend',
  'friends',
  'follower',
  'followers',
  'collection',
  'collections',
  'shelf',
  'watchlist',
  'favorites',
  'favourites',
  'downloads',
  'plaintext',
  'unencrypted',
  'decrypted',
  'seed',
  'mnemonic',
  'cookie',
  'cookies',
};

const List<String> _forbiddenDataNeedles = [
  'history',
  'profile',
  'account',
  'bookmark',
  'library',
  'birthdate',
  'username',
  'userid',
  'title',
  'watchlist',
  'plaintext',
  'mnemonic',
];

bool _isForbiddenDataName(String name) {
  final tokens = name
      .replaceAllMapped(
        RegExp(r'([a-z0-9])([A-Z])'),
        (match) => '${match.group(1)} ${match.group(2)}',
      )
      .toLowerCase()
      .split(RegExp(r'[^a-z0-9]+'))
      .where((token) => token.isNotEmpty);
  if (tokens.any(_forbiddenDataTokens.contains)) return true;
  final normalized =
      name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  return _forbiddenDataNeedles.any(normalized.contains);
}

/// Batas struktur map publik FromMap, pola reader:
/// kontrak sah paling dalam 3 tingkat dan di bawah
/// 400 node. Batas ini jauh di atas kontrak sah,
/// tetapi menutup map/list siklik atau bersarang
/// sangat dalam yang membuat pemindaian rekursif
/// crash, dan struktur raksasa tanpa henti.
const int _maxMapDepth = 16;
const int _maxMapNodes = 1024;

enum _MapScanReject { credentialField, forbiddenDataField, cyclicOrTooDeep }

/// Pindai kunci kredensial + data terlarang di seluruh
/// struktur secara ITERATIF (stack eksplisit, himpunan
/// identitas leluhur: siklus tertangkap, DAG sah),
/// cap kedalaman + node per kunjungan. Kredensial
/// didahulukan atas data terlarang; struktur
/// siklik/terlalu dalam/raksasa ditolak fail-closed.
_MapScanReject? _scanMapFields(Map<String, dynamic> root) {
  var foundCredential = false;
  var foundForbidden = false;
  var nodes = 0;
  final ancestors = Set<Object>.identity();
  final stack = <(Object?, int, bool)>[(root, 0, false)];
  while (stack.isNotEmpty) {
    final (value, depth, isExit) = stack.removeLast();
    if (isExit) {
      ancestors.remove(value);
      continue;
    }
    if (value is Map) {
      if (depth > _maxMapDepth || !ancestors.add(value)) {
        return _MapScanReject.cyclicOrTooDeep;
      }
      nodes += value.length;
      if (nodes > _maxMapNodes) {
        return _MapScanReject.cyclicOrTooDeep;
      }
      stack.add((value, depth, true));
      for (final entry in value.entries) {
        final key = entry.key;
        if (key is String) {
          if (hutatsuPluginIsCredentialName(key)) {
            foundCredential = true;
          }
          if (_isForbiddenDataName(key)) foundForbidden = true;
        }
        stack.add((entry.value, depth + 1, false));
      }
    } else if (value is List) {
      if (depth > _maxMapDepth || !ancestors.add(value)) {
        return _MapScanReject.cyclicOrTooDeep;
      }
      nodes += value.length;
      if (nodes > _maxMapNodes) {
        return _MapScanReject.cyclicOrTooDeep;
      }
      stack.add((value, depth, true));
      for (final entry in value) {
        stack.add((entry, depth + 1, false));
      }
    }
  }
  if (foundCredential) return _MapScanReject.credentialField;
  if (foundForbidden) return _MapScanReject.forbiddenDataField;
  return null;
}

/// Id eksternal tracker: opaque dan ketat — charset
/// ASCII aman URL tanpa spasi, tanpa `/ ? # @`
/// (bukan URL), tanpa karakter tak terlihat/bidi
/// (charset di bawah menutup semuanya), tanpa titik
/// di awal/akhir berurutan yang menyamar path.
final RegExp _externalIdPattern = RegExp(
  r'^[A-Za-z0-9][A-Za-z0-9._~:-]{0,63}$',
);

bool _isValidExternalId(String value) {
  if (value.isEmpty ||
      value.length > hutatsuPluginSyncMaxExternalIdLength) {
    return false;
  }
  if (!_externalIdPattern.hasMatch(value)) return false;
  if (value.contains('..') || value.endsWith('.')) return false;
  return true;
}

enum _BlobReject { badFormat, badBlob, badHash, hashMismatch, badSize }

/// Validasi blob backup opaque: format hanya
/// terenkripsi v1, base64 KANONIK (re-encode persis,
/// padding benar) dengan cap panjang sebelum dekode,
/// ukuran terdekode di rentang cap dan sama persis
/// [byteLength] yang dinyatakan, sha256 format sah
/// dan sama persis hash byte terdekode. Plaintext
/// tidak punya jalan masuk: format plaintext tidak
/// ada di enum dan blob bukan base64 kanonik ditolak.
_BlobReject? _validateBackupBlob({
  required HutatsuPluginSyncBackupFormat? format,
  required String? blobBase64,
  required String? sha256,
  required int? byteLength,
}) {
  if (format == null) return _BlobReject.badFormat;
  if (blobBase64 == null ||
      blobBase64.isEmpty ||
      blobBase64.length > hutatsuPluginSyncBackupMaxBase64Length ||
      blobBase64.length % 4 != 0) {
    return _BlobReject.badBlob;
  }
  List<int> bytes;
  try {
    bytes = base64Decode(blobBase64);
  } on FormatException {
    return _BlobReject.badBlob;
  }
  if (base64Encode(bytes) != blobBase64) {
    return _BlobReject.badBlob;
  }
  if (bytes.length < hutatsuPluginSyncBackupMinBytes ||
      bytes.length > hutatsuPluginSyncBackupMaxBytes) {
    return _BlobReject.badSize;
  }
  if (byteLength == null || byteLength != bytes.length) {
    return _BlobReject.badSize;
  }
  if (sha256 == null || !hutatsuPluginIsSha256(sha256)) {
    return _BlobReject.badHash;
  }
  if (hutatsuPluginSha256Hex(bytes) != sha256) {
    return _BlobReject.hashMismatch;
  }
  return null;
}

(Map<String, dynamic>?, _JsonObjectReject?) _decodeStrictObject(
  String raw,
  int maxBytes,
) {
  if (raw.length > maxBytes || utf8.encode(raw).length > maxBytes) {
    return (null, _JsonObjectReject.tooLarge);
  }
  final keyScan = hutatsuPluginScanJsonKeys(raw);
  if (keyScan == HutatsuPluginJsonKeyScan.duplicate) {
    return (null, _JsonObjectReject.duplicateKey);
  }
  if (keyScan == HutatsuPluginJsonKeyScan.malformed) {
    return (null, _JsonObjectReject.notJsonObject);
  }
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return (null, _JsonObjectReject.notJsonObject);
  }
  if (decoded is! Map<String, dynamic>) {
    return (null, _JsonObjectReject.notJsonObject);
  }
  return (decoded, null);
}

enum _JsonObjectReject { tooLarge, duplicateKey, notJsonObject }

// ---------------------------------------------------------------------------
// Item tracker
// ---------------------------------------------------------------------------

/// Rujukan satu item tracker: id eksternal opaque +
/// jenis media. Tanpa judul, tanpa apa pun lain.
class HutatsuPluginSyncTrackerRef {
  const HutatsuPluginSyncTrackerRef({
    required this.externalId,
    required this.mediaKind,
  });

  final String externalId;
  final HutatsuPluginSyncMediaKind mediaKind;

  String get _key => '${mediaKind.name}/$externalId';
}

/// Status satu item tracker yang disetujui eksplisit.
/// Tanpa judul/catatan/ulasan: hanya status enum,
/// progres angka terbatas, skor persen opsional, dan
/// cap waktu opsional untuk resolusi konflik.
class HutatsuPluginSyncTrackerItem {
  const HutatsuPluginSyncTrackerItem({
    required this.externalId,
    required this.mediaKind,
    required this.status,
    required this.progress,
    this.progressTotal,
    this.scorePercent,
    this.updatedAtEpochSeconds,
  });

  final String externalId;
  final HutatsuPluginSyncMediaKind mediaKind;
  final HutatsuPluginSyncTrackerStatus status;

  /// Episode/chapter tercapai, 0..100000.
  final int progress;

  /// Total episode/chapter bila diketahui, 1..100000
  /// dan tidak di bawah [progress].
  final int? progressTotal;

  /// Skor pengguna 0..100 bila dinyatakan.
  final int? scorePercent;

  /// Cap waktu perubahan, epoch detik terbatas.
  final int? updatedAtEpochSeconds;

  HutatsuPluginSyncTrackerRef get ref =>
      HutatsuPluginSyncTrackerRef(
        externalId: externalId,
        mediaKind: mediaKind,
      );
}

bool _isValidTrackerRef(HutatsuPluginSyncTrackerRef ref) =>
    _isValidExternalId(ref.externalId);

bool _isValidTrackerItem(HutatsuPluginSyncTrackerItem item) {
  if (!_isValidExternalId(item.externalId)) return false;
  if (item.progress < 0 ||
      item.progress > hutatsuPluginSyncMaxProgress) {
    return false;
  }
  final total = item.progressTotal;
  if (total != null &&
      (total < 1 ||
          total > hutatsuPluginSyncMaxProgress ||
          total < item.progress)) {
    return false;
  }
  final score = item.scorePercent;
  if (score != null &&
      (score < 0 || score > hutatsuPluginSyncMaxScorePercent)) {
    return false;
  }
  final updatedAt = item.updatedAtEpochSeconds;
  if (updatedAt != null &&
      (updatedAt < 0 ||
          updatedAt > hutatsuPluginSyncMaxUpdatedAtEpochSeconds)) {
    return false;
  }
  return true;
}

bool _hasDuplicateRefs(
  Iterable<HutatsuPluginSyncTrackerRef> refs,
) {
  final seen = <String>{};
  for (final ref in refs) {
    if (!seen.add(ref._key)) return true;
  }
  return false;
}

// ---------------------------------------------------------------------------
// Request: host -> plugin, hanya data yang disetujui
// ---------------------------------------------------------------------------

enum HutatsuPluginSyncRequestReject {
  tooLarge,
  notJsonObject,
  duplicateKey,
  cyclicOrTooDeep,
  credentialField,
  forbiddenDataField,
  unknownField,
  missingField,
  badSchemaVersion,
  badOperation,
  fieldNotForOperation,
  dataNotApproved,
  badItems,
  badRefs,
  badBackupFormat,
  badBackupBlob,
  badBackupHash,
  backupHashMismatch,
  badBackupSize,
}

/// Satu permintaan ke plugin sync. Kontrak minimal
/// per operasi, tepat satu bentuk:
/// - trackerPush: [items] status per item disetujui.
/// - trackerPull: [refs] rujukan item yang diminta.
/// - backupExport: blob terenkripsi + hash + ukuran.
/// - backupImport: tanpa blob; [expectedBackupSha256]
///   opsional mem-pin hash backup yang boleh kembali.
/// Tidak ada kredensial, judul, riwayat, profil, atau
/// library utuh di sini, dan parser menolak field
/// semacam itu bila diselundupkan.
class HutatsuPluginSyncRequest {
  HutatsuPluginSyncRequest({
    required this.schemaVersion,
    required this.operation,
    required this.dataApproved,
    List<HutatsuPluginSyncTrackerItem> items = const [],
    List<HutatsuPluginSyncTrackerRef> refs = const [],
    this.backupFormat,
    this.backupBlobBase64,
    this.backupSha256,
    this.backupByteLength,
    this.expectedBackupSha256,
  })  : items = List.unmodifiable(items),
        refs = List.unmodifiable(refs);

  final int schemaVersion;
  final HutatsuPluginSyncOperation operation;

  /// Persetujuan eksplisit pengguna atas data operasi
  /// ini (item/blob persis ini); wajib true,
  /// ketiadaan/false ditolak sebelum isi diperiksa.
  final bool dataApproved;

  /// Hanya trackerPush, 1..50 item unik.
  final List<HutatsuPluginSyncTrackerItem> items;

  /// Hanya trackerPull, 1..50 ref unik.
  final List<HutatsuPluginSyncTrackerRef> refs;

  /// Hanya backupExport.
  final HutatsuPluginSyncBackupFormat? backupFormat;
  final String? backupBlobBase64;
  final String? backupSha256;
  final int? backupByteLength;

  /// Hanya backupImport, opsional: pin sha256 backup
  /// yang diizinkan kembali (mis. dari export yang
  /// disetujui pengguna sebelumnya).
  final String? expectedBackupSha256;
}

class HutatsuPluginSyncRequestResult {
  const HutatsuPluginSyncRequestResult.ok(this.request)
      : reject = null;
  const HutatsuPluginSyncRequestResult.rejected(this.reject)
      : request = null;

  final HutatsuPluginSyncRequest? request;
  final HutatsuPluginSyncRequestReject? reject;
  bool get isOk => request != null;
}

const Set<String> _requestFields = {
  'schemaVersion',
  'operation',
  'dataApproved',
  'items',
  'refs',
  'backupFormat',
  'backupBlobBase64',
  'backupSha256',
  'backupByteLength',
  'expectedBackupSha256',
};

Set<String> _requestFieldsFor(
  HutatsuPluginSyncOperation operation,
) =>
    switch (operation) {
      HutatsuPluginSyncOperation.trackerPush => const {
          'schemaVersion',
          'operation',
          'dataApproved',
          'items',
        },
      HutatsuPluginSyncOperation.trackerPull => const {
          'schemaVersion',
          'operation',
          'dataApproved',
          'refs',
        },
      HutatsuPluginSyncOperation.backupExport => const {
          'schemaVersion',
          'operation',
          'dataApproved',
          'backupFormat',
          'backupBlobBase64',
          'backupSha256',
          'backupByteLength',
        },
      HutatsuPluginSyncOperation.backupImport => const {
          'schemaVersion',
          'operation',
          'dataApproved',
          'expectedBackupSha256',
        },
    };

HutatsuPluginSyncRequestReject _requestBlobReject(
  _BlobReject reject,
) =>
    switch (reject) {
      _BlobReject.badFormat =>
        HutatsuPluginSyncRequestReject.badBackupFormat,
      _BlobReject.badBlob =>
        HutatsuPluginSyncRequestReject.badBackupBlob,
      _BlobReject.badHash =>
        HutatsuPluginSyncRequestReject.badBackupHash,
      _BlobReject.hashMismatch =>
        HutatsuPluginSyncRequestReject.backupHashMismatch,
      _BlobReject.badSize =>
        HutatsuPluginSyncRequestReject.badBackupSize,
    };

/// Validasi request yang dibangun manual; null lolos.
/// Persetujuan data diperiksa sebelum isi, supaya data
/// yang belum disetujui tidak diproses sama sekali.
HutatsuPluginSyncRequestReject? hutatsuPluginSyncValidateRequest(
  HutatsuPluginSyncRequest request,
) {
  if (request.schemaVersion != hutatsuPluginSyncSchemaVersion) {
    return HutatsuPluginSyncRequestReject.badSchemaVersion;
  }
  if (!request.dataApproved) {
    return HutatsuPluginSyncRequestReject.dataNotApproved;
  }
  final hasBackupBlob = request.backupFormat != null ||
      request.backupBlobBase64 != null ||
      request.backupSha256 != null ||
      request.backupByteLength != null;
  switch (request.operation) {
    case HutatsuPluginSyncOperation.trackerPush:
      if (request.refs.isNotEmpty ||
          hasBackupBlob ||
          request.expectedBackupSha256 != null) {
        return HutatsuPluginSyncRequestReject.fieldNotForOperation;
      }
      if (request.items.isEmpty ||
          request.items.length > hutatsuPluginSyncMaxItems) {
        return HutatsuPluginSyncRequestReject.badItems;
      }
      for (final item in request.items) {
        if (!_isValidTrackerItem(item)) {
          return HutatsuPluginSyncRequestReject.badItems;
        }
      }
      if (_hasDuplicateRefs(request.items.map((item) => item.ref))) {
        return HutatsuPluginSyncRequestReject.badItems;
      }
      return null;
    case HutatsuPluginSyncOperation.trackerPull:
      if (request.items.isNotEmpty ||
          hasBackupBlob ||
          request.expectedBackupSha256 != null) {
        return HutatsuPluginSyncRequestReject.fieldNotForOperation;
      }
      if (request.refs.isEmpty ||
          request.refs.length > hutatsuPluginSyncMaxItems) {
        return HutatsuPluginSyncRequestReject.badRefs;
      }
      for (final ref in request.refs) {
        if (!_isValidTrackerRef(ref)) {
          return HutatsuPluginSyncRequestReject.badRefs;
        }
      }
      if (_hasDuplicateRefs(request.refs)) {
        return HutatsuPluginSyncRequestReject.badRefs;
      }
      return null;
    case HutatsuPluginSyncOperation.backupExport:
      if (request.items.isNotEmpty ||
          request.refs.isNotEmpty ||
          request.expectedBackupSha256 != null) {
        return HutatsuPluginSyncRequestReject.fieldNotForOperation;
      }
      final blobReject = _validateBackupBlob(
        format: request.backupFormat,
        blobBase64: request.backupBlobBase64,
        sha256: request.backupSha256,
        byteLength: request.backupByteLength,
      );
      return blobReject == null
          ? null
          : _requestBlobReject(blobReject);
    case HutatsuPluginSyncOperation.backupImport:
      if (request.items.isNotEmpty ||
          request.refs.isNotEmpty ||
          hasBackupBlob) {
        return HutatsuPluginSyncRequestReject.fieldNotForOperation;
      }
      final expected = request.expectedBackupSha256;
      if (expected != null && !hutatsuPluginIsSha256(expected)) {
        return HutatsuPluginSyncRequestReject.badBackupHash;
      }
      return null;
  }
}

const Set<String> _itemFields = {
  'externalId',
  'mediaKind',
  'status',
  'progress',
  'progressTotal',
  'scorePercent',
  'updatedAtEpochSeconds',
};

const Set<String> _refFields = {'externalId', 'mediaKind'};

/// Parse satu item dari map; null = tidak sah.
/// Field tak dikenal di dalam item juga null di sini,
/// pemanggil membedakannya lewat pemeriksaan kunci.
HutatsuPluginSyncTrackerItem? _itemFromMap(
  Map<String, dynamic> map,
) {
  final externalId = map['externalId'];
  final mediaKindRaw = map['mediaKind'];
  final statusRaw = map['status'];
  final progress = map['progress'];
  if (externalId is! String ||
      mediaKindRaw is! String ||
      statusRaw is! String ||
      progress is! int) {
    return null;
  }
  final mediaKind = hutatsuPluginSyncMediaKindFromWire(mediaKindRaw);
  final status = hutatsuPluginSyncTrackerStatusFromWire(statusRaw);
  if (mediaKind == null || status == null) return null;
  final progressTotal = map['progressTotal'];
  final scorePercent = map['scorePercent'];
  final updatedAt = map['updatedAtEpochSeconds'];
  if ((map.containsKey('progressTotal') && progressTotal is! int) ||
      (map.containsKey('scorePercent') && scorePercent is! int) ||
      (map.containsKey('updatedAtEpochSeconds') &&
          updatedAt is! int)) {
    return null;
  }
  final item = HutatsuPluginSyncTrackerItem(
    externalId: externalId,
    mediaKind: mediaKind,
    status: status,
    progress: progress,
    progressTotal: progressTotal as int?,
    scorePercent: scorePercent as int?,
    updatedAtEpochSeconds: updatedAt as int?,
  );
  return _isValidTrackerItem(item) ? item : null;
}

HutatsuPluginSyncTrackerRef? _refFromMap(
  Map<String, dynamic> map,
) {
  final externalId = map['externalId'];
  final mediaKindRaw = map['mediaKind'];
  if (externalId is! String || mediaKindRaw is! String) {
    return null;
  }
  final mediaKind = hutatsuPluginSyncMediaKindFromWire(mediaKindRaw);
  if (mediaKind == null) return null;
  final ref = HutatsuPluginSyncTrackerRef(
    externalId: externalId,
    mediaKind: mediaKind,
  );
  return _isValidTrackerRef(ref) ? ref : null;
}

HutatsuPluginSyncRequestResult hutatsuPluginSyncRequestFromMap(
  Map<String, dynamic> map,
) {
  HutatsuPluginSyncRequestResult rejected(
    HutatsuPluginSyncRequestReject reject,
  ) =>
      HutatsuPluginSyncRequestResult.rejected(reject);

  final scanReject = _scanMapFields(map);
  if (scanReject != null) {
    return rejected(switch (scanReject) {
      _MapScanReject.cyclicOrTooDeep =>
        HutatsuPluginSyncRequestReject.cyclicOrTooDeep,
      _MapScanReject.credentialField =>
        HutatsuPluginSyncRequestReject.credentialField,
      _MapScanReject.forbiddenDataField =>
        HutatsuPluginSyncRequestReject.forbiddenDataField,
    });
  }
  for (final key in map.keys) {
    if (!_requestFields.contains(key)) {
      return rejected(HutatsuPluginSyncRequestReject.unknownField);
    }
  }
  if (!map.containsKey('schemaVersion') ||
      !map.containsKey('operation') ||
      !map.containsKey('dataApproved')) {
    return rejected(HutatsuPluginSyncRequestReject.missingField);
  }
  final schemaVersion = map['schemaVersion'];
  if (schemaVersion is! int ||
      schemaVersion != hutatsuPluginSyncSchemaVersion) {
    return rejected(
      HutatsuPluginSyncRequestReject.badSchemaVersion,
    );
  }
  final operationRaw = map['operation'];
  final operation = operationRaw is String
      ? hutatsuPluginSyncOperationFromWire(operationRaw)
      : null;
  if (operation == null) {
    return rejected(HutatsuPluginSyncRequestReject.badOperation);
  }
  final allowedFields = _requestFieldsFor(operation);
  for (final key in map.keys) {
    if (!allowedFields.contains(key)) {
      return rejected(
        HutatsuPluginSyncRequestReject.fieldNotForOperation,
      );
    }
  }
  // Persetujuan sebelum isi: data belum disetujui
  // ditolak tanpa memeriksa isinya.
  if (map['dataApproved'] != true) {
    return rejected(HutatsuPluginSyncRequestReject.dataNotApproved);
  }

  switch (operation) {
    case HutatsuPluginSyncOperation.trackerPush:
      if (!map.containsKey('items')) {
        return rejected(HutatsuPluginSyncRequestReject.missingField);
      }
      final itemsRaw = map['items'];
      if (itemsRaw is! List ||
          itemsRaw.isEmpty ||
          itemsRaw.length > hutatsuPluginSyncMaxItems) {
        return rejected(HutatsuPluginSyncRequestReject.badItems);
      }
      final items = <HutatsuPluginSyncTrackerItem>[];
      for (final entry in itemsRaw) {
        if (entry is! Map<String, dynamic>) {
          return rejected(HutatsuPluginSyncRequestReject.badItems);
        }
        for (final key in entry.keys) {
          if (!_itemFields.contains(key)) {
            return rejected(
              HutatsuPluginSyncRequestReject.unknownField,
            );
          }
        }
        final item = _itemFromMap(entry);
        if (item == null) {
          return rejected(HutatsuPluginSyncRequestReject.badItems);
        }
        items.add(item);
      }
      final request = HutatsuPluginSyncRequest(
        schemaVersion: schemaVersion,
        operation: operation,
        dataApproved: true,
        items: items,
      );
      final validateReject = hutatsuPluginSyncValidateRequest(request);
      return validateReject == null
          ? HutatsuPluginSyncRequestResult.ok(request)
          : rejected(validateReject);
    case HutatsuPluginSyncOperation.trackerPull:
      if (!map.containsKey('refs')) {
        return rejected(HutatsuPluginSyncRequestReject.missingField);
      }
      final refsRaw = map['refs'];
      if (refsRaw is! List ||
          refsRaw.isEmpty ||
          refsRaw.length > hutatsuPluginSyncMaxItems) {
        return rejected(HutatsuPluginSyncRequestReject.badRefs);
      }
      final refs = <HutatsuPluginSyncTrackerRef>[];
      for (final entry in refsRaw) {
        if (entry is! Map<String, dynamic>) {
          return rejected(HutatsuPluginSyncRequestReject.badRefs);
        }
        for (final key in entry.keys) {
          if (!_refFields.contains(key)) {
            return rejected(
              HutatsuPluginSyncRequestReject.unknownField,
            );
          }
        }
        final ref = _refFromMap(entry);
        if (ref == null) {
          return rejected(HutatsuPluginSyncRequestReject.badRefs);
        }
        refs.add(ref);
      }
      final request = HutatsuPluginSyncRequest(
        schemaVersion: schemaVersion,
        operation: operation,
        dataApproved: true,
        refs: refs,
      );
      final validateReject = hutatsuPluginSyncValidateRequest(request);
      return validateReject == null
          ? HutatsuPluginSyncRequestResult.ok(request)
          : rejected(validateReject);
    case HutatsuPluginSyncOperation.backupExport:
      for (final key in const [
        'backupFormat',
        'backupBlobBase64',
        'backupSha256',
        'backupByteLength',
      ]) {
        if (!map.containsKey(key)) {
          return rejected(
            HutatsuPluginSyncRequestReject.missingField,
          );
        }
      }
      final formatRaw = map['backupFormat'];
      final blobRaw = map['backupBlobBase64'];
      final shaRaw = map['backupSha256'];
      final lengthRaw = map['backupByteLength'];
      if (blobRaw is! String) {
        return rejected(
          HutatsuPluginSyncRequestReject.badBackupBlob,
        );
      }
      if (shaRaw is! String) {
        return rejected(
          HutatsuPluginSyncRequestReject.badBackupHash,
        );
      }
      if (lengthRaw is! int) {
        return rejected(
          HutatsuPluginSyncRequestReject.badBackupSize,
        );
      }
      final request = HutatsuPluginSyncRequest(
        schemaVersion: schemaVersion,
        operation: operation,
        dataApproved: true,
        backupFormat: formatRaw is String
            ? hutatsuPluginSyncBackupFormatFromWire(formatRaw)
            : null,
        backupBlobBase64: blobRaw,
        backupSha256: shaRaw,
        backupByteLength: lengthRaw,
      );
      final validateReject = hutatsuPluginSyncValidateRequest(request);
      return validateReject == null
          ? HutatsuPluginSyncRequestResult.ok(request)
          : rejected(validateReject);
    case HutatsuPluginSyncOperation.backupImport:
      final expectedRaw = map['expectedBackupSha256'];
      if (map.containsKey('expectedBackupSha256') &&
          expectedRaw is! String) {
        return rejected(
          HutatsuPluginSyncRequestReject.badBackupHash,
        );
      }
      final request = HutatsuPluginSyncRequest(
        schemaVersion: schemaVersion,
        operation: operation,
        dataApproved: true,
        expectedBackupSha256: expectedRaw as String?,
      );
      final validateReject = hutatsuPluginSyncValidateRequest(request);
      return validateReject == null
          ? HutatsuPluginSyncRequestResult.ok(request)
          : rejected(validateReject);
  }
}

HutatsuPluginSyncRequestResult hutatsuPluginParseSyncRequest(
  String raw,
) {
  final (map, reject) = _decodeStrictObject(
    raw,
    hutatsuPluginSyncRequestMaxBytes,
  );
  if (map == null) {
    return HutatsuPluginSyncRequestResult.rejected(switch (reject!) {
      _JsonObjectReject.tooLarge =>
        HutatsuPluginSyncRequestReject.tooLarge,
      _JsonObjectReject.duplicateKey =>
        HutatsuPluginSyncRequestReject.duplicateKey,
      _JsonObjectReject.notJsonObject =>
        HutatsuPluginSyncRequestReject.notJsonObject,
    });
  }
  return hutatsuPluginSyncRequestFromMap(map);
}

String hutatsuPluginSyncRequestRejectMessage(
  HutatsuPluginSyncRequestReject reject,
) {
  return switch (reject) {
    HutatsuPluginSyncRequestReject.tooLarge =>
      'Permintaan plugin sync terlalu besar, ditolak.',
    HutatsuPluginSyncRequestReject.notJsonObject =>
      'Permintaan plugin sync bukan objek JSON yang sah, ditolak.',
    HutatsuPluginSyncRequestReject.duplicateKey =>
      'Permintaan plugin sync memuat kunci duplikat, ditolak.',
    HutatsuPluginSyncRequestReject.cyclicOrTooDeep =>
      'Struktur permintaan plugin sync siklik, terlalu '
          'dalam, atau terlalu besar, ditolak.',
    HutatsuPluginSyncRequestReject.credentialField =>
      'Plugin sync tidak boleh membawa kredensial, ditolak.',
    HutatsuPluginSyncRequestReject.forbiddenDataField =>
      'Plugin sync tidak boleh menerima riwayat, profil, '
          'judul, atau library, ditolak.',
    HutatsuPluginSyncRequestReject.unknownField =>
      'Permintaan plugin sync memuat field tak dikenal, ditolak.',
    HutatsuPluginSyncRequestReject.missingField =>
      'Permintaan plugin sync kekurangan field wajib, ditolak.',
    HutatsuPluginSyncRequestReject.badSchemaVersion =>
      'Versi skema permintaan plugin sync tidak didukung, ditolak.',
    HutatsuPluginSyncRequestReject.badOperation =>
      'Operasi plugin sync tidak dikenal, ditolak.',
    HutatsuPluginSyncRequestReject.fieldNotForOperation =>
      'Field permintaan tidak cocok dengan operasinya, ditolak.',
    HutatsuPluginSyncRequestReject.dataNotApproved =>
      'Data belum disetujui untuk plugin sync, ditolak.',
    HutatsuPluginSyncRequestReject.badItems =>
      'Item tracker plugin sync tidak sah, ditolak.',
    HutatsuPluginSyncRequestReject.badRefs =>
      'Rujukan item tracker plugin sync tidak sah, ditolak.',
    HutatsuPluginSyncRequestReject.badBackupFormat =>
      'Format backup wajib blob terenkripsi Hutatsu, ditolak.',
    HutatsuPluginSyncRequestReject.badBackupBlob =>
      'Blob backup plugin sync tidak sah, ditolak.',
    HutatsuPluginSyncRequestReject.badBackupHash =>
      'Hash backup plugin sync tidak sah, ditolak.',
    HutatsuPluginSyncRequestReject.backupHashMismatch =>
      'Hash backup tidak cocok dengan blob-nya, ditolak.',
    HutatsuPluginSyncRequestReject.badBackupSize =>
      'Ukuran backup plugin sync tidak sah, ditolak.',
  };
}

// ---------------------------------------------------------------------------
// Response: plugin -> host, ketat per operasi
// ---------------------------------------------------------------------------

enum HutatsuPluginSyncResponseReject {
  tooLarge,
  notJsonObject,
  duplicateKey,
  cyclicOrTooDeep,
  credentialField,
  forbiddenDataField,
  unknownField,
  missingField,
  badSchemaVersion,
  badOperation,
  fieldNotForOperation,
  badItems,
  badAcceptedRefs,
  badBackupFormat,
  badBackupBlob,
  badBackupHash,
  backupHashMismatch,
  badBackupSize,
  badRemoteUrl,
  privateHost,
  blacklistedHost,
  invalidRequest,
  operationMismatch,

  /// Respons memuat ref/item yang tidak diminta persis
  /// di request (plugin mengembalikan data di luar
  /// persetujuan, mis. library lain).
  unrequestedData,

  /// Ack export/import tidak cocok hash/ukuran/pin
  /// request persis.
  backupAckMismatch,

  /// Gate pemanggilan ulang tidak mengizinkan;
  /// rincian di hasil validasi per-request.
  gateNotAllowed,

  /// Host remoteUrl bukan host entry/artifact
  /// manifest yang disetujui persis.
  egressHostNotApproved,

  /// remoteUrl ada tetapi networkFetch tidak
  /// dinyatakan dan/atau tidak disetujui eksplisit.
  networkFetchNotApproved,
}

/// Respons plugin sync, tepat satu bentuk per operasi:
/// trackerPush = ref yang diterima, trackerPull =
/// item yang diminta, backupExport = ack hash+ukuran
/// persis, backupImport = blob terenkripsi + hash +
/// ukuran. [remoteUrl] opsional di semua operasi
/// (halaman tracker/lokasi backup) tetapi BELUM izin
/// membuka: host wajib terikat entry/artifact +
/// networkFetch disetujui di validasi per-request.
class HutatsuPluginSyncResponse {
  HutatsuPluginSyncResponse({
    required this.schemaVersion,
    required this.operation,
    List<HutatsuPluginSyncTrackerRef> acceptedRefs = const [],
    List<HutatsuPluginSyncTrackerItem> items = const [],
    this.storedSha256,
    this.storedByteLength,
    this.backupFormat,
    this.backupBlobBase64,
    this.backupSha256,
    this.backupByteLength,
    this.remoteUrl,
  })  : acceptedRefs = List.unmodifiable(acceptedRefs),
        items = List.unmodifiable(items);

  final int schemaVersion;
  final HutatsuPluginSyncOperation operation;

  /// Hanya trackerPush, 0..50 ref unik (subset request
  /// diperiksa validasi per-request).
  final List<HutatsuPluginSyncTrackerRef> acceptedRefs;

  /// Hanya trackerPull, 0..50 item unik (subset ref
  /// yang diminta diperiksa validasi per-request;
  /// kosong sah = tidak ditemukan di tracker).
  final List<HutatsuPluginSyncTrackerItem> items;

  /// Hanya backupExport: hash+ukuran yang tersimpan,
  /// wajib sama persis request di validasi per-request.
  final String? storedSha256;
  final int? storedByteLength;

  /// Hanya backupImport: blob terenkripsi + hash yang
  /// wajib cocok byte-nya + ukuran yang wajib cocok.
  final HutatsuPluginSyncBackupFormat? backupFormat;
  final String? backupBlobBase64;
  final String? backupSha256;
  final int? backupByteLength;

  /// URL HTTPS kanonik publik opsional, port 443,
  /// panjang total/path/query ter-cap. BELUM izin
  /// membuka/mengambil (lihat validasi per-request).
  final String? remoteUrl;
}

class HutatsuPluginSyncResponseResult {
  const HutatsuPluginSyncResponseResult.ok(this.response)
      : reject = null;
  const HutatsuPluginSyncResponseResult.rejected(this.reject)
      : response = null;

  final HutatsuPluginSyncResponse? response;
  final HutatsuPluginSyncResponseReject? reject;
  bool get isOk => response != null;
}

const Set<String> _responseFields = {
  'schemaVersion',
  'operation',
  'acceptedRefs',
  'items',
  'storedSha256',
  'storedByteLength',
  'backupFormat',
  'backupBlobBase64',
  'backupSha256',
  'backupByteLength',
  'remoteUrl',
};

Set<String> _responseFieldsFor(
  HutatsuPluginSyncOperation operation,
) =>
    switch (operation) {
      HutatsuPluginSyncOperation.trackerPush => const {
          'schemaVersion',
          'operation',
          'acceptedRefs',
          'remoteUrl',
        },
      HutatsuPluginSyncOperation.trackerPull => const {
          'schemaVersion',
          'operation',
          'items',
          'remoteUrl',
        },
      HutatsuPluginSyncOperation.backupExport => const {
          'schemaVersion',
          'operation',
          'storedSha256',
          'storedByteLength',
          'remoteUrl',
        },
      HutatsuPluginSyncOperation.backupImport => const {
          'schemaVersion',
          'operation',
          'backupFormat',
          'backupBlobBase64',
          'backupSha256',
          'backupByteLength',
          'remoteUrl',
        },
    };

HutatsuPluginSyncResponseReject _responseBlobReject(
  _BlobReject reject,
) =>
    switch (reject) {
      _BlobReject.badFormat =>
        HutatsuPluginSyncResponseReject.badBackupFormat,
      _BlobReject.badBlob =>
        HutatsuPluginSyncResponseReject.badBackupBlob,
      _BlobReject.badHash =>
        HutatsuPluginSyncResponseReject.badBackupHash,
      _BlobReject.hashMismatch =>
        HutatsuPluginSyncResponseReject.backupHashMismatch,
      _BlobReject.badSize =>
        HutatsuPluginSyncResponseReject.badBackupSize,
    };

HutatsuPluginSyncResponseReject? _remoteUrlReject(
  String raw, {
  required bool requireCanonical,
}) {
  if (raw.length > hutatsuPluginSyncMaxUrlLength) {
    return HutatsuPluginSyncResponseReject.badRemoteUrl;
  }
  final parsed = Uri.tryParse(raw.trim());
  if (parsed != null &&
      (parsed.path.length > hutatsuPluginSyncMaxUrlPathLength ||
          parsed.query.length > hutatsuPluginSyncMaxUrlQueryLength ||
          (parsed.hasPort && parsed.port != 443))) {
    return HutatsuPluginSyncResponseReject.badRemoteUrl;
  }
  final urlClass = hutatsuPluginClassifyUrl(
    raw,
    role: HutatsuPluginUrlRole.homepage,
  );
  switch (urlClass) {
    case HutatsuPluginUrlClass.ok:
      break;
    case HutatsuPluginUrlClass.nonHttpsOrUserinfo:
      return HutatsuPluginSyncResponseReject.badRemoteUrl;
    case HutatsuPluginUrlClass.privateOrInvalidHost:
      return HutatsuPluginSyncResponseReject.privateHost;
    case HutatsuPluginUrlClass.blacklistedHost:
      return HutatsuPluginSyncResponseReject.blacklistedHost;
  }
  if (requireCanonical &&
      hutatsuPluginCanonicalHttpsUrl(
            raw,
            role: HutatsuPluginUrlRole.homepage,
          ) !=
          raw) {
    return HutatsuPluginSyncResponseReject.badRemoteUrl;
  }
  return null;
}

/// Validasi SINTAKSIS respons yang dibangun manual;
/// null lolos. Ini BUKAN izin menerapkan/membuka:
/// subset request, hash ack/pin, host URL, dan
/// konteks belum diperiksa. Seam wajib memakai
/// [hutatsuPluginSyncValidateResponseForRequest].
HutatsuPluginSyncResponseReject? hutatsuPluginSyncValidateResponse(
  HutatsuPluginSyncResponse response,
) {
  if (response.schemaVersion != hutatsuPluginSyncSchemaVersion) {
    return HutatsuPluginSyncResponseReject.badSchemaVersion;
  }
  final hasBackupBlob = response.backupFormat != null ||
      response.backupBlobBase64 != null ||
      response.backupSha256 != null ||
      response.backupByteLength != null;
  final hasStoredAck =
      response.storedSha256 != null || response.storedByteLength != null;
  switch (response.operation) {
    case HutatsuPluginSyncOperation.trackerPush:
      if (response.items.isNotEmpty || hasBackupBlob || hasStoredAck) {
        return HutatsuPluginSyncResponseReject.fieldNotForOperation;
      }
      if (response.acceptedRefs.length > hutatsuPluginSyncMaxItems) {
        return HutatsuPluginSyncResponseReject.badAcceptedRefs;
      }
      for (final ref in response.acceptedRefs) {
        if (!_isValidTrackerRef(ref)) {
          return HutatsuPluginSyncResponseReject.badAcceptedRefs;
        }
      }
      if (_hasDuplicateRefs(response.acceptedRefs)) {
        return HutatsuPluginSyncResponseReject.badAcceptedRefs;
      }
    case HutatsuPluginSyncOperation.trackerPull:
      if (response.acceptedRefs.isNotEmpty ||
          hasBackupBlob ||
          hasStoredAck) {
        return HutatsuPluginSyncResponseReject.fieldNotForOperation;
      }
      if (response.items.length > hutatsuPluginSyncMaxItems) {
        return HutatsuPluginSyncResponseReject.badItems;
      }
      for (final item in response.items) {
        if (!_isValidTrackerItem(item)) {
          return HutatsuPluginSyncResponseReject.badItems;
        }
      }
      if (_hasDuplicateRefs(response.items.map((item) => item.ref))) {
        return HutatsuPluginSyncResponseReject.badItems;
      }
    case HutatsuPluginSyncOperation.backupExport:
      if (response.acceptedRefs.isNotEmpty ||
          response.items.isNotEmpty ||
          hasBackupBlob) {
        return HutatsuPluginSyncResponseReject.fieldNotForOperation;
      }
      final storedSha = response.storedSha256;
      if (storedSha == null || !hutatsuPluginIsSha256(storedSha)) {
        return HutatsuPluginSyncResponseReject.badBackupHash;
      }
      final storedLength = response.storedByteLength;
      if (storedLength == null ||
          storedLength < hutatsuPluginSyncBackupMinBytes ||
          storedLength > hutatsuPluginSyncBackupMaxBytes) {
        return HutatsuPluginSyncResponseReject.badBackupSize;
      }
    case HutatsuPluginSyncOperation.backupImport:
      if (response.acceptedRefs.isNotEmpty ||
          response.items.isNotEmpty ||
          hasStoredAck) {
        return HutatsuPluginSyncResponseReject.fieldNotForOperation;
      }
      final blobReject = _validateBackupBlob(
        format: response.backupFormat,
        blobBase64: response.backupBlobBase64,
        sha256: response.backupSha256,
        byteLength: response.backupByteLength,
      );
      if (blobReject != null) return _responseBlobReject(blobReject);
  }
  final remoteUrl = response.remoteUrl;
  if (remoteUrl != null) {
    return _remoteUrlReject(remoteUrl, requireCanonical: true);
  }
  return null;
}

HutatsuPluginSyncResponseResult hutatsuPluginSyncResponseFromMap(
  Map<String, dynamic> map,
) {
  HutatsuPluginSyncResponseResult rejected(
    HutatsuPluginSyncResponseReject reject,
  ) =>
      HutatsuPluginSyncResponseResult.rejected(reject);

  final scanReject = _scanMapFields(map);
  if (scanReject != null) {
    return rejected(switch (scanReject) {
      _MapScanReject.cyclicOrTooDeep =>
        HutatsuPluginSyncResponseReject.cyclicOrTooDeep,
      _MapScanReject.credentialField =>
        HutatsuPluginSyncResponseReject.credentialField,
      _MapScanReject.forbiddenDataField =>
        HutatsuPluginSyncResponseReject.forbiddenDataField,
    });
  }
  for (final key in map.keys) {
    if (!_responseFields.contains(key)) {
      return rejected(HutatsuPluginSyncResponseReject.unknownField);
    }
  }
  if (!map.containsKey('schemaVersion') ||
      !map.containsKey('operation')) {
    return rejected(HutatsuPluginSyncResponseReject.missingField);
  }
  final schemaVersion = map['schemaVersion'];
  if (schemaVersion is! int ||
      schemaVersion != hutatsuPluginSyncSchemaVersion) {
    return rejected(
      HutatsuPluginSyncResponseReject.badSchemaVersion,
    );
  }
  final operationRaw = map['operation'];
  final operation = operationRaw is String
      ? hutatsuPluginSyncOperationFromWire(operationRaw)
      : null;
  if (operation == null) {
    return rejected(HutatsuPluginSyncResponseReject.badOperation);
  }
  final allowedFields = _responseFieldsFor(operation);
  for (final key in map.keys) {
    if (!allowedFields.contains(key)) {
      return rejected(
        HutatsuPluginSyncResponseReject.fieldNotForOperation,
      );
    }
  }

  String? remoteUrl;
  if (map.containsKey('remoteUrl')) {
    final remoteRaw = map['remoteUrl'];
    if (remoteRaw is! String) {
      return rejected(HutatsuPluginSyncResponseReject.badRemoteUrl);
    }
    final urlReject = _remoteUrlReject(
      remoteRaw,
      requireCanonical: false,
    );
    if (urlReject != null) return rejected(urlReject);
    remoteUrl = hutatsuPluginCanonicalHttpsUrl(
      remoteRaw,
      role: HutatsuPluginUrlRole.homepage,
    );
  }

  HutatsuPluginSyncResponseResult finish(
    HutatsuPluginSyncResponse response,
  ) {
    final validateReject = hutatsuPluginSyncValidateResponse(response);
    return validateReject == null
        ? HutatsuPluginSyncResponseResult.ok(response)
        : rejected(validateReject);
  }

  switch (operation) {
    case HutatsuPluginSyncOperation.trackerPush:
      if (!map.containsKey('acceptedRefs')) {
        return rejected(
          HutatsuPluginSyncResponseReject.missingField,
        );
      }
      final refsRaw = map['acceptedRefs'];
      if (refsRaw is! List ||
          refsRaw.length > hutatsuPluginSyncMaxItems) {
        return rejected(
          HutatsuPluginSyncResponseReject.badAcceptedRefs,
        );
      }
      final refs = <HutatsuPluginSyncTrackerRef>[];
      for (final entry in refsRaw) {
        if (entry is! Map<String, dynamic>) {
          return rejected(
            HutatsuPluginSyncResponseReject.badAcceptedRefs,
          );
        }
        for (final key in entry.keys) {
          if (!_refFields.contains(key)) {
            return rejected(
              HutatsuPluginSyncResponseReject.unknownField,
            );
          }
        }
        final ref = _refFromMap(entry);
        if (ref == null) {
          return rejected(
            HutatsuPluginSyncResponseReject.badAcceptedRefs,
          );
        }
        refs.add(ref);
      }
      return finish(
        HutatsuPluginSyncResponse(
          schemaVersion: schemaVersion,
          operation: operation,
          acceptedRefs: refs,
          remoteUrl: remoteUrl,
        ),
      );
    case HutatsuPluginSyncOperation.trackerPull:
      if (!map.containsKey('items')) {
        return rejected(
          HutatsuPluginSyncResponseReject.missingField,
        );
      }
      final itemsRaw = map['items'];
      if (itemsRaw is! List ||
          itemsRaw.length > hutatsuPluginSyncMaxItems) {
        return rejected(HutatsuPluginSyncResponseReject.badItems);
      }
      final items = <HutatsuPluginSyncTrackerItem>[];
      for (final entry in itemsRaw) {
        if (entry is! Map<String, dynamic>) {
          return rejected(HutatsuPluginSyncResponseReject.badItems);
        }
        for (final key in entry.keys) {
          if (!_itemFields.contains(key)) {
            return rejected(
              HutatsuPluginSyncResponseReject.unknownField,
            );
          }
        }
        final item = _itemFromMap(entry);
        if (item == null) {
          return rejected(HutatsuPluginSyncResponseReject.badItems);
        }
        items.add(item);
      }
      return finish(
        HutatsuPluginSyncResponse(
          schemaVersion: schemaVersion,
          operation: operation,
          items: items,
          remoteUrl: remoteUrl,
        ),
      );
    case HutatsuPluginSyncOperation.backupExport:
      if (!map.containsKey('storedSha256') ||
          !map.containsKey('storedByteLength')) {
        return rejected(
          HutatsuPluginSyncResponseReject.missingField,
        );
      }
      final storedShaRaw = map['storedSha256'];
      final storedLengthRaw = map['storedByteLength'];
      if (storedShaRaw is! String) {
        return rejected(
          HutatsuPluginSyncResponseReject.badBackupHash,
        );
      }
      if (storedLengthRaw is! int) {
        return rejected(
          HutatsuPluginSyncResponseReject.badBackupSize,
        );
      }
      return finish(
        HutatsuPluginSyncResponse(
          schemaVersion: schemaVersion,
          operation: operation,
          storedSha256: storedShaRaw,
          storedByteLength: storedLengthRaw,
          remoteUrl: remoteUrl,
        ),
      );
    case HutatsuPluginSyncOperation.backupImport:
      for (final key in const [
        'backupFormat',
        'backupBlobBase64',
        'backupSha256',
        'backupByteLength',
      ]) {
        if (!map.containsKey(key)) {
          return rejected(
            HutatsuPluginSyncResponseReject.missingField,
          );
        }
      }
      final formatRaw = map['backupFormat'];
      final blobRaw = map['backupBlobBase64'];
      final shaRaw = map['backupSha256'];
      final lengthRaw = map['backupByteLength'];
      if (blobRaw is! String) {
        return rejected(
          HutatsuPluginSyncResponseReject.badBackupBlob,
        );
      }
      if (shaRaw is! String) {
        return rejected(
          HutatsuPluginSyncResponseReject.badBackupHash,
        );
      }
      if (lengthRaw is! int) {
        return rejected(
          HutatsuPluginSyncResponseReject.badBackupSize,
        );
      }
      return finish(
        HutatsuPluginSyncResponse(
          schemaVersion: schemaVersion,
          operation: operation,
          backupFormat: formatRaw is String
              ? hutatsuPluginSyncBackupFormatFromWire(formatRaw)
              : null,
          backupBlobBase64: blobRaw,
          backupSha256: shaRaw,
          backupByteLength: lengthRaw,
          remoteUrl: remoteUrl,
        ),
      );
  }
}

HutatsuPluginSyncResponseResult hutatsuPluginParseSyncResponse(
  String raw,
) {
  final (map, reject) = _decodeStrictObject(
    raw,
    hutatsuPluginSyncResponseMaxBytes,
  );
  if (map == null) {
    return HutatsuPluginSyncResponseResult.rejected(
      switch (reject!) {
        _JsonObjectReject.tooLarge =>
          HutatsuPluginSyncResponseReject.tooLarge,
        _JsonObjectReject.duplicateKey =>
          HutatsuPluginSyncResponseReject.duplicateKey,
        _JsonObjectReject.notJsonObject =>
          HutatsuPluginSyncResponseReject.notJsonObject,
      },
    );
  }
  return hutatsuPluginSyncResponseFromMap(map);
}

/// Hasil validasi respons terhadap request + konteks
/// terkini. [isAllowed] hanya true bila gate ulang,
/// kecocokan request persis, dan aturan egress URL
/// semuanya lolos; [gateResult] terisi bila gate
/// ulang yang menolak.
class HutatsuPluginSyncResponseForRequestResult {
  const HutatsuPluginSyncResponseForRequestResult.ok()
      : reject = null,
        gateResult = null;
  const HutatsuPluginSyncResponseForRequestResult.rejected(
    this.reject, {
    this.gateResult,
  });

  final HutatsuPluginSyncResponseReject? reject;
  final HutatsuPluginSyncGateResult? gateResult;
  bool get isAllowed => reject == null;
}

/// Satu-satunya pintu izin menerapkan respons sync
/// (menulis status tracker, mengimpor backup, membuka
/// remoteUrl). Seam WAJIB memanggil ini dengan
/// konteks + manifest + binding TERKINI — validasi
/// sintaksis/parse saja tidak pernah cukup.
///
/// Urutan fail-closed: gate pemanggilan dijalankan
/// ULANG lebih dulu (Kids/incognito/persetujuan bisa
/// berubah sesudah request; manifest yang diganti
/// tertangkap binding), lalu respons wajib sah
/// sintaksis, operasi sama, dan terikat request
/// persis: acceptedRefs push subset item yang dikirim,
/// item pull subset ref yang diminta (plugin tidak
/// bisa mengembalikan library di luar persetujuan),
/// ack export sama persis hash+ukuran blob yang
/// diekspor, blob import hash-nya cocok byte-nya
/// (validasi sintaksis) dan sama pin
/// expectedBackupSha256 bila request mem-pin-nya.
///
/// EGRESS URL dua lapis pola reader: remoteUrl hanya
/// boleh ada bila (1) host-nya PERSIS host entryUrl
/// atau artifactUrl manifest yang disetujui —
/// subdomain/host homepage tidak cukup — dan (2)
/// networkFetch dinyatakan manifest DAN disetujui
/// eksplisit. Plugin tanpa networkFetch tetap boleh
/// menjawab tanpa URL.
HutatsuPluginSyncResponseForRequestResult
    hutatsuPluginSyncValidateResponseForRequest({
  required HutatsuPluginGateContext context,
  required HutatsuPluginManifest manifest,
  required HutatsuPluginConsentBinding? consentBinding,
  required HutatsuPluginSyncRequest request,
  required HutatsuPluginSyncResponse response,
}) {
  HutatsuPluginSyncResponseForRequestResult rejected(
    HutatsuPluginSyncResponseReject reject, {
    HutatsuPluginSyncGateResult? gateResult,
  }) =>
      HutatsuPluginSyncResponseForRequestResult.rejected(
        reject,
        gateResult: gateResult,
      );

  final gateResult = hutatsuPluginSyncGate(
    context: context,
    manifest: manifest,
    operation: request.operation,
    request: request,
    consentBinding: consentBinding,
  );
  if (!gateResult.isAllowed) {
    if (gateResult.decision ==
        HutatsuPluginSyncGateDecision.requestInvalid) {
      return rejected(
        HutatsuPluginSyncResponseReject.invalidRequest,
        gateResult: gateResult,
      );
    }
    return rejected(
      HutatsuPluginSyncResponseReject.gateNotAllowed,
      gateResult: gateResult,
    );
  }
  final responseReject = hutatsuPluginSyncValidateResponse(response);
  if (responseReject != null) return rejected(responseReject);
  if (response.operation != request.operation) {
    return rejected(
      HutatsuPluginSyncResponseReject.operationMismatch,
    );
  }

  final remoteUrl = response.remoteUrl;
  if (remoteUrl != null) {
    if (!manifest.capabilities
            .contains(HutatsuPluginCapability.networkFetch) ||
        !context.approvedCapabilities
            .contains(HutatsuPluginCapability.networkFetch)) {
      return rejected(
        HutatsuPluginSyncResponseReject.networkFetchNotApproved,
      );
    }
    final approvedHosts = <String>{
      Uri.parse(manifest.entryUrl).host,
      Uri.parse(manifest.artifactUrl).host,
    };
    if (!approvedHosts.contains(Uri.parse(remoteUrl).host)) {
      return rejected(
        HutatsuPluginSyncResponseReject.egressHostNotApproved,
      );
    }
  }

  switch (request.operation) {
    case HutatsuPluginSyncOperation.trackerPush:
      final sentKeys =
          request.items.map((item) => item.ref._key).toSet();
      if (response.acceptedRefs.length > request.items.length ||
          response.acceptedRefs.any(
            (ref) => !sentKeys.contains(ref._key),
          )) {
        return rejected(
          HutatsuPluginSyncResponseReject.unrequestedData,
        );
      }
    case HutatsuPluginSyncOperation.trackerPull:
      final askedKeys = request.refs.map((ref) => ref._key).toSet();
      if (response.items.length > request.refs.length ||
          response.items.any(
            (item) => !askedKeys.contains(item.ref._key),
          )) {
        return rejected(
          HutatsuPluginSyncResponseReject.unrequestedData,
        );
      }
    case HutatsuPluginSyncOperation.backupExport:
      if (response.storedSha256 != request.backupSha256 ||
          response.storedByteLength != request.backupByteLength) {
        return rejected(
          HutatsuPluginSyncResponseReject.backupAckMismatch,
        );
      }
    case HutatsuPluginSyncOperation.backupImport:
      final expected = request.expectedBackupSha256;
      if (expected != null && response.backupSha256 != expected) {
        return rejected(
          HutatsuPluginSyncResponseReject.backupAckMismatch,
        );
      }
  }
  return const HutatsuPluginSyncResponseForRequestResult.ok();
}

String hutatsuPluginSyncResponseRejectMessage(
  HutatsuPluginSyncResponseReject reject,
) {
  return switch (reject) {
    HutatsuPluginSyncResponseReject.tooLarge =>
      'Respons plugin sync terlalu besar, ditolak.',
    HutatsuPluginSyncResponseReject.notJsonObject =>
      'Respons plugin sync bukan objek JSON yang sah, ditolak.',
    HutatsuPluginSyncResponseReject.duplicateKey =>
      'Respons plugin sync memuat kunci duplikat, ditolak.',
    HutatsuPluginSyncResponseReject.cyclicOrTooDeep =>
      'Struktur respons plugin sync siklik, terlalu '
          'dalam, atau terlalu besar, ditolak.',
    HutatsuPluginSyncResponseReject.credentialField =>
      'Plugin sync tidak boleh membawa kredensial, ditolak.',
    HutatsuPluginSyncResponseReject.forbiddenDataField =>
      'Plugin sync tidak boleh membawa riwayat, profil, '
          'judul, atau library, ditolak.',
    HutatsuPluginSyncResponseReject.unknownField =>
      'Respons plugin sync memuat field tak dikenal, ditolak.',
    HutatsuPluginSyncResponseReject.missingField =>
      'Respons plugin sync kekurangan field wajib, ditolak.',
    HutatsuPluginSyncResponseReject.badSchemaVersion =>
      'Versi skema respons plugin sync tidak didukung, ditolak.',
    HutatsuPluginSyncResponseReject.badOperation =>
      'Operasi respons plugin sync tidak dikenal, ditolak.',
    HutatsuPluginSyncResponseReject.fieldNotForOperation =>
      'Field respons tidak cocok dengan operasinya, ditolak.',
    HutatsuPluginSyncResponseReject.badItems =>
      'Item tracker respons plugin sync tidak sah, ditolak.',
    HutatsuPluginSyncResponseReject.badAcceptedRefs =>
      'Rujukan diterima respons plugin sync tidak sah, ditolak.',
    HutatsuPluginSyncResponseReject.badBackupFormat =>
      'Format backup wajib blob terenkripsi Hutatsu, ditolak.',
    HutatsuPluginSyncResponseReject.badBackupBlob =>
      'Blob backup respons plugin sync tidak sah, ditolak.',
    HutatsuPluginSyncResponseReject.badBackupHash =>
      'Hash backup respons plugin sync tidak sah, ditolak.',
    HutatsuPluginSyncResponseReject.backupHashMismatch =>
      'Hash backup tidak cocok dengan blob-nya, ditolak.',
    HutatsuPluginSyncResponseReject.badBackupSize =>
      'Ukuran backup respons plugin sync tidak sah, ditolak.',
    HutatsuPluginSyncResponseReject.badRemoteUrl =>
      'URL jauh plugin sync wajib HTTPS absolut yang bersih, '
          'ditolak.',
    HutatsuPluginSyncResponseReject.privateHost =>
      'Domain respons plugin sync menunjuk alamat privat, ditolak.',
    HutatsuPluginSyncResponseReject.blacklistedHost =>
      'Domain respons plugin sync ini diblokir, ditolak.',
    HutatsuPluginSyncResponseReject.invalidRequest =>
      'Permintaan plugin sync tidak sah, respons ditolak.',
    HutatsuPluginSyncResponseReject.operationMismatch =>
      'Operasi respons tidak sama dengan permintaan, ditolak.',
    HutatsuPluginSyncResponseReject.unrequestedData =>
      'Respons plugin sync memuat data yang tidak diminta, '
          'ditolak.',
    HutatsuPluginSyncResponseReject.backupAckMismatch =>
      'Konfirmasi backup tidak cocok dengan permintaan, ditolak.',
    HutatsuPluginSyncResponseReject.gateNotAllowed =>
      'Konteks saat ini tidak mengizinkan plugin sync, '
          'respons ditahan.',
    HutatsuPluginSyncResponseReject.egressHostNotApproved =>
      'Domain URL respons bukan domain sumber plugin yang '
          'disetujui, ditolak.',
    HutatsuPluginSyncResponseReject.networkFetchNotApproved =>
      'Plugin sync belum disetujui mengambil data dari '
          'jaringan, URL respons ditolak.',
  };
}

// ---------------------------------------------------------------------------
// Gate pemanggilan fail-closed
// ---------------------------------------------------------------------------

enum HutatsuPluginSyncGateDecision {
  allowed,
  identityNotLoaded,
  kidsProfile,
  incognito,
  manifestInvalid,
  appVersionTooOld,
  nonHttpsUrl,
  privateHost,
  blacklistedHost,
  nonCanonicalUrl,
  nsfwNeedsAdultToggle,
  capabilityNotDeclared,
  consentBindingMissing,
  consentBindingMismatch,
  sensitiveCapabilityNotApproved,
  requestInvalid,
}

class HutatsuPluginSyncGateResult {
  HutatsuPluginSyncGateResult(
    this.decision, {
    Set<HutatsuPluginCapability> missingCapabilities = const {},
    this.manifestReject,
    this.syncManifestReject,
    this.requestReject,
  }) : missingCapabilities = Set.unmodifiable(missingCapabilities);

  final HutatsuPluginSyncGateDecision decision;

  /// Kemampuan sensitif yang belum disetujui eksplisit,
  /// terisi pada sensitiveCapabilityNotApproved.
  final Set<HutatsuPluginCapability> missingCapabilities;

  /// Rincian kerusakan manifest fondasi, bila ada.
  final HutatsuPluginManifestReject? manifestReject;

  /// Rincian penolakan manifest sync, bila ada.
  final HutatsuPluginSyncManifestReject? syncManifestReject;

  /// Rincian kerusakan request, bila ada.
  final HutatsuPluginSyncRequestReject? requestReject;

  bool get isAllowed =>
      decision == HutatsuPluginSyncGateDecision.allowed;

  String get message => hutatsuPluginSyncGateMessage(decision);
}

/// Gate satu pemanggilan operasi sync, fail-closed
/// berurutan pola reader: identitas belum termuat →
/// Kids → incognito → manifest sync rusak → versi
/// aplikasi terlalu lama → URL manifest
/// non-https/privat → blacklist → URL non-kanonik →
/// NSFW tanpa toggle 18+ → kemampuan operasi tidak
/// dinyatakan → persetujuan tidak terikat manifest
/// persis ini → kemampuan sensitif (termasuk kemampuan
/// operasi, kemampuan sensitif lain yang dinyatakan
/// mis. networkFetch/syncRead/syncWrite/
/// notificationShow, dan ownStorage yang bisa
/// menyimpan data sync melampaui satu operasi) belum
/// disetujui eksplisit satu per satu → request tidak
/// sah/operasi tidak sama. Binding wajib selalu:
/// keempat operasi sync sensitif.
HutatsuPluginSyncGateResult hutatsuPluginSyncGate({
  required HutatsuPluginGateContext context,
  required HutatsuPluginManifest manifest,
  required HutatsuPluginSyncOperation operation,
  required HutatsuPluginSyncRequest request,
  HutatsuPluginConsentBinding? consentBinding,
}) {
  HutatsuPluginSyncGateResult decide(
    HutatsuPluginSyncGateDecision decision,
  ) =>
      HutatsuPluginSyncGateResult(decision);

  if (!context.identityLoaded) {
    return decide(HutatsuPluginSyncGateDecision.identityNotLoaded);
  }
  if (context.isKids) {
    return decide(HutatsuPluginSyncGateDecision.kidsProfile);
  }
  if (context.isIncognito) {
    return decide(HutatsuPluginSyncGateDecision.incognito);
  }
  final manifestCheck = hutatsuPluginValidateSyncManifest(manifest);
  if (!manifestCheck.isOk) {
    return HutatsuPluginSyncGateResult(
      HutatsuPluginSyncGateDecision.manifestInvalid,
      manifestReject: manifestCheck.foundationReject,
      syncManifestReject: manifestCheck.reject,
    );
  }
  if (!hutatsuPluginIsSha256(manifest.sha256)) {
    return HutatsuPluginSyncGateResult(
      HutatsuPluginSyncGateDecision.manifestInvalid,
      manifestReject: HutatsuPluginManifestReject.badSha256,
      syncManifestReject: HutatsuPluginSyncManifestReject.foundation,
    );
  }
  final versionCompare = hutatsuPluginCompareSemver(
    context.currentAppVersion,
    manifest.minAppVersion,
  );
  if (versionCompare == null) {
    return HutatsuPluginSyncGateResult(
      HutatsuPluginSyncGateDecision.manifestInvalid,
      manifestReject: HutatsuPluginManifestReject.badMinAppVersion,
      syncManifestReject: HutatsuPluginSyncManifestReject.foundation,
    );
  }
  if (versionCompare < 0) {
    return decide(HutatsuPluginSyncGateDecision.appVersionTooOld);
  }
  final urls = <(String, HutatsuPluginUrlRole)>[
    (manifest.entryUrl, HutatsuPluginUrlRole.entryOrArtifact),
    (manifest.artifactUrl, HutatsuPluginUrlRole.entryOrArtifact),
    if (manifest.homepageUrl != null)
      (manifest.homepageUrl!, HutatsuPluginUrlRole.homepage),
  ];
  final classes = urls
      .map((url) => hutatsuPluginClassifyUrl(url.$1, role: url.$2))
      .toList();
  for (final urlClass in classes) {
    if (urlClass == HutatsuPluginUrlClass.nonHttpsOrUserinfo) {
      return decide(HutatsuPluginSyncGateDecision.nonHttpsUrl);
    }
    if (urlClass == HutatsuPluginUrlClass.privateOrInvalidHost) {
      return decide(HutatsuPluginSyncGateDecision.privateHost);
    }
  }
  if (classes.contains(HutatsuPluginUrlClass.blacklistedHost)) {
    return decide(HutatsuPluginSyncGateDecision.blacklistedHost);
  }
  for (final url in urls) {
    if (hutatsuPluginCanonicalHttpsUrl(url.$1, role: url.$2) !=
        url.$1) {
      return decide(HutatsuPluginSyncGateDecision.nonCanonicalUrl);
    }
  }
  if (manifest.nsfw && !context.adultToggle18) {
    return decide(HutatsuPluginSyncGateDecision.nsfwNeedsAdultToggle);
  }
  if (!manifest.capabilities.contains(operation.capability)) {
    return decide(
      HutatsuPluginSyncGateDecision.capabilityNotDeclared,
    );
  }
  if (consentBinding == null) {
    return decide(HutatsuPluginSyncGateDecision.consentBindingMissing);
  }
  if (!consentBinding.matches(manifest)) {
    return decide(
      HutatsuPluginSyncGateDecision.consentBindingMismatch,
    );
  }
  // ownStorage ikut wajib disetujui eksplisit walau
  // fondasi tidak menggolongkannya sensitif:
  // penyimpanan sendiri bisa menyimpan status tracker/
  // blob backup melampaui satu operasi yang disetujui.
  final requiredApprovals = <HutatsuPluginCapability>{
    ...manifest.sensitiveCapabilities,
    if (manifest.capabilities
        .contains(HutatsuPluginCapability.ownStorage))
      HutatsuPluginCapability.ownStorage,
  };
  final missing =
      requiredApprovals.difference(context.approvedCapabilities);
  if (missing.isNotEmpty) {
    return HutatsuPluginSyncGateResult(
      HutatsuPluginSyncGateDecision.sensitiveCapabilityNotApproved,
      missingCapabilities: missing,
    );
  }
  if (request.operation != operation) {
    return HutatsuPluginSyncGateResult(
      HutatsuPluginSyncGateDecision.requestInvalid,
      requestReject: HutatsuPluginSyncRequestReject.badOperation,
    );
  }
  final requestReject = hutatsuPluginSyncValidateRequest(request);
  if (requestReject != null) {
    return HutatsuPluginSyncGateResult(
      HutatsuPluginSyncGateDecision.requestInvalid,
      requestReject: requestReject,
    );
  }
  return decide(HutatsuPluginSyncGateDecision.allowed);
}

String hutatsuPluginSyncGateMessage(
  HutatsuPluginSyncGateDecision decision,
) {
  return switch (decision) {
    HutatsuPluginSyncGateDecision.allowed =>
      'Plugin sync boleh dipanggil.',
    HutatsuPluginSyncGateDecision.identityNotLoaded =>
      'Profil belum termuat, plugin sync belum bisa dipanggil.',
    HutatsuPluginSyncGateDecision.kidsProfile =>
      'Plugin sync tidak tersedia untuk profil Anak.',
    HutatsuPluginSyncGateDecision.incognito =>
      'Plugin sync tidak bisa dipanggil dalam mode samaran.',
    HutatsuPluginSyncGateDecision.manifestInvalid =>
      'Manifest plugin sync tidak sah, pemanggilan ditahan.',
    HutatsuPluginSyncGateDecision.appVersionTooOld =>
      'Plugin sync butuh versi aplikasi yang lebih baru, '
          'pemanggilan ditahan.',
    HutatsuPluginSyncGateDecision.nonHttpsUrl =>
      'URL sumber plugin sync wajib HTTPS absolut tanpa '
          'user-info, pemanggilan ditahan.',
    HutatsuPluginSyncGateDecision.privateHost =>
      'Domain plugin sync menunjuk alamat privat, '
          'pemanggilan ditahan.',
    HutatsuPluginSyncGateDecision.blacklistedHost =>
      'Domain plugin sync ini diblokir, pemanggilan ditahan.',
    HutatsuPluginSyncGateDecision.nonCanonicalUrl =>
      'URL sumber plugin sync wajib bentuk kanonik persis, '
          'pemanggilan ditahan.',
    HutatsuPluginSyncGateDecision.nsfwNeedsAdultToggle =>
      'Plugin sync khusus dewasa: aktifkan toggle 18+ pada '
          'profil dewasa dulu.',
    HutatsuPluginSyncGateDecision.capabilityNotDeclared =>
      'Plugin sync tidak menyatakan kemampuan operasi ini, '
          'pemanggilan ditahan.',
    HutatsuPluginSyncGateDecision.consentBindingMissing =>
      'Persetujuan plugin sync belum terikat ke manifest '
          'persis, pemanggilan ditahan.',
    HutatsuPluginSyncGateDecision.consentBindingMismatch =>
      'Persetujuan plugin sync untuk manifest lain, '
          'pemanggilan ditahan.',
    HutatsuPluginSyncGateDecision.sensitiveCapabilityNotApproved =>
      'Kemampuan sensitif plugin sync belum disetujui satu '
          'per satu, pemanggilan ditahan.',
    HutatsuPluginSyncGateDecision.requestInvalid =>
      'Permintaan plugin sync tidak sah, pemanggilan ditahan.',
  };
}
