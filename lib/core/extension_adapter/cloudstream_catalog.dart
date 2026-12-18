/// Adapter katalog ekosistem CloudStream (Ekstensi Terkelola
/// tahap 5.2, katalog saja).
///
/// Jalur lama (`RepoManager.kt` native + `CsPluginMeta.fromMap`)
/// sengaja longgar demi kompatibilitas permukaan lama: field
/// dibaca `optString`/`optInt` dengan fallback diam-diam, tanpa
/// cap ukuran/jumlah, kunci JSON duplikat diterima, field tak
/// dikenal diabaikan, `status: 0` (kill-switch plugin mati)
/// tetap tampil/terinstal, dan host blacklist owner tidak
/// dicek pada isi katalog (repo/plugin list/.cs3/ikon). Lapisan
/// ini adalah gerbang deklaratif ketat di atas bentuk kawat
/// yang sama untuk jalur Ekstensi Terkelola:
///
/// * `repo.json` manifest (`name`/`description`/
///   `manifestVersion`/`pluginLists`/`iconUrl`) dan
///   `plugins.json` (array entri `.cs3`) diparse terpisah dari
///   byte yang diberikan pemanggil — nol network di sini;
/// * schema tertutup per bentuk/entri, cap byte/entri/string,
///   kunci JSON duplikat (termasuk escape) ditolak dari teks
///   mentah, UTF-8 ketat;
/// * identitas `internalName` unik (termasuk varian kapital)
///   dan URL `.cs3` unik — duplikat menolak SELURUH katalog,
///   identitas ambigu tidak boleh dipilih diam-diam;
/// * NSFW fail-closed: satu-satunya sinyal katalog adalah
///   `tvTypes`. Hanya daftar tipe eksplisit non-kosong tanpa
///   `NSFW` yang bersih; hilang/kosong/`NSFW`/tipe tak dikenal
///   tidak pernah tampil tanpa toggle 18+. Ketiadaan flag
///   bukan klaim bersih — entri tetap label belum
///   terverifikasi;
/// * `fileHash`/`jarHash`/`sha256`/`hash`/`checksum` dan
///   `signingKey`/`signer` bila dinyatakan wajib fingerprint
///   sah dan alias ganda wajib sepakat, tidak pernah turun
///   jadi "absen";
/// * URL repo/plugin list/.cs3/jar/ikon wajib HTTPS kanonik
///   publik dan bukan host blacklist owner (animeindo.cloud,
///   myanimeku.com, termasuk subdomain/varian kanoniknya);
/// * `status: 0` dihormati sebagai kill-switch: entri tidak
///   tampil dan tidak bisa direncanakan pasang;
/// * entri rusak dibuang + dihitung jujur (`droppedCount`),
///   bukan menggagalkan ribuan entri sah dan bukan tampil.
///
/// Yang TIDAK dilakukan lapisan ini: mengunduh `.cs3`,
/// memasang, atau menjalankan kode ekstensi apa pun. Katalog
/// juga tidak bisa membuktikan isi `.cs3` mendaftarkan
/// `MainAPI`/`ExtractorApi` apa — kapabilitas itu hanya
/// terbukti sesudah gerbang DEX host memeriksa paket tanpa
/// mengeksekusinya, jadi rencana pasang menyatakan
/// `capabilityDeclared=false` dan `executionAllowed=false`.
/// Rencana komunitas hanya rencana immutable untuk install
/// manager host: tidak otomatis, label belum terverifikasi.
library;

import 'dart:convert';
import '../dexgate/dex_trust.dart' show IntegrityField, isSafeDexIdentityPart;
import '../hutatsu_ext_a/hutatsu_ext_a_catalog.dart'
    show hutatsuExtAIsBlacklistedHost;
import '../hutatsu_ext_a/hutatsu_ext_a_url.dart'
    show hutatsuExtACanonicalHttpsUrl;
import '../hutatsu_plugin/hutatsu_plugin_strict_json.dart'
    show HutatsuPluginJsonKeyScan, hutatsuPluginScanJsonKeys;

enum CloudStreamCatalogReject {
  tooLarge,
  invalidUtf8,
  duplicateKey,
  malformedJson,
  repoUrlInvalid,
  repoBlacklisted,
  schema,
  tooManyEntries,
  duplicateIdentity,
}

