/// Adapter katalog ekosistem Mangayomi + LNReader (Ekstensi
/// Terkelola tahap 5.3, katalog saja).
///
/// Kedua ekosistem ini komunitas: TIDAK pernah terpasang
/// otomatis. Pengguna memilih sendiri unduh/pasang dari
/// aplikasi dengan label belum terverifikasi (keputusan owner
/// 18 Des). Lapisan ini gerbang deklaratif ketat di atas
/// bentuk kawat nyata:
///
/// * Mangayomi `index.json`/`anime_index.json`: array entri
///   `{name, lang, id, baseUrl, apiUrl, iconUrl, typeSource,
///   itemType, version, pkgPath, notes, sourceCodeUrl, isNsfw,
///   hasCloudflare, dateFormat, dateFormatLocale,
///   additionalParams, appMinVerReq, ...}`;
/// * LNReader `plugins.min.json` (v3): array entri
///   `{id, name, site, lang, version, url, iconUrl, customJS,
///   customCSS, ...}` dengan `url` berkas `.js` plugin.
///
/// Aturan bersama (pola adapter Aniyomi 5.1 + CloudStream 5.2
/// yang sudah PASS):
///
/// * schema tertutup per format, cap byte sebelum decode,
///   UTF-8 ketat, kunci JSON duplikat (termasuk escape)
///   ditolak dari teks mentah, cap entri/panjang string;
/// * identitas duplikat menolak SELURUH katalog (Mangayomi
///   `id`+`lang`, LNReader `id`, termasuk varian kapital) —
///   identitas ambigu tidak boleh dipilih diam-diam; entri
///   rusak lain dibuang + `droppedCount` jujur;
/// * URL wajib HTTPS kanonik publik (host privat/IP/
///   user-info/fragmen/query kredensial ditolak) dan bukan
///   host blacklist owner (animeindo.cloud, myanimeku.com,
///   termasuk subdomain/varian kanoniknya) di SEMUA URL;
/// * `pkgPath` Mangayomi dan `url` plugin LNReader wajib
///   bentuk aman tanpa traversal;
/// * versi semver sah, bahasa pola tertutup dinormalisasi,
///   `itemType` enum tertutup (0 manga/1 anime/2 novel);
/// * NSFW fail-closed: Mangayomi hanya `isNsfw: false`
///   eksplisit yang bersih (hilang/bukan bool = NSFW);
///   LNReader tanpa sinyal NSFW eksplisit bersih = NSFW;
/// * nama tampil bersih dari kontrol/bidi/zero-width dan
///   klaim resmi Hutatsu ditolak.
///
/// Yang TIDAK dilakukan lapisan ini: mengunduh atau
/// menjalankan kode ekstensi pihak ketiga apa pun (JS/Dart),
/// di server maupun perangkat. Rencana pasang komunitas
/// immutable menyatakan `automatic=false`, `verified=false`,
/// `requiresSandboxGate=true` (kode JS tak tepercaya hanya
/// boleh hidup di sandbox Tahap 4 sesudah gerbang owner),
/// `executionAllowed=false`, dan kapabilitas tidak diklaim
/// dari katalog. Shosetsu (universe Lua) bukan bagian ronde
/// ini dan tidak diparse di sini.
library;

import 'dart:convert';
import '../hutatsu_ext_a/hutatsu_ext_a_catalog.dart'
    show hutatsuExtAIsBlacklistedHost;
import '../hutatsu_ext_a/hutatsu_ext_a_url.dart'
    show hutatsuExtACanonicalHttpsUrl;
import '../hutatsu_plugin/hutatsu_plugin_strict_json.dart'
    show HutatsuPluginJsonKeyScan, hutatsuPluginScanJsonKeys;

enum MangayomiLnReaderCatalogReject {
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

enum MangayomiLnReaderGateBlock {
  identityNotLoaded,
  kidsProfile,
  incognito,
  nsfwNeedsAdultToggle,
  notUserSelected,
  unverifiedNotAcknowledged,
  entryNotFound,
}

const int mangayomiLnReaderMaxIndexBytes = 16 * 1024 * 1024;
const int mangayomiLnReaderMaxEntries = 5000;

/// Konteks profil untuk gate katalog/rencana. Nilai datang
/// dari host; lapisan ini tidak membaca profil sendiri.
class MangayomiLnReaderGateContext {
  const MangayomiLnReaderGateContext({
    required this.identityLoaded,
    required this.isKids,
    required this.isIncognito,
    required this.adultToggle18,
  });

  final bool identityLoaded;
  final bool isKids;
  final bool isIncognito;
  final bool adultToggle18;

