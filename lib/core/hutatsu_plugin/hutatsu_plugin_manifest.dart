/// Manifest plugin Hutatsu yang ketat, fail-closed.
///
/// Field tak dikenal ditolak (field baru = naikkan
/// schemaVersion dulu), bukan diabaikan. Plugin TANPA
/// kredensial: field credential/token/password/secret/
/// apiKey (termasuk varian dan yang bersarang) ditolak,
/// dan enum kemampuan tertutup tidak punya akses
/// kredensial/token/profil mentah sama sekali.
library;

import 'dart:convert';

import '../hutatsu_ext_a/hutatsu_ext_a_artifact.dart';
import '../hutatsu_ext_a/hutatsu_ext_a_index.dart';
import 'hutatsu_plugin_strict_json.dart';
import 'hutatsu_plugin_url.dart';

enum HutatsuPluginKind {
  extension,
  player,
  reader,
  metadata,
  sync,
  download,
  cast,
  notification,
  profileSecurity,
}

/// Kemampuan (izin per kemampuan) plugin: enum tertutup.
/// Kemampuan sensitif wajib persetujuan eksplisit per
/// kemampuan di gate; tidak ada kemampuan akses
/// kredensial, token, atau profil mentah.
enum HutatsuPluginCapability {
  catalogProvide,
  searchProvide,
  mediaResolve,
  playbackProvide,
  subtitleProvide,
  chapterProvide,
  pageProvide,
  ttsProvide,
  dictionaryProvide,
  readingModeProvide,
  metadataProvide,
  syncRead,
  syncWrite,
  trackerSyncProvide,
  backupProvide,
  networkFetch,
  ownStorage,
  downloadWrite,
  downloadPolicyProvide,
  notificationPolicyProvide,
  notificationShow,
  castProvide,
  lockPolicyProvide,
}

extension HutatsuPluginCapabilityInfo on HutatsuPluginCapability {
  String get wireName => name;

  /// Sensitif: butuh persetujuan eksplisit per kemampuan.
  bool get isSensitive => switch (this) {
        // TTS/kamus/mode baca menerima teks chapter/
        // halaman yang sedang dibaca pengguna: sensitif,
        // wajib persetujuan eksplisit per kemampuan.
        // Preset pencarian memengaruhi query pengguna
        // yang dikirim ke provider (termasuk query
        // dewasa): sensitif, wajib persetujuan
        // eksplisit per kemampuan.
        HutatsuPluginCapability.searchProvide ||
        HutatsuPluginCapability.ttsProvide ||
        HutatsuPluginCapability.dictionaryProvide ||
        HutatsuPluginCapability.readingModeProvide ||
        HutatsuPluginCapability.mediaResolve ||
        HutatsuPluginCapability.syncRead ||
        HutatsuPluginCapability.syncWrite ||
        // Tracker/backup menerima status tontonan/baca
        // per item yang disetujui dan blob backup
        // terenkripsi: sensitif, wajib persetujuan
        // eksplisit per kemampuan. Plugin sync tidak
        // pernah menerima kredensial layanan eksternal.
        HutatsuPluginCapability.trackerSyncProvide ||
        HutatsuPluginCapability.backupProvide ||
        HutatsuPluginCapability.networkFetch ||
        HutatsuPluginCapability.downloadWrite ||
        // Kebijakan unduhan mengatur antrean/budget/
        // konkurensi unduhan pengguna: sensitif, wajib
        // persetujuan eksplisit per kemampuan. Plugin
        // kebijakan tidak menulis unduhan sendiri
        // (downloadWrite bukan untuk kind download);
        // host yang menjalankan unduhan.
        HutatsuPluginCapability.downloadPolicyProvide ||
        // Cast mengirim media + judul (non-dewasa) ke
        // perangkat lain di jaringan: sensitif, wajib
        // persetujuan eksplisit per kemampuan.
        HutatsuPluginCapability.castProvide ||
        // Kebijakan notifikasi mengatur pemicu/jam
        // tenang/frekuensi notifikasi pengguna:
        // sensitif, wajib persetujuan eksplisit per
        // kemampuan. Plugin kebijakan tidak
        // menampilkan notifikasi sendiri
        // (notificationShow bukan untuk kind
        // notification) dan tidak punya network/
        // storage; host yang menampilkan.
        HutatsuPluginCapability.notificationPolicyProvide ||
        // Kebijakan kunci memperketat keamanan profil:
        // sensitif, wajib persetujuan eksplisit per
        // kemampuan. Plugin tidak menerima PIN/token.
        HutatsuPluginCapability.lockPolicyProvide ||
        HutatsuPluginCapability.notificationShow =>
          true,
        _ => false,
      };