enum CloudStreamGateBlock {
  identityNotLoaded,
  kidsProfile,
  incognito,
  nsfwNeedsAdultToggle,
  notUserSelected,
  unverifiedNotAcknowledged,
  entryNotFound,
  pluginDown,
}

const int cloudStreamMaxIndexBytes = 16 * 1024 * 1024;
const int cloudStreamMaxEntries = 5000;
const int cloudStreamMaxPluginLists = 32;
const int cloudStreamMaxFileSizeBytes = 512 * 1024 * 1024;

/// Manifest `repo.json` terverifikasi bentuknya. Daftar URL
/// plugin list hanya alamat rencana fetch host; lapisan ini
/// tidak mengambilnya.
class CloudStreamRepoManifest {
  CloudStreamRepoManifest({
    required this.repoUrl,
    required this.name,
    required this.description,
    required this.manifestVersion,
    required List<String> pluginListUrls,
    required this.iconUrl,
  }) : pluginListUrls = List.unmodifiable(pluginListUrls);

  /// URL repo.json HTTPS kanonik, publik, bukan blacklist.
  final String repoUrl;
  final String name;
  final String? description;
  final int? manifestVersion;

  /// URL plugins.json HTTPS kanonik, publik, bukan blacklist,
  /// unik, 1..32 buah.
  final List<String> pluginListUrls;
  final String? iconUrl;
}

sealed class CloudStreamManifestResult {
  const CloudStreamManifestResult();
}

class CloudStreamManifestOk extends CloudStreamManifestResult {
  const CloudStreamManifestOk(this.manifest);
  final CloudStreamRepoManifest manifest;
}

class CloudStreamManifestRejected extends CloudStreamManifestResult {
  const CloudStreamManifestRejected(this.reason);
  final CloudStreamCatalogReject reason;
}

class CloudStreamCatalogEntry {
  CloudStreamCatalogEntry({
    required this.internalName,
    required this.name,
    required this.cs3Url,
    required this.version,
    required this.language,
    required List<String> tvTypes,
    required this.iconUrl,
    required List<String> authors,
    required this.description,
    required this.status,
    required this.apiVersion,
    required this.fileSize,
    required this.fileHash,
    required this.jarUrl,
    required this.jarFileSize,
    required this.jarHash,
    required this.signingKey,
  }) : tvTypes = List.unmodifiable(tvTypes),
       authors = List.unmodifiable(authors);

  /// Identitas plugin (bagian nama berkas `.cs3` terpasang);
  /// sudah lolos pola identitas DEX aman, tanpa `@`/traversal.
  final String internalName;
  final String name;

  /// HTTPS kanonik, publik, bukan blacklist, berakhiran
  /// `.cs3`. Hanya alamat rencana; tidak diunduh di sini.
  final String cs3Url;

  /// Versi integer plugin (pola bump versi CloudStream).
  final int version;
  final String? language;

  /// Tipe ternormalisasi dari enum tertutup; kosong berarti
  /// katalog tidak menyatakan tipe apa pun.
  final List<String> tvTypes;
  final String? iconUrl;
  final List<String> authors;
  final String? description;

  /// 0 = mati (kill-switch), 1 = bekerja, 2 = lambat,
  /// 3 = beta; null = tidak dinyatakan katalog.
  final int? status;
  final int? apiVersion;
  final int? fileSize;

  /// Hash berkas `.cs3` yang dinyatakan katalog bila ada
  /// (`fileHash`/`sha256`/`hash`/`checksum` sepakat).
  final IntegrityField fileHash;

  /// Varian jar desktop bila dinyatakan; divalidasi bentuknya
  /// tetapi tidak pernah dipakai rencana pasang Android.
  final String? jarUrl;
  final int? jarFileSize;
  final IntegrityField jarHash;

  /// Fingerprint penandatangan yang dinyatakan katalog bila
  /// ada (`signingKey`/`signer` sepakat).
  final IntegrityField signingKey;

  /// Fail-closed: hanya daftar tipe eksplisit non-kosong
  /// tanpa NSFW yang bersih.
  bool get nsfw => tvTypes.isEmpty || tvTypes.contains('NSFW');

  /// Kill-switch eksplisit katalog.
  bool get down => status == 0;
}