  MangayomiLnReaderGateBlock? get profileBlock {
    if (!identityLoaded) {
      return MangayomiLnReaderGateBlock.identityNotLoaded;
    }
    if (isKids) return MangayomiLnReaderGateBlock.kidsProfile;
    if (isIncognito) return MangayomiLnReaderGateBlock.incognito;
    return null;
  }
}

// ---------------------------------------------------------------------------
// Mangayomi
// ---------------------------------------------------------------------------

enum MangayomiItemType { manga, anime, novel }

class MangayomiCatalogEntry {
  const MangayomiCatalogEntry({
    required this.id,
    required this.name,
    required this.lang,
    required this.baseUrl,
    required this.apiUrl,
    required this.iconUrl,
    required this.typeSource,
    required this.itemType,
    required this.version,
    required this.pkgPath,
    required this.notes,
    required this.sourceCodeUrl,
    required this.nsfw,
    required this.hasCloudflare,
    required this.dateFormat,
    required this.dateFormatLocale,
    required this.additionalParams,
    required this.appMinVerReq,
  });

  /// Identitas sumber ternormalisasi string (kawat bisa int
  /// atau string); unik bersama [lang].
  final String id;
  final String name;

  /// Bahasa ternormalisasi huruf kecil (`en`, `pt-br`, `all`).
  final String lang;

  /// HTTPS kanonik, publik, bukan blacklist.
  final String baseUrl;
  final String? apiUrl;
  final String? iconUrl;

  /// `single`/`multisrc`/`multi` ternormalisasi, atau null
  /// bila katalog tidak menyatakannya.
  final String? typeSource;
  final MangayomiItemType itemType;

  /// Semver sah sebagaimana dinyatakan katalog.
  final String version;

  /// Path relatif aman berkas ekstensi di repo (tanpa
  /// traversal), berakhiran `.js`/`.dart`. Hanya alamat
  /// rencana; tidak diunduh di sini.
  final String pkgPath;
  final String? notes;

  /// URL kode sumber bila dinyatakan: HTTPS kanonik publik
  /// bukan blacklist, tanpa query, berakhiran `.js`/`.dart`.
  final String? sourceCodeUrl;

  /// Fail-closed: hanya `isNsfw: false` eksplisit yang
  /// bersih; hilang/bukan bool/true = NSFW.
  final bool nsfw;
  final bool? hasCloudflare;
  final String? dateFormat;
  final String? dateFormatLocale;
  final String? additionalParams;

  /// Semver minimum aplikasi bila dinyatakan katalog.
  final String? appMinVerReq;

  String get identityKey => '${id.toLowerCase()}|$lang';
}

class MangayomiCatalog {
  MangayomiCatalog({
    required this.repoUrl,
    required List<MangayomiCatalogEntry> entries,
    required this.droppedCount,
  }) : entries = List.unmodifiable(entries);

  /// URL index/repo pemilik katalog, HTTPS kanonik.
  final String repoUrl;
  final List<MangayomiCatalogEntry> entries;

  /// Entri dibuang karena rusak/tidak aman, dinyatakan jujur.
  final int droppedCount;

  MangayomiCatalogEntry? entryByIdentity(String id, String lang) {
    final key = '${id.toLowerCase()}|${lang.toLowerCase()}';
    for (final entry in entries) {
      if (entry.identityKey == key) return entry;
    }
    return null;
  }
}

sealed class MangayomiCatalogResult {
  const MangayomiCatalogResult();
}

class MangayomiCatalogOk extends MangayomiCatalogResult {
  const MangayomiCatalogOk(this.catalog);
  final MangayomiCatalog catalog;
}

class MangayomiCatalogRejected extends MangayomiCatalogResult {
  const MangayomiCatalogRejected(this.reason);
  final MangayomiLnReaderCatalogReject reason;
}

class MangayomiVisibleResult {
  MangayomiVisibleResult({
    required this.block,
    required List<MangayomiCatalogEntry> entries,
  }) : entries = List.unmodifiable(entries);

  final MangayomiLnReaderGateBlock? block;
  final List<MangayomiCatalogEntry> entries;
}

/// Entri yang boleh tampil: profil terblokir = nol entri;
/// NSFW (termasuk tak-terflag) hanya dengan toggle 18+.
MangayomiVisibleResult mangayomiVisibleEntries(
  MangayomiCatalog catalog,
  MangayomiLnReaderGateContext context,
) {
  final block = context.profileBlock;
  if (block != null) {
    return MangayomiVisibleResult(block: block, entries: const []);
  }
  return MangayomiVisibleResult(
    block: null,
    entries: [
      for (final entry in catalog.entries)
        if (!entry.nsfw || context.adultToggle18) entry,
    ],
  );
}

/// Rencana pasang komunitas immutable. Bukan perintah unduh:
/// install manager host wajib gerbang sandbox + konfirmasi
/// pengguna; eksekusi kode tetap tertutup (Tahap 4).
class MangayomiInstallPlan {
  const MangayomiInstallPlan({
    required this.repoUrl,
    required this.id,
    required this.lang,
    required this.version,
    required this.pkgPath,
    required this.sourceCodeUrl,
    required this.itemType,
    required this.nsfw,
  });

  final String repoUrl;
  final String id;
  final String lang;
  final String version;
  final String pkgPath;
  final String? sourceCodeUrl;
  final MangayomiItemType itemType;
  final bool nsfw;

  /// Komunitas tidak pernah terpasang otomatis dan selalu
  /// berlabel belum terverifikasi.
  bool get automatic => false;
  bool get verified => false;