  /// Jenis plugin yang boleh meminta kemampuan ini.
  Set<HutatsuPluginKind> get allowedKinds => switch (this) {
        HutatsuPluginCapability.catalogProvide ||
        HutatsuPluginCapability.searchProvide ||
        HutatsuPluginCapability.mediaResolve =>
          const {HutatsuPluginKind.extension},
        HutatsuPluginCapability.playbackProvide =>
          const {HutatsuPluginKind.player},
        HutatsuPluginCapability.subtitleProvide => const {
            HutatsuPluginKind.player,
            HutatsuPluginKind.reader,
          },
        HutatsuPluginCapability.chapterProvide ||
        HutatsuPluginCapability.pageProvide ||
        HutatsuPluginCapability.ttsProvide ||
        HutatsuPluginCapability.dictionaryProvide ||
        HutatsuPluginCapability.readingModeProvide =>
          const {HutatsuPluginKind.reader},
        HutatsuPluginCapability.metadataProvide =>
          const {HutatsuPluginKind.metadata},
        HutatsuPluginCapability.castProvide =>
          const {HutatsuPluginKind.cast},
        HutatsuPluginCapability.lockPolicyProvide =>
          const {HutatsuPluginKind.profileSecurity},
        HutatsuPluginCapability.syncRead ||
        HutatsuPluginCapability.syncWrite ||
        HutatsuPluginCapability.trackerSyncProvide ||
        HutatsuPluginCapability.backupProvide =>
          const {HutatsuPluginKind.sync},
        HutatsuPluginCapability.downloadWrite => const {
            HutatsuPluginKind.extension,
            HutatsuPluginKind.player,
            HutatsuPluginKind.reader,
          },
        HutatsuPluginCapability.downloadPolicyProvide =>
          const {HutatsuPluginKind.download},
        HutatsuPluginCapability.notificationPolicyProvide =>
          const {HutatsuPluginKind.notification},
        // Kind notification sengaja dikecualikan dari
        // kemampuan umum: kebijakan deklaratifnya
        // tanpa network, tanpa storage, dan tanpa
        // menampilkan notifikasi sendiri.
        HutatsuPluginCapability.networkFetch ||
        HutatsuPluginCapability.ownStorage ||
        HutatsuPluginCapability.notificationShow => const {
            HutatsuPluginKind.extension,
            HutatsuPluginKind.player,
            HutatsuPluginKind.reader,
            HutatsuPluginKind.metadata,
            HutatsuPluginKind.sync,
            HutatsuPluginKind.download,
          },
      };

  String get labelId => switch (this) {
        HutatsuPluginCapability.catalogProvide => 'Menyediakan katalog',
        HutatsuPluginCapability.searchProvide => 'Menyediakan pencarian',
        HutatsuPluginCapability.mediaResolve =>
          'Menguraikan URL media',
        HutatsuPluginCapability.playbackProvide =>
          'Menyediakan pemutaran',
        HutatsuPluginCapability.subtitleProvide =>
          'Menyediakan subtitle',
        HutatsuPluginCapability.chapterProvide =>
          'Menyediakan bab',
        HutatsuPluginCapability.pageProvide => 'Menyediakan halaman',
        HutatsuPluginCapability.ttsProvide =>
          'Membaca keras teks yang disetujui (TTS)',
        HutatsuPluginCapability.dictionaryProvide =>
          'Mencari arti kata yang disetujui di kamus',
        HutatsuPluginCapability.readingModeProvide =>
          'Mengolah teks yang disetujui untuk mode baca',
        HutatsuPluginCapability.metadataProvide =>
          'Menyediakan metadata',
        HutatsuPluginCapability.syncRead => 'Membaca data sinkronisasi',
        HutatsuPluginCapability.syncWrite =>
          'Menulis data sinkronisasi',
        HutatsuPluginCapability.trackerSyncProvide =>
          'Sinkronisasi status tontonan/baca ke tracker '
          'yang disetujui',
        HutatsuPluginCapability.backupProvide =>
          'Ekspor/impor backup terenkripsi yang disetujui',
        HutatsuPluginCapability.networkFetch =>
          'Mengambil data dari jaringan',
        HutatsuPluginCapability.ownStorage =>
          'Penyimpanan khusus plugin ini',
        HutatsuPluginCapability.downloadWrite =>
          'Menulis unduhan',
        HutatsuPluginCapability.downloadPolicyProvide =>
          'Mengatur kebijakan antrean dan budget unduhan',
        HutatsuPluginCapability.notificationPolicyProvide =>
          'Mengatur kebijakan notifikasi rilis episode/bab',
        HutatsuPluginCapability.notificationShow =>
          'Menampilkan notifikasi',
        HutatsuPluginCapability.castProvide =>
          'Mengirim media ke target cast yang disetujui',
        HutatsuPluginCapability.lockPolicyProvide =>
          'Memperketat kebijakan kunci profil yang disetujui',
      };
}