class CloudStreamCatalog {
  CloudStreamCatalog({
    required this.repoUrl,
    required List<CloudStreamCatalogEntry> entries,
    required this.droppedCount,
  }) : entries = List.unmodifiable(entries);

  /// URL repo.json pemilik katalog ini, HTTPS kanonik.
  final String repoUrl;
  final List<CloudStreamCatalogEntry> entries;

  /// Entri yang dibuang karena rusak/tidak aman, dinyatakan
  /// jujur supaya UI tidak mengklaim katalog utuh.
  final int droppedCount;

  CloudStreamCatalogEntry? entryByInternalName(String internalName) {
    for (final entry in entries) {
      if (entry.internalName == internalName) return entry;
    }
    return null;
  }
}

sealed class CloudStreamCatalogResult {
  const CloudStreamCatalogResult();
}

class CloudStreamCatalogOk extends CloudStreamCatalogResult {
  const CloudStreamCatalogOk(this.catalog);
  final CloudStreamCatalog catalog;
}

class CloudStreamCatalogRejected extends CloudStreamCatalogResult {
  const CloudStreamCatalogRejected(this.reason);
  final CloudStreamCatalogReject reason;
}

/// Konteks profil untuk gate katalog/rencana. Nilai datang
/// dari host; lapisan ini tidak membaca profil sendiri.
class CloudStreamGateContext {
  const CloudStreamGateContext({
    required this.identityLoaded,
    required this.isKids,
    required this.isIncognito,
    required this.adultToggle18,
  });

  final bool identityLoaded;
  final bool isKids;
  final bool isIncognito;
  final bool adultToggle18;

  CloudStreamGateBlock? get profileBlock {
    if (!identityLoaded) return CloudStreamGateBlock.identityNotLoaded;
    if (isKids) return CloudStreamGateBlock.kidsProfile;
    if (isIncognito) return CloudStreamGateBlock.incognito;
    return null;
  }
}

class CloudStreamVisibleResult {
  CloudStreamVisibleResult({
    required this.block,
    required List<CloudStreamCatalogEntry> entries,
  }) : entries = List.unmodifiable(entries);

  final CloudStreamGateBlock? block;
  final List<CloudStreamCatalogEntry> entries;
}

/// Entri yang boleh tampil: profil terblokir = nol entri;
/// entri mati (status 0) tidak tampil; entri NSFW (termasuk
/// tak-terflag) hanya dengan toggle 18+.
CloudStreamVisibleResult cloudStreamVisibleEntries(
  CloudStreamCatalog catalog,
  CloudStreamGateContext context,
) {
  final block = context.profileBlock;
  if (block != null) {
    return CloudStreamVisibleResult(block: block, entries: const []);
  }
  return CloudStreamVisibleResult(
    block: null,
    entries: [
      for (final entry in catalog.entries)
        if (!entry.down && (!entry.nsfw || context.adultToggle18)) entry,
    ],
  );
}

/// Rencana pasang komunitas immutable. Bukan perintah unduh:
/// install manager host wajib gerbang DEX + konfirmasi
/// pengguna; eksekusi kode tetap tertutup (Tahap 4).
class CloudStreamInstallPlan {
  const CloudStreamInstallPlan({
    required this.repoUrl,
    required this.internalName,
    required this.version,
    required this.cs3Url,
    required this.fileSize,
    required this.fileHash,
    required this.signingKey,
    required this.nsfw,
  });

  final String repoUrl;
  final String internalName;
  final int version;
  final String cs3Url;
  final int? fileSize;
  final IntegrityField fileHash;
  final IntegrityField signingKey;
  final bool nsfw;

  /// Komunitas tidak pernah terpasang otomatis dan selalu
  /// berlabel belum terverifikasi, walau katalog menyatakan
  /// fingerprint: fingerprint membuktikan kontinuitas repo
  /// pilihan pengguna, bukan kebaikan ekstensi.
  bool get automatic => false;
  bool get verified => false;
  bool get requiresDexGate => true;
  bool get executionAllowed => false;

  /// Katalog tidak membuktikan `MainAPI`/`ExtractorApi` apa
  /// yang didaftarkan isi `.cs3`; kapabilitas tidak diklaim
  /// sebelum gerbang DEX host memeriksa paketnya.
  bool get capabilityDeclared => false;
}

sealed class CloudStreamPlanResult {
  const CloudStreamPlanResult();
}