  /// Kode ekstensi JS tak tepercaya: hanya sandbox Tahap 4
  /// sesudah gerbang owner yang boleh menjalankannya.
  bool get requiresSandboxGate => true;
  bool get executionAllowed => false;

  /// Katalog tidak membuktikan kapabilitas apa yang
  /// didaftarkan isi berkas ekstensi; tidak diklaim.
  bool get capabilityDeclared => false;
}

sealed class MangayomiPlanResult {
  const MangayomiPlanResult();
}

class MangayomiPlanOk extends MangayomiPlanResult {
  const MangayomiPlanOk(this.plan);
  final MangayomiInstallPlan plan;
}

class MangayomiPlanBlocked extends MangayomiPlanResult {
  const MangayomiPlanBlocked(this.reason);
  final MangayomiLnReaderGateBlock reason;
}

/// Rencana hanya lahir dari pilihan eksplisit pengguna atas
/// entri persis ini + pengakuan label belum terverifikasi.
/// Gate profil mendahului pencarian entri supaya katalog
/// tidak bocor lewat beda galat pada profil terblokir.
MangayomiPlanResult mangayomiPlanCommunityInstall(
  MangayomiCatalog catalog, {
  required String id,
  required String lang,
  required MangayomiLnReaderGateContext context,
  required bool userSelected,
  required bool acknowledgedUnverified,
}) {
  final block = context.profileBlock;
  if (block != null) return MangayomiPlanBlocked(block);
  if (!userSelected) {
    return const MangayomiPlanBlocked(
      MangayomiLnReaderGateBlock.notUserSelected,
    );
  }
  if (!acknowledgedUnverified) {
    return const MangayomiPlanBlocked(
      MangayomiLnReaderGateBlock.unverifiedNotAcknowledged,
    );
  }
  final entry = catalog.entryByIdentity(id, lang);
  if (entry == null) {
    return const MangayomiPlanBlocked(
      MangayomiLnReaderGateBlock.entryNotFound,
    );
  }
  if (entry.nsfw && !context.adultToggle18) {
    return const MangayomiPlanBlocked(
      MangayomiLnReaderGateBlock.nsfwNeedsAdultToggle,
    );
  }
  return MangayomiPlanOk(
    MangayomiInstallPlan(
      repoUrl: catalog.repoUrl,
      id: entry.id,
      lang: entry.lang,
      version: entry.version,
      pkgPath: entry.pkgPath,
      sourceCodeUrl: entry.sourceCodeUrl,
      itemType: entry.itemType,
      nsfw: entry.nsfw,
    ),
  );
}

// ---------------------------------------------------------------------------
// LNReader
// ---------------------------------------------------------------------------

class LnReaderCatalogEntry {
  const LnReaderCatalogEntry({
    required this.id,
    required this.name,
    required this.site,
    required this.lang,
    required this.version,
    required this.pluginUrl,
    required this.iconUrl,
    required this.customJs,
    required this.customCss,
    required this.nsfw,
  });

  /// Identitas plugin; unik termasuk varian kapital.
  final String id;
  final String name;

  /// Situs sumber: HTTPS kanonik, publik, bukan blacklist.
  final String site;

  /// Bahasa ternormalisasi huruf kecil. Kawat LNReader
  /// memakai nama penuh (`English`) atau kode; keduanya
  /// diterima pola tertutup dan dinormalisasi
  /// (`brazilian-portuguese`, `en`).
  final String lang;

  /// Semver sah sebagaimana dinyatakan katalog.
  final String version;

  /// URL berkas `.js` plugin: HTTPS kanonik publik bukan
  /// blacklist, tanpa query. Hanya alamat rencana; tidak
  /// diunduh/dijalankan di sini.
  final String pluginUrl;
  final String? iconUrl;

  /// `customJS`/`customCSS` kawat: bool penanda, atau URL
  /// berkas pendamping bila dinyatakan begitu. Disimpan
  /// sebagai URL ternormalisasi, `''` untuk penanda bool
  /// true tanpa URL, null bila tidak dinyatakan/false.
  final String? customJs;
  final String? customCss;

  /// Fail-closed: katalog LNReader umumnya tanpa sinyal
  /// NSFW, dan ketiadaan sinyal bukan klaim bersih. Hanya
  /// `isNsfw: false`/`nsfw: false` eksplisit tanpa sinyal
  /// bertentangan yang bersih.
  final bool nsfw;

  String get identityKey => id.toLowerCase();
}

class LnReaderCatalog {
  LnReaderCatalog({
    required this.repoUrl,
    required List<LnReaderCatalogEntry> entries,
    required this.droppedCount,
  }) : entries = List.unmodifiable(entries);

  final String repoUrl;
  final List<LnReaderCatalogEntry> entries;
  final int droppedCount;

  LnReaderCatalogEntry? entryById(String id) {
    final key = id.toLowerCase();
    for (final entry in entries) {
      if (entry.identityKey == key) return entry;
    }
    return null;
  }
}

sealed class LnReaderCatalogResult {
  const LnReaderCatalogResult();
}

class LnReaderCatalogOk extends LnReaderCatalogResult {
  const LnReaderCatalogOk(this.catalog);
  final LnReaderCatalog catalog;
}

class LnReaderCatalogRejected extends LnReaderCatalogResult {
  const LnReaderCatalogRejected(this.reason);
  final MangayomiLnReaderCatalogReject reason;
}

class LnReaderVisibleResult {
  LnReaderVisibleResult({
    required this.block,
    required List<LnReaderCatalogEntry> entries,
  }) : entries = List.unmodifiable(entries);