HutatsuPluginCapability? hutatsuPluginCapabilityFromWire(String wire) {
  for (final capability in HutatsuPluginCapability.values) {
    if (capability.wireName == wire) return capability;
  }
  return null;
}

HutatsuPluginKind? hutatsuPluginKindFromWire(String wire) {
  for (final kind in HutatsuPluginKind.values) {
    if (kind.name == wire) return kind;
  }
  return null;
}

class HutatsuPluginManifest {
  HutatsuPluginManifest({
    required this.schemaVersion,
    required this.id,
    required this.name,
    required this.version,
    required this.kind,
    required List<HutatsuPluginCapability> capabilities,
    required this.entryUrl,
    required this.artifactUrl,
    required this.sha256,
    required this.entrySha256,
    required this.nsfw,
    required this.minAppVersion,
    this.author,
    this.homepageUrl,
  }) : capabilities = List.unmodifiable(capabilities);

  final int schemaVersion;
  final String id;
  final String name;
  final String version;
  final HutatsuPluginKind kind;
  final List<HutatsuPluginCapability> capabilities;

  /// URL entry plugin: HTTPS absolut bersih tanpa user-info
  /// dan tanpa query. Isi entry terikat [entrySha256] di
  /// manifest yang sama (bukan pin TOFU saat install):
  /// seam install DAN load wajib memverifikasi hash byte
  /// entry terhadap nilai ini sebelum apa pun dijalankan.
  final String entryUrl;


  /// URL artefak plugin: HTTPS absolut bersih tanpa user-info.
  final String artifactUrl;

  /// SHA-256 artefak (64 hex huruf kecil), wajib.
  final String sha256;

  /// SHA-256 byte entry deklaratif (64 hex huruf kecil),
  /// wajib. Menutup asimetri TOFU lama: entry tidak lagi
  /// di-pin apa adanya saat install, melainkan terikat
  /// hash + identitas manifest sejak awal dan ikut
  /// ikatan persetujuan pengguna.
  final String entrySha256;

  /// Wajib eksplisit di manifest; ketiadaan ditolak parser,
  /// tidak dianggap false.
  final bool nsfw;
  final String minAppVersion;
  final String? author;
  final String? homepageUrl;

  Set<HutatsuPluginCapability> get sensitiveCapabilities =>
      capabilities.where((c) => c.isSensitive).toSet();
}

enum HutatsuPluginManifestReject {
  tooLarge,
  notJsonObject,
  duplicateKey,
  credentialField,
  unknownField,
  missingField,
  badSchemaVersion,
  badId,
  badName,
  badVersion,
  badKind,
  badCapabilities,
  emptyCapabilities,
  tooManyCapabilities,
  duplicateCapability,
  unknownCapability,
  credentialCapability,
  capabilityKindMismatch,
  badEntryUrl,
  badArtifactUrl,
  badHomepageUrl,
  blacklistedHost,
  privateHost,
  badSha256,
  badEntrySha256,
  badNsfw,
  badMinAppVersion,
  badAuthor,
}

class HutatsuPluginManifestResult {
  const HutatsuPluginManifestResult.ok(this.manifest) : reject = null;
  const HutatsuPluginManifestResult.rejected(this.reject)
      : manifest = null;

  final HutatsuPluginManifest? manifest;
  final HutatsuPluginManifestReject? reject;
  bool get isOk => manifest != null;
}

const int hutatsuPluginManifestMaxBytes = 64 * 1024;
const int hutatsuPluginManifestSchemaVersion = 1;

/// Schema manifest yang diterima parser: v1 (index lama) dan
/// v2 (index resmi baru, entrySha256 terpin). Keduanya wajib
/// entrySha256; versi lain ditolak fail-closed.
const Set<int> hutatsuPluginManifestSchemaVersions = {1, 2};
const int hutatsuPluginMaxCapabilities = 23;
const int hutatsuPluginMaxNameLength = 80;
const int hutatsuPluginMaxAuthorLength = 80;
const int hutatsuPluginMaxIdLength = 64;
const int hutatsuPluginMaxVersionLength = 64;