class CloudStreamPlanOk extends CloudStreamPlanResult {
  const CloudStreamPlanOk(this.plan);
  final CloudStreamInstallPlan plan;
}

class CloudStreamPlanBlocked extends CloudStreamPlanResult {
  const CloudStreamPlanBlocked(this.reason);
  final CloudStreamGateBlock reason;
}

/// Rencana hanya lahir dari pilihan eksplisit pengguna atas
/// entri persis ini + pengakuan label belum terverifikasi.
/// Gate profil/NSFW mendahului pencarian entri supaya katalog
/// tidak bocor lewat beda galat pada profil terblokir.
CloudStreamPlanResult cloudStreamPlanCommunityInstall(
  CloudStreamCatalog catalog, {
  required String internalName,
  required CloudStreamGateContext context,
  required bool userSelected,
  required bool acknowledgedUnverified,
}) {
  final block = context.profileBlock;
  if (block != null) return CloudStreamPlanBlocked(block);
  if (!userSelected) {
    return const CloudStreamPlanBlocked(CloudStreamGateBlock.notUserSelected);
  }
  if (!acknowledgedUnverified) {
    return const CloudStreamPlanBlocked(
      CloudStreamGateBlock.unverifiedNotAcknowledged,
    );
  }
  final entry = catalog.entryByInternalName(internalName);
  if (entry == null) {
    return const CloudStreamPlanBlocked(CloudStreamGateBlock.entryNotFound);
  }
  if (entry.down) {
    return const CloudStreamPlanBlocked(CloudStreamGateBlock.pluginDown);
  }
  if (entry.nsfw && !context.adultToggle18) {
    return const CloudStreamPlanBlocked(
      CloudStreamGateBlock.nsfwNeedsAdultToggle,
    );
  }
  return CloudStreamPlanOk(
    CloudStreamInstallPlan(
      repoUrl: catalog.repoUrl,
      internalName: entry.internalName,
      version: entry.version,
      cs3Url: entry.cs3Url,
      fileSize: entry.fileSize,
      fileHash: entry.fileHash,
      signingKey: entry.signingKey,
      nsfw: entry.nsfw,
    ),
  );
}

final RegExp _internalNamePattern = RegExp(
  r'^[A-Za-z][A-Za-z0-9_.-]*$',
);
final RegExp _langPattern = RegExp(r'^[A-Za-z]{2,3}(-[A-Za-z]{2,4})?$');
final RegExp _cs3FilePattern = RegExp(
  r'^[0-9A-Za-z][0-9A-Za-z._+-]*\.cs3$',
);
final RegExp _jarFilePattern = RegExp(
  r'^[0-9A-Za-z][0-9A-Za-z._+-]*\.jar$',
);
final RegExp _digitsPattern = RegExp(r'^[0-9]{1,10}$');

const Set<String> _credentialQueryKeys = {
  'token',
  'access_token',
  'accesstoken',
  'api_key',
  'api-key',
  'apikey',
  'x-api-key',
  'password',
  'secret',
  'auth',
  'key',
  'signature',
  'sig',
  'x-amz-signature',
  'x-amz-credential',
};

/// Enum TvType CloudStream yang dikenal, kunci huruf kecil →
/// ejaan kanonik. Tipe di luar daftar membuang entri (schema
/// tertutup), bukan diteruskan sebagai teks bebas.
const Map<String, String> _tvTypes = {
  'movie': 'Movie',
  'tvseries': 'TvSeries',
  'cartoon': 'Cartoon',
  'anime': 'Anime',
  'animemovie': 'AnimeMovie',
  'ova': 'OVA',
  'torrent': 'Torrent',
  'documentary': 'Documentary',
  'asiandrama': 'AsianDrama',
  'live': 'Live',
  'nsfw': 'NSFW',
  'others': 'Others',
  'custommedia': 'CustomMedia',
  'audio': 'Audio',
  'audiobook': 'AudioBook',
  'book': 'Book',
  'manga': 'Manga',
  'novel': 'Novel',
};