  final MangayomiLnReaderGateBlock? block;
  final List<LnReaderCatalogEntry> entries;
}

LnReaderVisibleResult lnReaderVisibleEntries(
  LnReaderCatalog catalog,
  MangayomiLnReaderGateContext context,
) {
  final block = context.profileBlock;
  if (block != null) {
    return LnReaderVisibleResult(block: block, entries: const []);
  }
  return LnReaderVisibleResult(
    block: null,
    entries: [
      for (final entry in catalog.entries)
        if (!entry.nsfw || context.adultToggle18) entry,
    ],
  );
}

/// Rencana pasang komunitas immutable (pola Mangayomi).
class LnReaderInstallPlan {
  const LnReaderInstallPlan({
    required this.repoUrl,
    required this.id,
    required this.version,
    required this.pluginUrl,
    required this.nsfw,
  });

  final String repoUrl;
  final String id;
  final String version;
  final String pluginUrl;
  final bool nsfw;

  bool get automatic => false;
  bool get verified => false;
  bool get requiresSandboxGate => true;
  bool get executionAllowed => false;
  bool get capabilityDeclared => false;
}

sealed class LnReaderPlanResult {
  const LnReaderPlanResult();
}

class LnReaderPlanOk extends LnReaderPlanResult {
  const LnReaderPlanOk(this.plan);
  final LnReaderInstallPlan plan;
}

class LnReaderPlanBlocked extends LnReaderPlanResult {
  const LnReaderPlanBlocked(this.reason);
  final MangayomiLnReaderGateBlock reason;
}

LnReaderPlanResult lnReaderPlanCommunityInstall(
  LnReaderCatalog catalog, {
  required String id,
  required MangayomiLnReaderGateContext context,
  required bool userSelected,
  required bool acknowledgedUnverified,
}) {
  final block = context.profileBlock;
  if (block != null) return LnReaderPlanBlocked(block);
  if (!userSelected) {
    return const LnReaderPlanBlocked(
      MangayomiLnReaderGateBlock.notUserSelected,
    );
  }
  if (!acknowledgedUnverified) {
    return const LnReaderPlanBlocked(
      MangayomiLnReaderGateBlock.unverifiedNotAcknowledged,
    );
  }
  final entry = catalog.entryById(id);
  if (entry == null) {
    return const LnReaderPlanBlocked(
      MangayomiLnReaderGateBlock.entryNotFound,
    );
  }
  if (entry.nsfw && !context.adultToggle18) {
    return const LnReaderPlanBlocked(
      MangayomiLnReaderGateBlock.nsfwNeedsAdultToggle,
    );
  }
  return LnReaderPlanOk(
    LnReaderInstallPlan(
      repoUrl: catalog.repoUrl,
      id: entry.id,
      version: entry.version,
      pluginUrl: entry.pluginUrl,
      nsfw: entry.nsfw,
    ),
  );
}

// ---------------------------------------------------------------------------
// Helper ketat bersama
// ---------------------------------------------------------------------------

final RegExp _idPattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*$');
final RegExp _langCodePattern = RegExp(
  r'^[A-Za-z]{2,3}(-[A-Za-z]{2,4})?$',
);
final RegExp _langNamePattern = RegExp(
  r'^[A-Za-z]{3,30}( [A-Za-z]{3,30})?$',
);
final RegExp _semverPattern = RegExp(
  r'^(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})'
  r'(\.(0|[1-9][0-9]{0,8}))?'
  r'(-[0-9A-Za-z-]+(\.[0-9A-Za-z-]+)*)?'
  r'(\+[0-9A-Za-z-]+(\.[0-9A-Za-z-]+)*)?$',
);
final RegExp _pathSegmentPattern = RegExp(
  r'^[0-9A-Za-z][0-9A-Za-z._+-]*$',
);
final RegExp _codeFilePattern = RegExp(
  r'^[0-9A-Za-z][0-9A-Za-z._+-]*\.(js|dart)$',
);
final RegExp _jsFilePattern = RegExp(
  r'^[0-9A-Za-z][0-9A-Za-z._+-]*\.js$',
);
final RegExp _cssFilePattern = RegExp(
  r'^[0-9A-Za-z][0-9A-Za-z._+-]*\.css$',
);
final RegExp _dateFormatPattern = RegExp(r"^[A-Za-z0-9 .:/_\-']+$");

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

bool _isCleanDisplayText(Object? raw, int maxLength) {
  if (raw is! String) return false;
  final text = raw.trim();
  if (text.isEmpty || text.length > maxLength) return false;
  for (final unit in text.codeUnits) {
    if (unit < 0x20 || unit == 0x7f) return false;
    if (unit >= 0x202a && unit <= 0x202e) return false;
    if (unit >= 0x2066 && unit <= 0x2069) return false;
    if (unit == 0x200b || unit == 0x200e || unit == 0x200f) return false;
    if (unit == 0xfeff) return false;
  }
  final lower = text.toLowerCase();
  if (lower.contains('hutatsu official') ||
      lower.contains('official hutatsu') ||
      lower.contains('resmi hutatsu')) {
    return false;
  }
  return true;
}

String? _cleanUrl(Object? raw) {
  if (raw is! String) return null;
  final canonical = hutatsuExtACanonicalHttpsUrl(raw);
  if (canonical == null) return null;
  final uri = Uri.parse(canonical);
  if (uri.hasFragment) return null;
  for (final key in uri.queryParameters.keys) {
    if (_credentialQueryKeys.contains(key.toLowerCase())) return null;
  }
  if (hutatsuExtAIsBlacklistedHost(uri.host)) return null;
  return canonical;
}

/// URL opsional: hilang/null/string kosong = null sah;
/// dinyatakan tapi rusak = penanda galat (record kedua).
(String?, bool) _optionalUrl(Map<String, dynamic> map, String key) {
  if (!map.containsKey(key) || map[key] == null) return (null, true);
  final raw = map[key];
  if (raw is String && raw.trim().isEmpty) return (null, true);
  final url = _cleanUrl(raw);
  return (url, url != null);
}

bool _closedKeys(Map<String, dynamic> map, Set<String> allowed) =>
    map.keys.every(allowed.contains);

String? _language(Object? raw, {required bool allowName}) {
  if (raw is! String) return null;
  final text = raw.trim();
  if (text.length > 40) return null;
  final lower = text.toLowerCase();
  if (lower == 'all' || lower == 'multi' || lower == 'other') {
    return lower;
  }
  if (_langCodePattern.hasMatch(text)) return lower;
  if (allowName && _langNamePattern.hasMatch(text)) {
    return lower.replaceAll(' ', '-');
  }
  return null;
}

String? _semver(Object? raw) {
  if (raw is! String) return null;
  final text = raw.trim();
  if (text.length > 32 || !_semverPattern.hasMatch(text)) return null;
  return text;
}

String? _identity(Object? raw) {
  if (raw is int) {
    if (raw <= 0) return null;
    return raw.toString();
  }
  if (raw is String &&
      raw.length <= 128 &&
      _idPattern.hasMatch(raw) &&
      !raw.contains('..') &&
      !raw.endsWith('.')) {
    return raw;
  }
  return null;
}

/// Path relatif aman: segmen tertutup, tanpa traversal,
/// absolut, backslash, persen-encoding, atau skema.
String? _safePkgPath(Object? raw) {
  if (raw is! String) return null;
  final text = raw.trim();
  if (text.isEmpty || text.length > 256) return null;
  if (text.startsWith('/') ||
      text.contains('\\') ||
      text.contains('%') ||
      text.contains(':') ||
      text.contains('?') ||
      text.contains('#') ||
      text.contains(' ')) {
    return null;
  }
  final segments = text.split('/');
  if (segments.length < 2 || segments.length > 16) return null;
  for (final segment in segments) {
    if (segment == '.' ||
        segment == '..' ||
        !_pathSegmentPattern.hasMatch(segment)) {
      return null;
    }
  }
  if (!_codeFilePattern.hasMatch(segments.last)) return null;
  return text;
}

/// Label galat repo jujur (pelajaran 5.1): blacklist hanya
/// bila host ternormalisasi memang domain blacklist.
MangayomiLnReaderCatalogReject _repoReject(String rawRepoUrl) {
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
      ? MangayomiLnReaderCatalogReject.repoBlacklisted
      : MangayomiLnReaderCatalogReject.repoUrlInvalid;
}

String? _repoUrl(String raw) {
  final canonical = _cleanUrl(raw);
  if (canonical == null) return null;
  if (Uri.parse(canonical).hasQuery) return null;
  return canonical;
}

(Object?, MangayomiLnReaderCatalogReject?) _decodeStrict(
  List<int> bytes,
) {
  if (bytes.length > mangayomiLnReaderMaxIndexBytes) {
    return (null, MangayomiLnReaderCatalogReject.tooLarge);
  }
  final String text;
  try {
    text = utf8.decode(bytes);
  } catch (_) {
    return (null, MangayomiLnReaderCatalogReject.invalidUtf8);
  }
  final scan = hutatsuPluginScanJsonKeys(text);
  if (scan == HutatsuPluginJsonKeyScan.duplicate) {
    return (null, MangayomiLnReaderCatalogReject.duplicateKey);
  }
  if (scan != HutatsuPluginJsonKeyScan.ok) {
    return (null, MangayomiLnReaderCatalogReject.malformedJson);
  }
  try {
    return (jsonDecode(text), null);
  } catch (_) {
    return (null, MangayomiLnReaderCatalogReject.malformedJson);
  }
}

/// Teks opsional bersih: (nilai, sah). Kosong = null sah.
(String?, bool) _optionalText(
  Map<String, dynamic> map,
  String key,
  int maxLength,
) {
  if (!map.containsKey(key) || map[key] == null) return (null, true);
  final raw = map[key];
  if (raw is String && raw.trim().isEmpty) return (null, true);
  if (!_isCleanDisplayText(raw, maxLength)) return (null, false);
  return ((raw as String).trim(), true);
}

/// Bool opsional: (nilai, sah). Bukan bool = tidak sah.
(bool?, bool) _optionalBool(Map<String, dynamic> map, String key) {
  if (!map.containsKey(key) || map[key] == null) return (null, true);
  final raw = map[key];
  if (raw is! bool) return (null, false);
  return (raw, true);
}

// ---------------------------------------------------------------------------
// Parser Mangayomi
// ---------------------------------------------------------------------------

MangayomiCatalogEntry? _mangayomiEntry(Object? raw) {
  if (raw is! Map<String, dynamic>) return null;
  if (!_closedKeys(raw, const {
    'name',
    'lang',
    'id',
    'baseUrl',
    'apiUrl',
    'iconUrl',
    'typeSource',
    'itemType',
    'version',
    'pkgPath',
    'notes',
    'sourceCodeUrl',
    'isNsfw',
    'hasCloudflare',
    'dateFormat',
    'dateFormatLocale',
    'additionalParams',
    'appMinVerReq',
    'isFullData',
    'lastModified',
  })) {
    return null;
  }
  final id = _identity(raw['id']);
  if (id == null) return null;
  if (!_isCleanDisplayText(raw['name'], 120)) return null;
  final lang = _language(raw['lang'], allowName: false);
  if (lang == null) return null;
  final baseUrl = _cleanUrl(raw['baseUrl']);
  if (baseUrl == null) return null;
  final (apiUrl, apiOk) = _optionalUrl(raw, 'apiUrl');
  if (!apiOk) return null;
  final (iconUrl, iconOk) = _optionalUrl(raw, 'iconUrl');
  if (!iconOk) return null;
  String? typeSource;
  if (raw.containsKey('typeSource') && raw['typeSource'] != null) {
    final value = raw['typeSource'];
    if (value is! String) return null;
    final lower = value.trim().toLowerCase();
    if (lower.isEmpty) {
      typeSource = null;
    } else if (const {'single', 'multisrc', 'multi'}.contains(lower)) {
      typeSource = lower;
    } else {
      return null;
    }
  }
  final itemType = switch (raw['itemType']) {
    0 => MangayomiItemType.manga,
    1 => MangayomiItemType.anime,
    2 => MangayomiItemType.novel,
    _ => null,
  };
  if (itemType == null) return null;
  final version = _semver(raw['version']);
  if (version == null) return null;
  final pkgPath = _safePkgPath(raw['pkgPath']);
  if (pkgPath == null) return null;
  final (notes, notesOk) = _optionalText(raw, 'notes', 512);
  if (!notesOk) return null;
  final (sourceCodeUrl, sourceOk) = _optionalUrl(raw, 'sourceCodeUrl');
  if (!sourceOk) return null;
  if (sourceCodeUrl != null) {
    final uri = Uri.parse(sourceCodeUrl);
    final file = uri.pathSegments.lastOrNull ?? '';
    if (uri.hasQuery || !_codeFilePattern.hasMatch(file)) return null;
  }
  // NSFW fail-closed: hanya false bool eksplisit yang bersih.
  final nsfw = raw['isNsfw'] != false;
  final (hasCloudflare, cfOk) = _optionalBool(raw, 'hasCloudflare');
  if (!cfOk) return null;
  final (_, fullOk) = _optionalBool(raw, 'isFullData');
  if (!fullOk) return null;
  if (raw.containsKey('lastModified') && raw['lastModified'] != null) {
    final value = raw['lastModified'];
    if (value is! int || value < 0) return null;
  }
  String? dateFormat;
  if (raw.containsKey('dateFormat') && raw['dateFormat'] != null) {
    final value = raw['dateFormat'];
    if (value is! String) return null;
    final text = value.trim();
    if (text.isNotEmpty) {
      if (text.length > 64 || !_dateFormatPattern.hasMatch(text)) {
        return null;
      }
      dateFormat = text;
    }
  }
  String? dateFormatLocale;
  if (raw.containsKey('dateFormatLocale') &&
      raw['dateFormatLocale'] != null) {
    final value = raw['dateFormatLocale'];
    if (value is String && value.trim().isEmpty) {
      dateFormatLocale = null;
    } else {
      // Bentuk locale nyata bisa `en_US`; normalisasi ke
      // pola bahasa tertutup yang sama.
      dateFormatLocale = _language(
        value is String ? value.replaceAll('_', '-') : value,
        allowName: false,
      );
      if (dateFormatLocale == null) return null;
    }
  }
  final (additionalParams, paramsOk) = _optionalText(
    raw,
    'additionalParams',
    1024,
  );
  if (!paramsOk) return null;
  String? appMinVerReq;
  if (raw.containsKey('appMinVerReq') && raw['appMinVerReq'] != null) {
    final value = raw['appMinVerReq'];
    if (value is String && value.trim().isEmpty) {
      appMinVerReq = null;
    } else {
      appMinVerReq = _semver(value);
      if (appMinVerReq == null) return null;
    }
  }
  return MangayomiCatalogEntry(
    id: id,
    name: (raw['name'] as String).trim(),
    lang: lang,
    baseUrl: baseUrl,
    apiUrl: apiUrl,
    iconUrl: iconUrl,
    typeSource: typeSource,
    itemType: itemType,
    version: version,
    pkgPath: pkgPath,
    notes: notes,
    sourceCodeUrl: sourceCodeUrl,
    nsfw: nsfw,
    hasCloudflare: hasCloudflare,
    dateFormat: dateFormat,
    dateFormatLocale: dateFormatLocale,
    additionalParams: additionalParams,
    appMinVerReq: appMinVerReq,
  );
}

/// Parse byte `index.json`/`anime_index.json` Mangayomi.
/// Tidak pernah melempar, tidak menyentuh network/berkas.
MangayomiCatalogResult mangayomiParseIndex(
  List<int> bytes, {
  required String repoUrl,
}) {
  final repo = _repoUrl(repoUrl);
  if (repo == null) {
    return MangayomiCatalogRejected(_repoReject(repoUrl));
  }
  final (decoded, reject) = _decodeStrict(bytes);
  if (reject != null) return MangayomiCatalogRejected(reject);
  if (decoded is! List) {
    return const MangayomiCatalogRejected(
      MangayomiLnReaderCatalogReject.schema,
    );
  }
  if (decoded.length > mangayomiLnReaderMaxEntries) {
    return const MangayomiCatalogRejected(
      MangayomiLnReaderCatalogReject.tooManyEntries,
    );
  }
  final entries = <MangayomiCatalogEntry>[];
  final seen = <String>{};
  var dropped = 0;
  for (final raw in decoded) {
    final entry = _mangayomiEntry(raw);
    if (entry == null) {
      dropped++;
      continue;
    }
    if (!seen.add(entry.identityKey)) {
      return const MangayomiCatalogRejected(
        MangayomiLnReaderCatalogReject.duplicateIdentity,
      );
    }
    entries.add(entry);
  }
  return MangayomiCatalogOk(
    MangayomiCatalog(
      repoUrl: repo,
      entries: entries,
      droppedCount: dropped,
    ),
  );
}

/// Gabung katalog Mangayomi repo yang sama (mis. index manga
/// + anime dari repo yang sama; host menyatakan identitas
/// repo yang sama lewat `repoUrl`). Identitas ganda antar
/// index menolak seluruh gabungan, `droppedCount` dijumlah
/// jujur, cap total tetap berlaku.
MangayomiCatalogResult mangayomiMergeCatalogs(
  List<MangayomiCatalog> catalogs,
) {
  if (catalogs.isEmpty) {
    return const MangayomiCatalogRejected(
      MangayomiLnReaderCatalogReject.schema,
    );
  }
  final repoUrl = catalogs.first.repoUrl;
  final entries = <MangayomiCatalogEntry>[];
  final seen = <String>{};
  var dropped = 0;
  for (final catalog in catalogs) {
    if (catalog.repoUrl != repoUrl) {
      return const MangayomiCatalogRejected(
        MangayomiLnReaderCatalogReject.schema,
      );
    }
    dropped += catalog.droppedCount;
    for (final entry in catalog.entries) {
      if (!seen.add(entry.identityKey)) {
        return const MangayomiCatalogRejected(
          MangayomiLnReaderCatalogReject.duplicateIdentity,
        );
      }
      entries.add(entry);
      if (entries.length > mangayomiLnReaderMaxEntries) {
        return const MangayomiCatalogRejected(
          MangayomiLnReaderCatalogReject.tooManyEntries,
        );
      }
    }
  }
  return MangayomiCatalogOk(
    MangayomiCatalog(
      repoUrl: repoUrl,
      entries: entries,
      droppedCount: dropped,
    ),
  );
}

// ---------------------------------------------------------------------------
// Parser LNReader
// ---------------------------------------------------------------------------

/// `customJS`/`customCSS`: (nilai, sah). Bool true = penanda
/// `''`, false/hilang/kosong = null, string = URL berkas
/// pendamping HTTPS kanonik bukan blacklist tanpa query.
(String?, bool) _customAsset(
  Map<String, dynamic> map,
  String key,
  RegExp filePattern,
) {
  if (!map.containsKey(key) || map[key] == null) return (null, true);
  final raw = map[key];
  if (raw is bool) return (raw ? '' : null, true);
  if (raw is String && raw.trim().isEmpty) return (null, true);
  final url = _cleanUrl(raw);
  if (url == null) return (null, false);
  final uri = Uri.parse(url);
  final file = uri.pathSegments.lastOrNull ?? '';
  if (uri.hasQuery || !filePattern.hasMatch(file)) return (null, false);
  return (url, true);
}

LnReaderCatalogEntry? _lnReaderEntry(Object? raw) {
  if (raw is! Map<String, dynamic>) return null;
  if (!_closedKeys(raw, const {
    'id',
    'name',
    'site',
    'lang',
    'version',
    'url',
    'iconUrl',
    'customJS',
    'customCSS',
    'isNsfw',
    'nsfw',
  })) {
    return null;
  }
  final id = _identity(raw['id']);
  if (id == null || raw['id'] is! String) return null;
  if (!_isCleanDisplayText(raw['name'], 120)) return null;
  final site = _cleanUrl(raw['site']);
  if (site == null) return null;
  final lang = _language(raw['lang'], allowName: true);
  if (lang == null) return null;
  final version = _semver(raw['version']);
  if (version == null) return null;
  final pluginUrl = _cleanUrl(raw['url']);
  if (pluginUrl == null) return null;
  final pluginUri = Uri.parse(pluginUrl);
  final pluginFile = pluginUri.pathSegments.lastOrNull ?? '';
  if (pluginUri.hasQuery || !_jsFilePattern.hasMatch(pluginFile)) {
    return null;
  }
  final (iconUrl, iconOk) = _optionalUrl(raw, 'iconUrl');
  if (!iconOk) return null;
  final (customJs, jsOk) = _customAsset(raw, 'customJS', _jsFilePattern);
  if (!jsOk) return null;
  final (customCss, cssOk) = _customAsset(
    raw,
    'customCSS',
    _cssFilePattern,
  );
  if (!cssOk) return null;
  // NSFW fail-closed: bersih hanya bila ada sinyal false
  // bool eksplisit dan tidak ada sinyal bertentangan/rusak.
  final signals = [
    if (raw.containsKey('isNsfw')) raw['isNsfw'],
    if (raw.containsKey('nsfw')) raw['nsfw'],
  ];
  final clean =
      signals.isNotEmpty &&
      signals.every((signal) => signal is bool) &&
      signals.contains(false) &&
      !signals.contains(true);
  return LnReaderCatalogEntry(
    id: id,
    name: (raw['name'] as String).trim(),
    site: site,
    lang: lang,
    version: version,
    pluginUrl: pluginUrl,
    iconUrl: iconUrl,
    customJs: customJs,
    customCss: customCss,
    nsfw: !clean,
  );
}

/// Parse byte `plugins.min.json` LNReader. Tidak pernah
/// melempar, tidak menyentuh network/berkas.
LnReaderCatalogResult lnReaderParsePlugins(
  List<int> bytes, {
  required String repoUrl,
}) {
  final repo = _repoUrl(repoUrl);
  if (repo == null) {
    return LnReaderCatalogRejected(_repoReject(repoUrl));
  }
  final (decoded, reject) = _decodeStrict(bytes);
  if (reject != null) return LnReaderCatalogRejected(reject);
  if (decoded is! List) {
    return const LnReaderCatalogRejected(
      MangayomiLnReaderCatalogReject.schema,
    );
  }
  if (decoded.length > mangayomiLnReaderMaxEntries) {
    return const LnReaderCatalogRejected(
      MangayomiLnReaderCatalogReject.tooManyEntries,
    );
  }
  final entries = <LnReaderCatalogEntry>[];
  final seenIds = <String>{};
  final seenUrls = <String>{};
  var dropped = 0;
  for (final raw in decoded) {
    final entry = _lnReaderEntry(raw);
    if (entry == null) {
      dropped++;
      continue;
    }
    if (!seenIds.add(entry.identityKey) ||
        !seenUrls.add(entry.pluginUrl)) {
      return const LnReaderCatalogRejected(
        MangayomiLnReaderCatalogReject.duplicateIdentity,
      );
    }
    entries.add(entry);
  }
  return LnReaderCatalogOk(
    LnReaderCatalog(
      repoUrl: repo,
      entries: entries,
      droppedCount: dropped,
    ),
  );
}

/// Gabung katalog LNReader repo yang sama; identitas/URL
/// plugin ganda menolak seluruh gabungan.
LnReaderCatalogResult lnReaderMergeCatalogs(
  List<LnReaderCatalog> catalogs,
) {
  if (catalogs.isEmpty) {
    return const LnReaderCatalogRejected(
      MangayomiLnReaderCatalogReject.schema,
    );
  }
  final repoUrl = catalogs.first.repoUrl;
  final entries = <LnReaderCatalogEntry>[];
  final seenIds = <String>{};
  final seenUrls = <String>{};
  var dropped = 0;
  for (final catalog in catalogs) {
    if (catalog.repoUrl != repoUrl) {
      return const LnReaderCatalogRejected(
        MangayomiLnReaderCatalogReject.schema,
      );
    }
    dropped += catalog.droppedCount;
    for (final entry in catalog.entries) {
      if (!seenIds.add(entry.identityKey) ||
          !seenUrls.add(entry.pluginUrl)) {
        return const LnReaderCatalogRejected(
          MangayomiLnReaderCatalogReject.duplicateIdentity,
        );
      }
      entries.add(entry);
      if (entries.length > mangayomiLnReaderMaxEntries) {
        return const LnReaderCatalogRejected(
          MangayomiLnReaderCatalogReject.tooManyEntries,
        );
      }
    }
  }
  return LnReaderCatalogOk(
    LnReaderCatalog(
      repoUrl: repoUrl,
      entries: entries,
      droppedCount: dropped,
    ),
  );
}