const Set<String> _manifestFields = {
  'schemaVersion',
  'id',
  'name',
  'version',
  'kind',
  'capabilities',
  'entry',
  'artifact',
  'sha256',
  'entrySha256',
  'nsfw',
  'minAppVersion',
  'author',
  'homepage',
};

const Set<String> _requiredFields = {
  'schemaVersion',
  'id',
  'name',
  'version',
  'kind',
  'capabilities',
  'entry',
  'artifact',
  'sha256',
  'entrySha256',
  'nsfw',
  'minAppVersion',
};

final RegExp _idPattern =
    RegExp(r'^[a-z][a-z0-9]*([._-][a-z0-9]+)*$');

/// Id plugin: huruf kecil, diawali huruf, pemisah tunggal
/// `.`/`_`/`-`, panjang 3..64. Namespace resmi terlarang
/// untuk plugin pihak ketiga: segmen `official` di posisi
/// mana pun (termasuk `official`, `official.*`, dan
/// `hutatsu.official.*`), segmen yang mengandung
/// substring menyatu `hutatsuofficial`/
/// `officialhutatsu` di posisi mana pun (termasuk
/// berawalan/berakhiran lain), dan namespace
/// `hutatsu.*` (termasuk `hutatsu`
/// sendiri dan varian pemisah `hutatsu_*`/`hutatsu-*`)
/// ditolak supaya tidak bisa menyamar sebagai plugin
/// resmi Hutatsu. Segmen pertama yang hanya mirip
/// (`hutatsux.*`) tetap sah.
bool hutatsuPluginIsValidId(String id) {
  if (id.length < 3 ||
      id.length > hutatsuPluginMaxIdLength ||
      !_idPattern.hasMatch(id)) {
    return false;
  }
  final segments = id.split(RegExp(r'[._-]'));
  if (segments.first == 'hutatsu') return false;
  return !segments.contains('official') &&
      !segments.any(
        (segment) =>
            segment.contains('hutatsuofficial') ||
            segment.contains('officialhutatsu'),
      );
}

/// Klaim resmi pada teks tampil: gabungan kata `hutatsu`
/// dan `official` (urutan mana pun, termasuk menyatu
/// `HutatsuOfficial`) ditolak untuk nama/author plugin
/// pihak ketiga. `Hutatsu Player`, `Official Player`,
/// dan `Unofficial Hutatsu Fan` tetap sah.
bool hutatsuPluginClaimsHutatsuOfficial(String value) {
  final tokens = value
      .toLowerCase()
      .split(RegExp(r'[^a-z0-9]+'))
      .where((token) => token.isNotEmpty)
      .toSet();
  if (tokens.contains('hutatsu') && tokens.contains('official')) {
    return true;
  }
  // Bentuk menyatu tanpa pemisah; `unofficial` dibuang
  // dulu supaya tidak terbaca sebagai klaim resmi.
  final compact = value
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]'), '')
      .replaceAll('unofficial', '');
  return compact.contains('hutatsuofficial') ||
      compact.contains('officialhutatsu');
}

/// Teks tampil (nama/author): tanpa kontrol, tanpa
/// karakter bidi/zero-width/invisible yang bisa
/// menyamarkan nama (ZWSP/ZWNJ/ZWJ, mark arah,
/// embedding/override bidi, isolate bidi, word joiner,
/// BOM, soft hyphen, ALM, combining grapheme joiner
/// U+034F, Hangul filler U+115F/U+1160/U+3164, Braille
/// blank U+2800, halfwidth Hangul filler U+FFA0,
/// Mongolian variation selector U+180B..U+180D,
/// format usang U+206A..U+206F, jangkar anotasi
/// interlinear U+FFF9..U+FFFB),
/// tanpa pemisah baris/paragraf U+2028/U+2029, karakter
/// tag (U+E0001, U+E0020..U+E007F), variation selector
/// (U+FE00..U+FE0F, U+E0100..U+E01EF), dan surrogate
/// tunggal tak berpasangan. Pasangan surrogate sah
/// (emoji) terbaca sebagai satu rune di atas U+FFFF dan
/// tetap boleh. Klaim `Hutatsu Official` juga ditolak.
bool hutatsuPluginIsValidText(String value, int maxLength) {
  if (value.isEmpty || value.length > maxLength) return false;
  if (value.trim() != value) return false;
  if (hutatsuPluginClaimsHutatsuOfficial(value)) return false;
  for (final rune in value.runes) {
    if (rune < 0x20 || (rune >= 0x7f && rune <= 0x9f)) {
      return false;
    }
    if (rune == 0x00ad ||
        rune == 0x034f ||
        rune == 0x061c ||
        rune == 0x115f ||
        rune == 0x1160 ||
        (rune >= 0x180b && rune <= 0x180d) ||
        rune == 0x180e ||
        rune == 0x2800 ||
        rune == 0x3164 ||
        rune == 0xffa0 ||
        (rune >= 0x200b && rune <= 0x200f) ||
        rune == 0x2028 ||
        rune == 0x2029 ||
        (rune >= 0x202a && rune <= 0x202e) ||
        (rune >= 0x2060 && rune <= 0x2064) ||
        (rune >= 0x2066 && rune <= 0x2069) ||
        (rune >= 0x206a && rune <= 0x206f) ||
        (rune >= 0xfff9 && rune <= 0xfffb) ||
        rune == 0xfeff ||
        (rune >= 0xfe00 && rune <= 0xfe0f) ||
        rune == 0xe0001 ||
        (rune >= 0xe0020 && rune <= 0xe007f) ||
        (rune >= 0xe0100 && rune <= 0xe01ef) ||
        // Surrogate tunggal: pasangan sah sudah menjadi
        // satu rune di atas U+FFFF, jadi rune yang masih
        // di rentang ini pasti tak berpasangan.
        (rune >= 0xd800 && rune <= 0xdfff)) {
      return false;
    }
  }
  return true;
}