bool _isCleanDisplayText(Object? raw, int maxLength) {
  if (raw is! String) return false;
  final text = raw.trim();
  if (text.isEmpty || text.length > maxLength) return false;
  for (final unit in text.codeUnits) {
    // Kontrol, DEL, bidi override/isolate, zero-width: nama
    // tampil tidak boleh menyamar lewat karakter tak terlihat.
    if (unit < 0x20 || unit == 0x7f) return false;
    if (unit >= 0x202a && unit <= 0x202e) return false;
    if (unit >= 0x2066 && unit <= 0x2069) return false;
    if (unit == 0x200b || unit == 0x200e || unit == 0x200f) return false;
    if (unit == 0xfeff) return false;
  }
  final lower = text.toLowerCase();
  // Ekstensi komunitas tidak boleh mengklaim resmi Hutatsu.
  if (lower.contains('hutatsu official') ||
      lower.contains('official hutatsu') ||
      lower.contains('resmi hutatsu')) {
    return false;
  }
  return true;
}

String? _cleanUrl(Object? raw, {bool allowSizePlaceholder = false}) {
  if (raw is! String) return null;
  // Ikon CloudStream memakai placeholder %size% yang diganti
  // host saat render, bentuk nyatanya `sz=%size%` di query.
  // Hanya bentuk persis itu yang diterima: validasi dengan
  // ukuran contoh, simpan ejaan aslinya hanya bila sisanya
  // kanonik. Placeholder di posisi lain membuang entri.
  var probe = raw;
  if (allowSizePlaceholder && raw.contains('%size%')) {
    if (!raw.contains('sz=%size%') ||
        raw.indexOf('%size%') != raw.lastIndexOf('%size%')) {
      return null;
    }
    probe = raw.replaceAll('sz=%size%', 'sz=64');
  }
  final canonical = hutatsuExtACanonicalHttpsUrl(probe);
  if (canonical == null) return null;
  final uri = Uri.parse(canonical);
  if (uri.hasFragment) return null;
  for (final key in uri.queryParameters.keys) {
    if (_credentialQueryKeys.contains(key.toLowerCase())) return null;
  }
  if (hutatsuExtAIsBlacklistedHost(uri.host)) return null;
  if (!allowSizePlaceholder || !raw.contains('%size%')) return canonical;
  if (!canonical.contains('sz=64')) return null;
  return canonical.replaceFirst('sz=64', 'sz=%size%');
}

bool _closedKeys(Map<String, dynamic> map, Set<String> allowed) =>
    map.keys.every(allowed.contains);

IntegrityField? _hashField(Map<String, dynamic> map, List<String> keys) {
  final present = [
    for (final key in keys)
      if (map.containsKey(key)) IntegrityField.parse(map[key]),
  ];
  if (present.isEmpty) return const IntegrityField.absent();
  if (present.any((field) => field.malformed)) return null;
  final values = present.map((field) => field.value).toSet();
  if (values.length != 1) return null;
  return present.first;
}

int? _boundedInt(Object? raw, int min, int max) {
  final int? value = switch (raw) {
    int v => v,
    String s when _digitsPattern.hasMatch(s.trim()) =>
      int.tryParse(s.trim()),
    _ => null,
  };
  if (value == null || value < min || value > max) return null;
  return value;
}

/// Label galat repo yang jujur: blacklist hanya bila host
/// ternormalisasi memang domain blacklist/subdomainnya;
/// host privat/IP/rusak adalah repoUrlInvalid, bukan
/// blacklist (pelajaran ronde 5.1).
CloudStreamCatalogReject _repoReject(String rawRepoUrl) {
  final host = (Uri.tryParse(rawRepoUrl.trim())?.host ?? '')
      .toLowerCase()
      .replaceAll('。', '.')
      .replaceAll('．', '.')
      .replaceAll('｡', '.');
  final bare = host.endsWith('.') ? host.substring(0, host.length - 1) : host;
  final blacklisted =
      bare == 'animeindo.cloud' ||
      bare.endsWith('.animeindo.cloud') ||
      bare == 'myanimeku.com' ||
      bare.endsWith('.myanimeku.com');
  return blacklisted
      ? CloudStreamCatalogReject.repoBlacklisted
      : CloudStreamCatalogReject.repoUrlInvalid;
}

String? _repoUrl(String raw) {
  final canonical = _cleanUrl(raw);
  if (canonical == null) return null;
  final uri = Uri.parse(canonical);
  if (uri.hasQuery) return null;
  return canonical;
}