/// Semver ketat yang sama dengan index hutatsu_ext_a,
/// ditambah batas panjang.
bool hutatsuPluginIsSemver(String version) =>
    version.length <= hutatsuPluginMaxVersionLength &&
    hutatsuExtAIsSemver(version);

bool _allDigits(String value) =>
    value.isNotEmpty &&
    value.codeUnits.every((unit) => unit >= 0x30 && unit <= 0x39);

/// Perbandingan semver: negatif bila [a] < [b], 0 bila
/// setara (build metadata diabaikan), positif bila [a] > [b].
/// Null bila salah satu bukan semver sah.
int? hutatsuPluginCompareSemver(String a, String b) {
  if (!hutatsuPluginIsSemver(a) || !hutatsuPluginIsSemver(b)) {
    return null;
  }
  // BigInt, bukan int: komponen core/prerelease numerik
  // raksasa adalah semver sah (batas panjang 64) dan
  // tidak boleh meng-crash gate lewat int.parse overflow.
  List<Object> parse(String version) {
    final noBuild = version.split('+').first;
    final dash = noBuild.indexOf('-');
    final core = dash < 0 ? noBuild : noBuild.substring(0, dash);
    final pre = dash < 0 ? '' : noBuild.substring(dash + 1);
    return [
      core.split('.').map(BigInt.parse).toList(),
      pre.isEmpty ? const <String>[] : pre.split('.'),
    ];
  }

  final pa = parse(a);
  final pb = parse(b);
  final coreA = pa[0] as List<BigInt>;
  final coreB = pb[0] as List<BigInt>;
  for (var i = 0; i < 3; i++) {
    if (coreA[i] != coreB[i]) return coreA[i].compareTo(coreB[i]);
  }
  final preA = pa[1] as List<String>;
  final preB = pb[1] as List<String>;
  if (preA.isEmpty && preB.isEmpty) return 0;
  if (preA.isEmpty) return 1;
  if (preB.isEmpty) return -1;
  final length = preA.length > preB.length ? preA.length : preB.length;
  for (var i = 0; i < length; i++) {
    if (i >= preA.length) return -1;
    if (i >= preB.length) return 1;
    final x = preA[i];
    final y = preB[i];
    if (x == y) continue;
    final xNumeric = _allDigits(x);
    final yNumeric = _allDigits(y);
    if (xNumeric && yNumeric) {
      return BigInt.parse(x).compareTo(BigInt.parse(y));
    }
    if (xNumeric) return -1;
    if (yNumeric) return 1;
    return x.compareTo(y);
  }
  return 0;
}

HutatsuPluginManifestReject? _urlReject(
  HutatsuPluginUrlClass urlClass,
  HutatsuPluginManifestReject badUrl,
) {
  return switch (urlClass) {
    HutatsuPluginUrlClass.ok => null,
    HutatsuPluginUrlClass.nonHttpsOrUserinfo => badUrl,
    HutatsuPluginUrlClass.privateOrInvalidHost =>
      HutatsuPluginManifestReject.privateHost,
    HutatsuPluginUrlClass.blacklistedHost =>
      HutatsuPluginManifestReject.blacklistedHost,
  };
}