/// Dekode byte JSON ketat bersama: cap, UTF-8, kunci duplikat.
/// Mengembalikan (decoded, null) atau (null, alasan tolak).
(Object?, CloudStreamCatalogReject?) _decodeStrict(List<int> bytes) {
  if (bytes.length > cloudStreamMaxIndexBytes) {
    return (null, CloudStreamCatalogReject.tooLarge);
  }
  final String text;
  try {
    text = utf8.decode(bytes);
  } catch (_) {
    return (null, CloudStreamCatalogReject.invalidUtf8);
  }
  final scan = hutatsuPluginScanJsonKeys(text);
  if (scan == HutatsuPluginJsonKeyScan.duplicate) {
    return (null, CloudStreamCatalogReject.duplicateKey);
  }
  if (scan != HutatsuPluginJsonKeyScan.ok) {
    return (null, CloudStreamCatalogReject.malformedJson);
  }
  try {
    return (jsonDecode(text), null);
  } catch (_) {
    return (null, CloudStreamCatalogReject.malformedJson);
  }
}

/// Parse byte `repo.json`. Tidak pernah melempar dan tidak
/// pernah menyentuh network/berkas.
CloudStreamManifestResult cloudStreamParseRepoManifest(
  List<int> bytes, {
  required String repoUrl,
}) {
  final repo = _repoUrl(repoUrl);
  if (repo == null) {
    return CloudStreamManifestRejected(_repoReject(repoUrl));
  }
  final (decoded, reject) = _decodeStrict(bytes);
  if (reject != null) return CloudStreamManifestRejected(reject);
  if (decoded is! Map<String, dynamic> ||
      !_closedKeys(decoded, const {
        'name',
        'description',
        'manifestVersion',
        'pluginLists',
        'iconUrl',
      })) {
    return const CloudStreamManifestRejected(
      CloudStreamCatalogReject.schema,
    );
  }
  if (!_isCleanDisplayText(decoded['name'], 120)) {
    return const CloudStreamManifestRejected(
      CloudStreamCatalogReject.schema,
    );
  }
  if (decoded.containsKey('description') &&
      decoded['description'] != null &&
      !(decoded['description'] is String &&
          (decoded['description'] as String).trim().isEmpty) &&
      !_isCleanDisplayText(decoded['description'], 512)) {
    return const CloudStreamManifestRejected(
      CloudStreamCatalogReject.schema,
    );
  }
  int? manifestVersion;
  if (decoded.containsKey('manifestVersion')) {
    manifestVersion = _boundedInt(decoded['manifestVersion'], 1, 999);
    if (manifestVersion == null) {
      return const CloudStreamManifestRejected(
        CloudStreamCatalogReject.schema,
      );
    }
  }
  final rawLists = decoded['pluginLists'];
  if (rawLists is! List ||
      rawLists.isEmpty ||
      rawLists.length > cloudStreamMaxPluginLists) {
    return const CloudStreamManifestRejected(
      CloudStreamCatalogReject.schema,
    );
  }
  final lists = <String>[];
  final seenLists = <String>{};
  for (final raw in rawLists) {
    final url = _cleanUrl(raw);
    // Daftar plugin yang sama dua kali / URL rusak/blacklist
    // di manifest menolak seluruh manifest: host tidak boleh
    // menebak daftar mana yang dimaksud repo.
    if (url == null ||
        Uri.parse(url).hasQuery ||
        !Uri.parse(url).path.toLowerCase().endsWith('.json') ||
        !seenLists.add(url)) {
      return const CloudStreamManifestRejected(
        CloudStreamCatalogReject.schema,
      );
    }
    lists.add(url);
  }
  String? iconUrl;
  if (decoded.containsKey('iconUrl') && decoded['iconUrl'] != null) {
    iconUrl = _cleanUrl(decoded['iconUrl'], allowSizePlaceholder: true);
    if (iconUrl == null) {
      return const CloudStreamManifestRejected(
        CloudStreamCatalogReject.schema,
      );
    }
  }
  return CloudStreamManifestOk(
    CloudStreamRepoManifest(
      repoUrl: repo,
      name: (decoded['name'] as String).trim(),
      description: ((decoded['description'] as String?)?.trim().isEmpty ?? true)
          ? null
          : (decoded['description'] as String).trim(),
      manifestVersion: manifestVersion,
      pluginListUrls: lists,
      iconUrl: iconUrl,
    ),
  );
}

CloudStreamCatalogEntry? _entry(Object? raw) {
  if (raw is! Map<String, dynamic>) return null;
  if (!_closedKeys(raw, const {
    'internalName',
    'name',
    'url',
    'version',
    'language',
    'tvTypes',
    'iconUrl',
    'authors',
    'description',
    'status',
    'apiVersion',
    'fileSize',
    'fileHash',
    'jarUrl',
    'jarFileSize',
    'jarHash',
    'sha256',
    'hash',
    'checksum',
    'signingKey',
    'signer',
  })) {
    return null;
  }
  final internalName = raw['internalName'];
  if (internalName is! String ||
      internalName.length > 128 ||
      !_internalNamePattern.hasMatch(internalName) ||
      internalName.contains('..') ||
      internalName.endsWith('.') ||
      !isSafeDexIdentityPart(internalName)) {
    return null;
  }
  if (!_isCleanDisplayText(raw['name'], 120)) return null;
  final cs3Url = _cleanUrl(raw['url']);
  if (cs3Url == null) return null;
  final cs3File = Uri.parse(cs3Url).pathSegments.lastOrNull ?? '';
  if (!_cs3FilePattern.hasMatch(cs3File)) return null;
  final version = _boundedInt(raw['version'], 1, 0x7fffffff);
  if (version == null) return null;
  String? language;
  if (raw.containsKey('language') && raw['language'] != null) {
    final lang = raw['language'];
    if (lang is! String || !_langPattern.hasMatch(lang)) return null;
    language = lang.toLowerCase();
  }
  final tvTypes = <String>[];
  if (raw.containsKey('tvTypes') && raw['tvTypes'] != null) {
    final rawTypes = raw['tvTypes'];
    if (rawTypes is! List || rawTypes.length > 16) return null;
    for (final rawType in rawTypes) {
      if (rawType is! String) return null;
      final canonical = _tvTypes[rawType.trim().toLowerCase()];
      if (canonical == null) return null;
      if (!tvTypes.contains(canonical)) tvTypes.add(canonical);
    }
  }
  String? iconUrl;
  if (raw.containsKey('iconUrl') && raw['iconUrl'] != null) {
    iconUrl = _cleanUrl(raw['iconUrl'], allowSizePlaceholder: true);
    if (iconUrl == null) return null;
  }
  final authors = <String>[];
  if (raw.containsKey('authors') && raw['authors'] != null) {
    final rawAuthors = raw['authors'];
    if (rawAuthors is! List || rawAuthors.length > 16) return null;
    for (final author in rawAuthors) {
      if (!_isCleanDisplayText(author, 80)) return null;
      authors.add((author as String).trim());
    }
  }
  String? description;
  if (raw.containsKey('description') && raw['description'] != null) {
    final rawDescription = raw['description'];
    if (rawDescription is String && rawDescription.trim().isEmpty) {
      description = null;
    } else {
      if (!_isCleanDisplayText(rawDescription, 512)) return null;
      description = (rawDescription as String).trim();
    }
  }
  int? status;
  if (raw.containsKey('status') && raw['status'] != null) {
    status = _boundedInt(raw['status'], 0, 3);
    if (status == null) return null;
  }
  int? apiVersion;
  if (raw.containsKey('apiVersion') && raw['apiVersion'] != null) {
    apiVersion = _boundedInt(raw['apiVersion'], 1, 999);
    if (apiVersion == null) return null;
  }
  int? fileSize;
  if (raw.containsKey('fileSize') && raw['fileSize'] != null) {
    fileSize = _boundedInt(raw['fileSize'], 1, cloudStreamMaxFileSizeBytes);
    if (fileSize == null) return null;
  }
  final fileHash = _hashField(raw, const [
    'fileHash',
    'sha256',
    'hash',
    'checksum',
  ]);
  if (fileHash == null) return null;
  String? jarUrl;
  if (raw.containsKey('jarUrl') && raw['jarUrl'] != null) {
    jarUrl = _cleanUrl(raw['jarUrl']);
    if (jarUrl == null) return null;
    final jarFile = Uri.parse(jarUrl).pathSegments.lastOrNull ?? '';
    if (!_jarFilePattern.hasMatch(jarFile)) return null;
  }
  int? jarFileSize;
  if (raw.containsKey('jarFileSize') && raw['jarFileSize'] != null) {
    jarFileSize = _boundedInt(
      raw['jarFileSize'],
      1,
      cloudStreamMaxFileSizeBytes,
    );
    if (jarFileSize == null) return null;
  }
  final jarHash = _hashField(raw, const ['jarHash']);
  if (jarHash == null) return null;
  final signingKey = _hashField(raw, const ['signingKey', 'signer']);
  if (signingKey == null) return null;
  return CloudStreamCatalogEntry(
    internalName: internalName,
    name: (raw['name'] as String).trim(),
    cs3Url: cs3Url,
    version: version,
    language: language,
    tvTypes: tvTypes,
    iconUrl: iconUrl,
    authors: authors,
    description: description,
    status: status,
    apiVersion: apiVersion,
    fileSize: fileSize,
    fileHash: fileHash,
    jarUrl: jarUrl,
    jarFileSize: jarFileSize,
    jarHash: jarHash,
    signingKey: signingKey,
  );
}