/// Validasi manifest dari map JSON terdekode (dipakai
/// parser manifest mentah dan parser index). URL hasil
/// disimpan dalam bentuk kanonik.
HutatsuPluginManifestResult hutatsuPluginManifestFromMap(
  Map<String, dynamic> map,
) {
  HutatsuPluginManifestResult rejected(
    HutatsuPluginManifestReject reject,
  ) =>
      HutatsuPluginManifestResult.rejected(reject);

  if (hutatsuPluginHasCredentialField(map)) {
    return rejected(HutatsuPluginManifestReject.credentialField);
  }
  for (final key in map.keys) {
    if (!_manifestFields.contains(key)) {
      return rejected(HutatsuPluginManifestReject.unknownField);
    }
  }
  for (final key in _requiredFields) {
    if (!map.containsKey(key)) {
      return rejected(HutatsuPluginManifestReject.missingField);
    }
  }
  final schemaVersion = map['schemaVersion'];
  if (schemaVersion is! int ||
      !hutatsuPluginManifestSchemaVersions.contains(schemaVersion)) {
    return rejected(HutatsuPluginManifestReject.badSchemaVersion);
  }
  final id = map['id'];
  if (id is! String || !hutatsuPluginIsValidId(id)) {
    return rejected(HutatsuPluginManifestReject.badId);
  }
  final name = map['name'];
  if (name is! String ||
      !hutatsuPluginIsValidText(name, hutatsuPluginMaxNameLength)) {
    return rejected(HutatsuPluginManifestReject.badName);
  }
  final version = map['version'];
  if (version is! String || !hutatsuPluginIsSemver(version)) {
    return rejected(HutatsuPluginManifestReject.badVersion);
  }
  final kindRaw = map['kind'];
  final kind = kindRaw is String ? hutatsuPluginKindFromWire(kindRaw) : null;
  if (kind == null) {
    return rejected(HutatsuPluginManifestReject.badKind);
  }
  final capabilitiesRaw = map['capabilities'];
  if (capabilitiesRaw is! List) {
    return rejected(HutatsuPluginManifestReject.badCapabilities);
  }
  if (capabilitiesRaw.isEmpty) {
    return rejected(HutatsuPluginManifestReject.emptyCapabilities);
  }
  if (capabilitiesRaw.length > hutatsuPluginMaxCapabilities) {
    return rejected(HutatsuPluginManifestReject.tooManyCapabilities);
  }
  final capabilities = <HutatsuPluginCapability>[];
  final seenCapabilities = <HutatsuPluginCapability>{};
  for (final rawCapability in capabilitiesRaw) {
    if (rawCapability is! String) {
      return rejected(HutatsuPluginManifestReject.badCapabilities);
    }
    if (hutatsuPluginIsCredentialName(rawCapability) ||
        rawCapability.toLowerCase().contains('profile')) {
      return rejected(HutatsuPluginManifestReject.credentialCapability);
    }
    final capability = hutatsuPluginCapabilityFromWire(rawCapability);
    if (capability == null) {
      return rejected(HutatsuPluginManifestReject.unknownCapability);
    }
    if (!seenCapabilities.add(capability)) {
      return rejected(HutatsuPluginManifestReject.duplicateCapability);
    }
    if (!capability.allowedKinds.contains(kind)) {
      return rejected(
        HutatsuPluginManifestReject.capabilityKindMismatch,
      );
    }
    capabilities.add(capability);
  }
  final entry = map['entry'];
  if (entry is! String) {
    return rejected(HutatsuPluginManifestReject.badEntryUrl);
  }
  final entryReject = _urlReject(
    hutatsuPluginClassifyUrl(entry),
    HutatsuPluginManifestReject.badEntryUrl,
  );
  if (entryReject != null) return rejected(entryReject);
  final artifact = map['artifact'];
  if (artifact is! String) {
    return rejected(HutatsuPluginManifestReject.badArtifactUrl);
  }
  final artifactReject = _urlReject(
    hutatsuPluginClassifyUrl(artifact),
    HutatsuPluginManifestReject.badArtifactUrl,
  );
  if (artifactReject != null) return rejected(artifactReject);
  final sha = map['sha256'];
  if (sha is! String || !hutatsuExtAIsSha256(sha)) {
    return rejected(HutatsuPluginManifestReject.badSha256);
  }
  final entrySha = map['entrySha256'];
  if (entrySha is! String || !hutatsuExtAIsSha256(entrySha)) {
    return rejected(HutatsuPluginManifestReject.badEntrySha256);
  }
  final nsfw = map['nsfw'];
  if (nsfw is! bool) {
    return rejected(HutatsuPluginManifestReject.badNsfw);
  }
  final minAppVersion = map['minAppVersion'];
  if (minAppVersion is! String ||
      !hutatsuPluginIsSemver(minAppVersion)) {
    return rejected(HutatsuPluginManifestReject.badMinAppVersion);
  }
  String? author;
  if (map.containsKey('author')) {
    final authorRaw = map['author'];
    if (authorRaw is! String ||
        !hutatsuPluginIsValidText(
          authorRaw,
          hutatsuPluginMaxAuthorLength,
        )) {
      return rejected(HutatsuPluginManifestReject.badAuthor);
    }
    author = authorRaw;
  }
  String? homepage;
  if (map.containsKey('homepage')) {
    final homepageRaw = map['homepage'];
    if (homepageRaw is! String) {
      return rejected(HutatsuPluginManifestReject.badHomepageUrl);
    }
    final homepageReject = _urlReject(
      hutatsuPluginClassifyUrl(
        homepageRaw,
        role: HutatsuPluginUrlRole.homepage,
      ),
      HutatsuPluginManifestReject.badHomepageUrl,
    );
    if (homepageReject != null) return rejected(homepageReject);
    homepage = hutatsuPluginCanonicalHttpsUrl(
      homepageRaw,
      role: HutatsuPluginUrlRole.homepage,
    );
  }
  return HutatsuPluginManifestResult.ok(
    HutatsuPluginManifest(
      schemaVersion: schemaVersion,
      id: id,
      name: name,
      version: version,
      kind: kind,
      capabilities: List.unmodifiable(capabilities),
      entryUrl: hutatsuPluginCanonicalHttpsUrl(entry)!,
      artifactUrl: hutatsuPluginCanonicalHttpsUrl(artifact)!,
      sha256: sha,
      entrySha256: entrySha,
      nsfw: nsfw,
      minAppVersion: minAppVersion,
      author: author,
      homepageUrl: homepage,
    ),
  );
}