/// Parse byte satu `plugins.json`. Tidak pernah melempar dan
/// tidak pernah menyentuh network/berkas.
CloudStreamCatalogResult cloudStreamParsePluginList(
  List<int> bytes, {
  required String repoUrl,
}) {
  final repo = _repoUrl(repoUrl);
  if (repo == null) {
    return CloudStreamCatalogRejected(_repoReject(repoUrl));
  }
  final (decoded, reject) = _decodeStrict(bytes);
  if (reject != null) return CloudStreamCatalogRejected(reject);
  if (decoded is! List) {
    return const CloudStreamCatalogRejected(CloudStreamCatalogReject.schema);
  }
  if (decoded.length > cloudStreamMaxEntries) {
    return const CloudStreamCatalogRejected(
      CloudStreamCatalogReject.tooManyEntries,
    );
  }
  final entries = <CloudStreamCatalogEntry>[];
  final seenNames = <String>{};
  final seenUrls = <String>{};
  var dropped = 0;
  for (final raw in decoded) {
    final entry = _entry(raw);
    if (entry == null) {
      dropped++;
      continue;
    }
    if (!seenNames.add(entry.internalName.toLowerCase()) ||
        !seenUrls.add(entry.cs3Url)) {
      return const CloudStreamCatalogRejected(
        CloudStreamCatalogReject.duplicateIdentity,
      );
    }
    entries.add(entry);
  }
  return CloudStreamCatalogOk(
    CloudStreamCatalog(
      repoUrl: repo,
      entries: entries,
      droppedCount: dropped,
    ),
  );
}

/// Gabung katalog beberapa plugin list dari repo yang sama.
/// Identitas yang sama muncul di dua list menolak seluruh
/// gabungan (ambigu), `droppedCount` dijumlah jujur, dan cap
/// total entri tetap berlaku.
CloudStreamCatalogResult cloudStreamMergeCatalogs(
  List<CloudStreamCatalog> catalogs,
) {
  if (catalogs.isEmpty) {
    return const CloudStreamCatalogRejected(CloudStreamCatalogReject.schema);
  }
  final repoUrl = catalogs.first.repoUrl;
  final entries = <CloudStreamCatalogEntry>[];
  final seenNames = <String>{};
  final seenUrls = <String>{};
  var dropped = 0;
  for (final catalog in catalogs) {
    if (catalog.repoUrl != repoUrl) {
      return const CloudStreamCatalogRejected(
        CloudStreamCatalogReject.schema,
      );
    }
    dropped += catalog.droppedCount;
    for (final entry in catalog.entries) {
      if (!seenNames.add(entry.internalName.toLowerCase()) ||
          !seenUrls.add(entry.cs3Url)) {
        return const CloudStreamCatalogRejected(
          CloudStreamCatalogReject.duplicateIdentity,
        );
      }
      entries.add(entry);
      if (entries.length > cloudStreamMaxEntries) {
        return const CloudStreamCatalogRejected(
          CloudStreamCatalogReject.tooManyEntries,
        );
      }
    }
  }
  return CloudStreamCatalogOk(
    CloudStreamCatalog(
      repoUrl: repoUrl,
      entries: entries,
      droppedCount: dropped,
    ),
  );
}