/// Parser manifest mentah (sideload/manual): batas ukuran,
/// kunci duplikat dari teks mentah, lalu validasi ketat.
HutatsuPluginManifestResult hutatsuPluginParseManifest(String raw) {
  if (raw.length > hutatsuPluginManifestMaxBytes ||
      utf8.encode(raw).length > hutatsuPluginManifestMaxBytes) {
    return const HutatsuPluginManifestResult.rejected(
      HutatsuPluginManifestReject.tooLarge,
    );
  }
  final keyScan = hutatsuPluginScanJsonKeys(raw);
  if (keyScan == HutatsuPluginJsonKeyScan.duplicate) {
    return const HutatsuPluginManifestResult.rejected(
      HutatsuPluginManifestReject.duplicateKey,
    );
  }
  if (keyScan == HutatsuPluginJsonKeyScan.malformed) {
    return const HutatsuPluginManifestResult.rejected(
      HutatsuPluginManifestReject.notJsonObject,
    );
  }
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return const HutatsuPluginManifestResult.rejected(
      HutatsuPluginManifestReject.notJsonObject,
    );
  }
  if (decoded is! Map<String, dynamic>) {
    return const HutatsuPluginManifestResult.rejected(
      HutatsuPluginManifestReject.notJsonObject,
    );
  }
  return hutatsuPluginManifestFromMap(decoded);
}

/// Validasi struktural manifest yang dibangun manual
/// (melewati parser), tanpa URL/hash: gate memeriksa URL
/// dan hash pada tahapnya sendiri sesuai urutan
/// fail-closed. Null berarti lolos.
HutatsuPluginManifestReject? hutatsuPluginValidateManifestStructure(
  HutatsuPluginManifest manifest,
) {
  if (!hutatsuPluginManifestSchemaVersions
      .contains(manifest.schemaVersion)) {
    return HutatsuPluginManifestReject.badSchemaVersion;
  }
  if (!hutatsuPluginIsValidId(manifest.id)) {
    return HutatsuPluginManifestReject.badId;
  }
  if (!hutatsuPluginIsValidText(
    manifest.name,
    hutatsuPluginMaxNameLength,
  )) {
    return HutatsuPluginManifestReject.badName;
  }
  if (!hutatsuPluginIsSemver(manifest.version)) {
    return HutatsuPluginManifestReject.badVersion;
  }
  if (manifest.capabilities.isEmpty) {
    return HutatsuPluginManifestReject.emptyCapabilities;
  }
  if (manifest.capabilities.length > hutatsuPluginMaxCapabilities) {
    return HutatsuPluginManifestReject.tooManyCapabilities;
  }
  final seen = <HutatsuPluginCapability>{};
  for (final capability in manifest.capabilities) {
    if (!seen.add(capability)) {
      return HutatsuPluginManifestReject.duplicateCapability;
    }
    if (!capability.allowedKinds.contains(manifest.kind)) {
      return HutatsuPluginManifestReject.capabilityKindMismatch;
    }
  }
  if (!hutatsuPluginIsSemver(manifest.minAppVersion)) {
    return HutatsuPluginManifestReject.badMinAppVersion;
  }
  // entrySha256 rusak diputuskan gate sebagai entryHashMalformed spesifik.
  final entrySha = manifest.entrySha256;
  if (!hutatsuExtAIsSha256(entrySha)) {
    return HutatsuPluginManifestReject.badEntrySha256;
  }
  final author = manifest.author;
  if (author != null &&
      !hutatsuPluginIsValidText(
        author,
        hutatsuPluginMaxAuthorLength,
      )) {
    return HutatsuPluginManifestReject.badAuthor;
  }
  return null;
}

String hutatsuPluginManifestRejectMessage(
  HutatsuPluginManifestReject reject,
) {
  return switch (reject) {
    HutatsuPluginManifestReject.tooLarge =>
      'Manifest plugin terlalu besar, ditolak.',
    HutatsuPluginManifestReject.notJsonObject =>
      'Manifest plugin bukan objek JSON yang sah, ditolak.',
    HutatsuPluginManifestReject.duplicateKey =>
      'Manifest plugin memuat kunci duplikat, ditolak.',
    HutatsuPluginManifestReject.credentialField =>
      'Plugin tidak boleh membawa field kredensial, ditolak.',
    HutatsuPluginManifestReject.unknownField =>
      'Manifest plugin memuat field tak dikenal, ditolak.',
    HutatsuPluginManifestReject.missingField =>
      'Manifest plugin kekurangan field wajib, ditolak.',
    HutatsuPluginManifestReject.badSchemaVersion =>
      'Versi skema manifest plugin tidak didukung, ditolak.',
    HutatsuPluginManifestReject.badId =>
      'Id plugin tidak sah, ditolak.',
    HutatsuPluginManifestReject.badName =>
      'Nama plugin tidak sah, ditolak.',
    HutatsuPluginManifestReject.badVersion =>
      'Versi plugin bukan semver yang sah, ditolak.',
    HutatsuPluginManifestReject.badKind =>
      'Jenis plugin tidak dikenal, ditolak.',
    HutatsuPluginManifestReject.badCapabilities =>
      'Daftar kemampuan plugin tidak sah, ditolak.',
    HutatsuPluginManifestReject.emptyCapabilities =>
      'Plugin wajib menyatakan minimal satu kemampuan, ditolak.',
    HutatsuPluginManifestReject.tooManyCapabilities =>
      'Kemampuan plugin terlalu banyak, ditolak.',
    HutatsuPluginManifestReject.duplicateCapability =>
      'Kemampuan plugin duplikat, ditolak.',
    HutatsuPluginManifestReject.unknownCapability =>
      'Kemampuan plugin tidak dikenal, ditolak.',
    HutatsuPluginManifestReject.credentialCapability =>
      'Plugin tidak boleh mengakses kredensial atau profil, ditolak.',
    HutatsuPluginManifestReject.capabilityKindMismatch =>
      'Kemampuan plugin tidak cocok dengan jenisnya, ditolak.',
    HutatsuPluginManifestReject.badEntryUrl =>
      'URL entry plugin wajib HTTPS absolut yang bersih, ditolak.',
    HutatsuPluginManifestReject.badArtifactUrl =>
      'URL artefak plugin wajib HTTPS absolut yang bersih, ditolak.',
    HutatsuPluginManifestReject.badHomepageUrl =>
      'URL homepage plugin wajib HTTPS absolut yang bersih, ditolak.',
    HutatsuPluginManifestReject.blacklistedHost =>
      'Domain plugin ini diblokir, ditolak.',
    HutatsuPluginManifestReject.privateHost =>
      'Domain plugin menunjuk alamat privat, ditolak.',
    HutatsuPluginManifestReject.badSha256 =>
      'Hash SHA-256 plugin rusak, ditolak.',
    HutatsuPluginManifestReject.badEntrySha256 =>
      'Hash SHA-256 entry plugin rusak atau belum '
          'terikat di manifest, ditolak.',
    HutatsuPluginManifestReject.badNsfw =>
      'Flag NSFW plugin wajib bool eksplisit, ditolak.',
    HutatsuPluginManifestReject.badMinAppVersion =>
      'Versi minimum aplikasi bukan semver yang sah, ditolak.',
    HutatsuPluginManifestReject.badAuthor =>
      'Nama penulis plugin tidak sah, ditolak.',
  };
}
