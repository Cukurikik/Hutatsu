/// Adapter katalog ekosistem Aniyomi/Mihon (Ekstensi Terkelola
/// tahap 5.1, katalog saja).
///
/// Parser lama (`AniyomiRepo.parseIndex`/`MihonRepo.parseIndex`)
/// sengaja longgar demi kompatibilitas permukaan lama: tanpa cap
/// ukuran/jumlah, kunci duplikat diterima diam-diam, field tak
/// dikenal diabaikan, flag NSFW hilang dibaca aman, dan host
/// blacklist tidak dicek pada isi katalog. Lapisan ini adalah
/// gerbang deklaratif ketat di atas bentuk kawat yang sama
/// (legacy `index.min.json` array + modern `index.json` objek)
/// untuk jalur Ekstensi Terkelola:
///
/// * schema tertutup per bentuk, cap byte/entri/sumber/string,
///   kunci JSON duplikat (termasuk escape) ditolak dari teks
///   mentah, UTF-8 ketat;
/// * identitas paket unik — duplikat paket menolak SELURUH
///   katalog (identitas ambigu tidak boleh dipilih diam-diam);
/// * NSFW fail-closed: hanya flag eksplisit aman yang bersih;
///   hilang/UNSPECIFIED/MIXED/NSFW/nilai rusak = NSFW;
/// * `signingKey`/`sha256`/`hash`/`checksum` bila dinyatakan
///   wajib fingerprint sah, tidak pernah turun jadi "absen";
///   hash ganda yang tidak sepakat membuang entri;
/// * URL repo/APK/ikon/sumber wajib HTTPS kanonik publik dan
///   bukan host blacklist owner (animeindo.cloud,
///   myanimeku.com, termasuk subdomain/varian kanoniknya);
/// * entri rusak dibuang + dihitung jujur (`droppedCount`),
///   bukan menggagalkan ribuan entri sah dan bukan tampil.
///
/// Yang TIDAK dilakukan lapisan ini: mengunduh APK, memasang,
/// atau menjalankan kode ekstensi apa pun. Rencana pasang
/// komunitas hanya rencana immutable untuk install manager
/// host: tidak otomatis, label belum terverifikasi, dan
/// eksekusi tetap tertutup sampai gerbang Tahap 4 owner +
/// gerbang DEX host. Nol network di sini; byte index datang
/// dari pemanggil.
library;

import 'dart:convert';
import '../dexgate/dex_trust.dart' show IntegrityField;
import '../hutatsu_ext_a/hutatsu_ext_a_catalog.dart'
    show hutatsuExtAIsBlacklistedHost;
import '../hutatsu_ext_a/hutatsu_ext_a_url.dart'
    show hutatsuExtACanonicalHttpsUrl;
import '../hutatsu_plugin/hutatsu_plugin_strict_json.dart'
    show HutatsuPluginJsonKeyScan, hutatsuPluginScanJsonKeys;
enum AniyomiMihonEcosystem { aniyomi, mihon }

enum AniyomiMihonContentWarning { safe, mixed, nsfw, unspecified }

enum AniyomiMihonCatalogReject {
  tooLarge,
  invalidUtf8,
  duplicateKey,
  malformedJson,
  repoUrlInvalid,
  repoBlacklisted,
  schema,
  tooManyEntries,
  duplicatePackage,
  malformedRepoSigningKey,
}

enum AniyomiMihonGateBlock {
  identityNotLoaded,
  kidsProfile,
  incognito,
  nsfwNeedsAdultToggle,
  notUserSelected,
  unverifiedNotAcknowledged,
  entryNotFound,
}

const int aniyomiMihonMaxIndexBytes = 16 * 1024 * 1024;
const int aniyomiMihonMaxEntries = 5000;
const int aniyomiMihonMaxSourcesPerEntry = 128;
const int aniyomiMihonMaxTotalSources = 20000;

class AniyomiMihonCatalogSource {
  const AniyomiMihonCatalogSource({
    required this.id,
    required this.lang,
    required this.name,
    required this.homeUrl,
  });

  final int id;
  final String lang;
  final String name;

  /// HTTPS kanonik, publik, bukan blacklist.
  final String homeUrl;
}

class AniyomiMihonCatalogEntry {
  AniyomiMihonCatalogEntry({
    required this.name,
    required this.pkg,
    required this.apkFileName,
    required this.apkUrl,
    required this.iconUrl,
    required this.lang,
    required this.versionName,
    required this.versionCode,
    required this.contentWarning,
    required List<AniyomiMihonCatalogSource> sources,
    required this.signingKey,
    required this.apkHash,
    required this.isNovel,
  }) : sources = List.unmodifiable(sources);

  final String name;
  final String pkg;
  final String apkFileName;

  /// HTTPS kanonik, publik, bukan blacklist. Hanya alamat
  /// rencana; lapisan ini tidak mengunduhnya.
  final String apkUrl;
  final String? iconUrl;
  final String lang;
  final String versionName;
  final int versionCode;
  final AniyomiMihonContentWarning contentWarning;
  final List<AniyomiMihonCatalogSource> sources;

  /// Fingerprint penandatangan yang dinyatakan index (level
  /// repo modern atau level entri legacy), absen bila index
  /// tidak menyatakannya. Malformed tidak pernah sampai sini:
  /// entri/repo-nya ditolak saat parse.
  final IntegrityField signingKey;

  /// Hash berkas APK yang dinyatakan index bila ada.
  final IntegrityField apkHash;
  final bool? isNovel;

  /// Fail-closed: hanya peringatan eksplisit aman yang bersih.
  bool get nsfw => contentWarning != AniyomiMihonContentWarning.safe;
}

class AniyomiMihonCatalog {
  AniyomiMihonCatalog({
    required this.ecosystem,
    required this.repoBaseUrl,
    required this.repoName,
    required this.signingKey,
    required List<AniyomiMihonCatalogEntry> entries,
    required this.droppedCount,
  }) : entries = List.unmodifiable(entries);

  final AniyomiMihonEcosystem ecosystem;

  /// Basis repo HTTPS kanonik tanpa nama berkas index.
  final String repoBaseUrl;
  final String? repoName;
  final IntegrityField signingKey;
  final List<AniyomiMihonCatalogEntry> entries;

  /// Entri yang dibuang karena rusak/tidak aman, dinyatakan
  /// jujur supaya UI tidak mengklaim katalog utuh.
  final int droppedCount;

  AniyomiMihonCatalogEntry? entryByPackage(String pkg) {
    for (final entry in entries) {
      if (entry.pkg == pkg) return entry;
    }
    return null;
  }
}

sealed class AniyomiMihonCatalogResult {
  const AniyomiMihonCatalogResult();
}

class AniyomiMihonCatalogOk extends AniyomiMihonCatalogResult {
  const AniyomiMihonCatalogOk(this.catalog);
  final AniyomiMihonCatalog catalog;
}

class AniyomiMihonCatalogRejected extends AniyomiMihonCatalogResult {
  const AniyomiMihonCatalogRejected(this.reason);
  final AniyomiMihonCatalogReject reason;
}

/// Konteks profil untuk gate katalog/rencana. Nilai datang
/// dari host; lapisan ini tidak membaca profil sendiri.
class AniyomiMihonGateContext {
  const AniyomiMihonGateContext({
    required this.identityLoaded,
    required this.isKids,
    required this.isIncognito,
    required this.adultToggle18,
  });

  final bool identityLoaded;
  final bool isKids;
  final bool isIncognito;
  final bool adultToggle18;

  AniyomiMihonGateBlock? get profileBlock {
    if (!identityLoaded) return AniyomiMihonGateBlock.identityNotLoaded;
    if (isKids) return AniyomiMihonGateBlock.kidsProfile;
    if (isIncognito) return AniyomiMihonGateBlock.incognito;
    return null;
  }
}

class AniyomiMihonVisibleResult {
  AniyomiMihonVisibleResult({
    required this.block,
    required List<AniyomiMihonCatalogEntry> entries,
  }) : entries = List.unmodifiable(entries);

  final AniyomiMihonGateBlock? block;
  final List<AniyomiMihonCatalogEntry> entries;
}

/// Entri yang boleh tampil: profil terblokir = nol entri;
/// entri NSFW (termasuk tak-terflag) hanya dengan toggle 18+.
AniyomiMihonVisibleResult aniyomiMihonVisibleEntries(
  AniyomiMihonCatalog catalog,
  AniyomiMihonGateContext context,
) {
  final block = context.profileBlock;
  if (block != null) {
    return AniyomiMihonVisibleResult(block: block, entries: const []);
  }
  return AniyomiMihonVisibleResult(
    block: null,
    entries: [
      for (final entry in catalog.entries)
        if (!entry.nsfw || context.adultToggle18) entry,
    ],
  );
}

/// Rencana pasang komunitas immutable. Bukan perintah unduh:
/// install manager host wajib gerbang DEX + konfirmasi
/// pengguna; eksekusi kode tetap tertutup (Tahap 4).
class AniyomiMihonInstallPlan {
  const AniyomiMihonInstallPlan({
    required this.ecosystem,
    required this.pkg,
    required this.versionName,
    required this.versionCode,
    required this.apkUrl,
    required this.signingKey,
    required this.apkHash,
    required this.nsfw,
  });

  final AniyomiMihonEcosystem ecosystem;
  final String pkg;
  final String versionName;
  final int versionCode;
  final String apkUrl;
  final IntegrityField signingKey;
  final IntegrityField apkHash;
  final bool nsfw;

  /// Komunitas tidak pernah terpasang otomatis dan selalu
  /// berlabel belum terverifikasi, walau index menyatakan
  /// fingerprint: fingerprint membuktikan kontinuitas repo
  /// pilihan pengguna, bukan kebaikan ekstensi.
  bool get automatic => false;
  bool get verified => false;
  bool get requiresDexGate => true;
  bool get executionAllowed => false;
}

sealed class AniyomiMihonPlanResult {
  const AniyomiMihonPlanResult();
}

class AniyomiMihonPlanOk extends AniyomiMihonPlanResult {
  const AniyomiMihonPlanOk(this.plan);
  final AniyomiMihonInstallPlan plan;
}

class AniyomiMihonPlanBlocked extends AniyomiMihonPlanResult {
  const AniyomiMihonPlanBlocked(this.reason);
  final AniyomiMihonGateBlock reason;
}

/// Rencana hanya lahir dari pilihan eksplisit pengguna atas
/// entri persis ini + pengakuan label belum terverifikasi.
/// Gate profil/NSFW mendahului pencarian entri supaya katalog
/// tidak bocor lewat beda galat pada profil terblokir.
AniyomiMihonPlanResult aniyomiMihonPlanCommunityInstall(
  AniyomiMihonCatalog catalog, {
  required String pkg,
  required AniyomiMihonGateContext context,
  required bool userSelected,
  required bool acknowledgedUnverified,
}) {
  final block = context.profileBlock;
  if (block != null) return AniyomiMihonPlanBlocked(block);
  if (!userSelected) {
    return const AniyomiMihonPlanBlocked(
      AniyomiMihonGateBlock.notUserSelected,
    );
  }
  if (!acknowledgedUnverified) {
    return const AniyomiMihonPlanBlocked(
      AniyomiMihonGateBlock.unverifiedNotAcknowledged,
    );
  }
  final entry = catalog.entryByPackage(pkg);
  if (entry == null) {
    return const AniyomiMihonPlanBlocked(AniyomiMihonGateBlock.entryNotFound);
  }
  if (entry.nsfw && !context.adultToggle18) {
    return const AniyomiMihonPlanBlocked(
      AniyomiMihonGateBlock.nsfwNeedsAdultToggle,
    );
  }
  return AniyomiMihonPlanOk(
    AniyomiMihonInstallPlan(
      ecosystem: catalog.ecosystem,
      pkg: entry.pkg,
      versionName: entry.versionName,
      versionCode: entry.versionCode,
      apkUrl: entry.apkUrl,
      signingKey: entry.signingKey,
      apkHash: entry.apkHash,
      nsfw: entry.nsfw,
    ),
  );
}

final RegExp _pkgPattern = RegExp(
  r'^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$',
);
final RegExp _langPattern = RegExp(r'^([a-z]{2,3}(-[A-Za-z]{2,4})?|all|other)$');
final RegExp _versionPattern = RegExp(r'^[0-9A-Za-z][0-9A-Za-z.+-]*$');
final RegExp _apkPattern = RegExp(r'^[0-9A-Za-z][0-9A-Za-z._+-]*\.apk$');
final RegExp _digitsPattern = RegExp(r'^[0-9]{1,10}$');

const Set<String> _credentialQueryKeys = {
  'token',
  'access_token',
  'api_key',
  'apikey',
  'password',
  'secret',
  'auth',
  'key',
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

bool _closedKeys(Map<String, dynamic> map, Set<String> allowed) =>
    map.keys.every(allowed.contains);

IntegrityField? _hashField(Map<String, dynamic> map) {
  final present = [
    for (final key in const ['sha256', 'hash', 'checksum'])
      if (map.containsKey(key)) IntegrityField.parse(map[key]),
  ];
  if (present.isEmpty) return const IntegrityField.absent();
  if (present.any((field) => field.malformed)) return null;
  final values = present.map((field) => field.value).toSet();
  if (values.length != 1) return null;
  return present.first;
}

int? _versionCode(Object? raw) {
  final int? value = switch (raw) {
    int v => v,
    String s when _digitsPattern.hasMatch(s.trim()) =>
      int.tryParse(s.trim()),
    _ => null,
  };
  if (value == null || value < 1 || value > 0x7fffffff) return null;
  return value;
}

int? _sourceId(Object? raw) {
  final int? value = switch (raw) {
    int v => v,
    String s when RegExp(r'^-?[0-9]{1,19}$').hasMatch(s.trim()) =>
      int.tryParse(s.trim()),
    _ => null,
  };
  if (value == null || value == 0) return null;
  return value;
}

bool? _boolOrNull(Object? raw) => switch (raw) {
      bool b => b,
      int v when v == 0 || v == 1 => v == 1,
      _ => null,
    };

AniyomiMihonContentWarning _legacyWarning(Map<String, dynamic> map) {
  // Hanya 0 eksplisit yang aman; 1 = NSFW; hilang/rusak =
  // unspecified yang tetap NSFW di getter (fail-closed).
  return switch (map['nsfw']) {
    0 => AniyomiMihonContentWarning.safe,
    1 => AniyomiMihonContentWarning.nsfw,
    true => AniyomiMihonContentWarning.nsfw,
    false => AniyomiMihonContentWarning.safe,
    _ => AniyomiMihonContentWarning.unspecified,
  };
}

AniyomiMihonContentWarning _modernWarning(Object? raw) {
  if (raw is int) {
    return switch (raw) {
      1 => AniyomiMihonContentWarning.safe,
      2 => AniyomiMihonContentWarning.mixed,
      3 => AniyomiMihonContentWarning.nsfw,
      _ => AniyomiMihonContentWarning.unspecified,
    };
  }
  if (raw is String) {
    final upper = raw.trim().toUpperCase();
    if (upper.endsWith('SAFE')) return AniyomiMihonContentWarning.safe;
    if (upper.endsWith('MIXED')) return AniyomiMihonContentWarning.mixed;
    if (upper.endsWith('NSFW')) return AniyomiMihonContentWarning.nsfw;
  }
  return AniyomiMihonContentWarning.unspecified;
}

List<AniyomiMihonCatalogSource>? _sources(
  Object? raw, {
  required bool modern,
}) {
  if (raw == null) return const [];
  if (raw is! List || raw.length > aniyomiMihonMaxSourcesPerEntry) {
    return null;
  }
  final sources = <AniyomiMihonCatalogSource>[];
  final seenIds = <int>{};
  for (final item in raw) {
    if (item is! Map<String, dynamic>) return null;
    final allowed = modern
        ? const {'id', 'language', 'name', 'homeUrl'}
        : const {'id', 'lang', 'name', 'baseUrl'};
    if (!_closedKeys(item, allowed)) return null;
    final id = _sourceId(item['id']);
    final lang = item[modern ? 'language' : 'lang'];
    final homeUrl = _cleanUrl(item[modern ? 'homeUrl' : 'baseUrl']);
    if (id == null || !seenIds.add(id)) return null;
    if (lang is! String || !_langPattern.hasMatch(lang)) return null;
    if (!_isCleanDisplayText(item['name'], 120)) return null;
    if (homeUrl == null) return null;
    sources.add(
      AniyomiMihonCatalogSource(
        id: id,
        lang: lang,
        name: (item['name'] as String).trim(),
        homeUrl: homeUrl,
      ),
    );
  }
  return sources;
}

AniyomiMihonCatalogEntry? _legacyEntry(
  Object? raw,
  String repoBaseUrl,
) {
  if (raw is! Map<String, dynamic>) return null;
  if (!_closedKeys(raw, const {
    'name',
    'pkg',
    'apk',
    'lang',
    'code',
    'version',
    'nsfw',
    'sources',
    'signingKey',
    'sha256',
    'hash',
    'checksum',
    'isNovel',
  })) {
    return null;
  }
  final pkg = raw['pkg'];
  final apk = raw['apk'];
  final lang = raw['lang'];
  final version = raw['version'];
  final code = _versionCode(raw['code']);
  final signingKey = IntegrityField.parse(raw['signingKey']);
  final apkHash = _hashField(raw);
  final sources = _sources(raw['sources'], modern: false);
  if (!_isCleanDisplayText(raw['name'], 120)) return null;
  if (pkg is! String || pkg.length > 200 || !_pkgPattern.hasMatch(pkg)) {
    return null;
  }
  if (apk is! String || apk.length > 200 || !_apkPattern.hasMatch(apk)) {
    return null;
  }
  if (lang is! String || !_langPattern.hasMatch(lang)) return null;
  if (version is! String ||
      version.length > 64 ||
      !_versionPattern.hasMatch(version)) {
    return null;
  }
  if (code == null || signingKey.malformed || apkHash == null) return null;
  if (sources == null) return null;
  if (raw.containsKey('isNovel') && _boolOrNull(raw['isNovel']) == null) {
    return null;
  }
  final apkUrl = _cleanUrl('$repoBaseUrl/apk/$apk');
  if (apkUrl == null) return null;
  final iconUrl = _cleanUrl('$repoBaseUrl/icon/$pkg.png');
  return AniyomiMihonCatalogEntry(
    name: (raw['name'] as String).trim(),
    pkg: pkg,
    apkFileName: apk,
    apkUrl: apkUrl,
    iconUrl: iconUrl,
    lang: lang,
    versionName: version,
    versionCode: code,
    contentWarning: _legacyWarning(raw),
    sources: sources,
    signingKey: signingKey,
    apkHash: apkHash,
    isNovel: _boolOrNull(raw['isNovel']),
  );
}

AniyomiMihonCatalogEntry? _modernEntry(
  Object? raw,
  IntegrityField repoSigningKey,
) {
  if (raw is! Map<String, dynamic>) return null;
  if (!_closedKeys(raw, const {
    'name',
    'packageName',
    'versionName',
    'versionCode',
    'contentWarning',
    'isNovel',
    'sources',
    'resources',
    'signingKey',
    'sha256',
    'hash',
    'checksum',
  })) {
    return null;
  }
  final pkg = raw['packageName'];
  final version = raw['versionName'];
  final code = _versionCode(raw['versionCode']);
  final resources = raw['resources'];
  if (resources is! Map<String, dynamic> ||
      !_closedKeys(resources, const {'apkUrl', 'iconUrl'})) {
    return null;
  }
  final apkUrl = _cleanUrl(resources['apkUrl']);
  if (apkUrl == null) return null;
  final apkFileName = Uri.parse(apkUrl).pathSegments.lastOrNull ?? '';
  final entrySigningKey = IntegrityField.parse(raw['signingKey']);
  final apkHash = _hashField(raw);
  final sources = _sources(raw['sources'], modern: true);
  if (!_isCleanDisplayText(raw['name'], 120)) return null;
  if (pkg is! String || pkg.length > 200 || !_pkgPattern.hasMatch(pkg)) {
    return null;
  }
  if (!_apkPattern.hasMatch(apkFileName)) return null;
  if (version is! String ||
      version.length > 64 ||
      !_versionPattern.hasMatch(version)) {
    return null;
  }
  if (code == null || entrySigningKey.malformed || apkHash == null) {
    return null;
  }
  // signingKey entri yang bertentangan dengan level repo
  // adalah identitas ambigu: buang, jangan pilih salah satu.
  if (entrySigningKey.value != null &&
      repoSigningKey.value != null &&
      entrySigningKey.value != repoSigningKey.value) {
    return null;
  }
  if (sources == null) return null;
  if (raw.containsKey('isNovel') && _boolOrNull(raw['isNovel']) == null) {
    return null;
  }
  final distinctLangs =
      sources.map((source) => source.lang).where((l) => l != 'all').toSet();
  final lang = distinctLangs.length == 1 ? distinctLangs.first : 'all';
  return AniyomiMihonCatalogEntry(
    name: (raw['name'] as String).trim(),
    pkg: pkg,
    apkFileName: apkFileName,
    apkUrl: apkUrl,
    iconUrl: _cleanUrl(resources['iconUrl']),
    lang: lang,
    versionName: version,
    versionCode: code,
    contentWarning: _modernWarning(raw['contentWarning']),
    sources: sources,
    signingKey:
        entrySigningKey.value != null ? entrySigningKey : repoSigningKey,
    apkHash: apkHash,
    isNovel: _boolOrNull(raw['isNovel']),
  );
}

String? _repoBase(String raw) {
  var base = raw.trim();
  for (final suffix in const [
    '/index.min.json',
    '/index.json',
    '/index.pb',
  ]) {
    if (base.endsWith(suffix)) {
      base = base.substring(0, base.length - suffix.length);
      break;
    }
  }
  while (base.endsWith('/')) {
    base = base.substring(0, base.length - 1);
  }
  final canonical = hutatsuExtACanonicalHttpsUrl(base);
  if (canonical == null) return null;
  final uri = Uri.parse(canonical);
  if (uri.hasQuery || uri.hasFragment) return null;
  var path = uri.path;
  while (path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }
  return 'https://${uri.authority}$path';
}

/// Parse byte index katalog. Tidak pernah melempar dan tidak
/// pernah menyentuh network/berkas.
AniyomiMihonCatalogResult aniyomiMihonParseCatalog(
  List<int> bytes, {
  required AniyomiMihonEcosystem ecosystem,
  required String repoBaseUrl,
}) {
  if (bytes.length > aniyomiMihonMaxIndexBytes) {
    return const AniyomiMihonCatalogRejected(
      AniyomiMihonCatalogReject.tooLarge,
    );
  }
  final base = _repoBase(repoBaseUrl);
  if (base == null) {
    // Bedakan blacklist dari rusak supaya UI jujur, tanpa
    // pernah menghubungi host-nya.
    // hutatsuExtAIsBlacklistedHost menjawab true juga untuk
    // host tak ternormalisasi (privat/IP); untuk label galat
    // yang jujur, blacklist hanya bila host ternormalisasi
    // memang domain blacklist/subdomainnya.
    final host = (Uri.tryParse(repoBaseUrl.trim())?.host ?? '')
        .toLowerCase()
        .replaceAll('。', '.')
        .replaceAll('．', '.')
        .replaceAll('｡', '.');
    final bare = host.endsWith('.') ? host.substring(0, host.length - 1) : host;
    final blacklisted = bare == 'animeindo.cloud' ||
        bare.endsWith('.animeindo.cloud') ||
        bare == 'myanimeku.com' ||
        bare.endsWith('.myanimeku.com');
    return AniyomiMihonCatalogRejected(
      blacklisted
          ? AniyomiMihonCatalogReject.repoBlacklisted
          : AniyomiMihonCatalogReject.repoUrlInvalid,
    );
  }
  if (hutatsuExtAIsBlacklistedHost(Uri.parse(base).host)) {
    return const AniyomiMihonCatalogRejected(
      AniyomiMihonCatalogReject.repoBlacklisted,
    );
  }
  final String text;
  try {
    text = utf8.decode(bytes);
  } catch (_) {
    return const AniyomiMihonCatalogRejected(
      AniyomiMihonCatalogReject.invalidUtf8,
    );
  }
  final scan = hutatsuPluginScanJsonKeys(text);
  if (scan == HutatsuPluginJsonKeyScan.duplicate) {
    return const AniyomiMihonCatalogRejected(
      AniyomiMihonCatalogReject.duplicateKey,
    );
  }
  if (scan != HutatsuPluginJsonKeyScan.ok) {
    return const AniyomiMihonCatalogRejected(
      AniyomiMihonCatalogReject.malformedJson,
    );
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(text);
  } catch (_) {
    return const AniyomiMihonCatalogRejected(
      AniyomiMihonCatalogReject.malformedJson,
    );
  }

  final List<dynamic> rawEntries;
  final bool modern;
  String? repoName;
  var repoSigningKey = const IntegrityField.absent();
  if (decoded is List) {
    modern = false;
    rawEntries = decoded;
  } else if (decoded is Map<String, dynamic>) {
    modern = true;
    if (!_closedKeys(decoded, const {
      'name',
      'badgeLabel',
      'signingKey',
      'contact',
      'extensionList',
    })) {
      return const AniyomiMihonCatalogRejected(
        AniyomiMihonCatalogReject.schema,
      );
    }
    if (decoded.containsKey('name')) {
      if (!_isCleanDisplayText(decoded['name'], 120)) {
        return const AniyomiMihonCatalogRejected(
          AniyomiMihonCatalogReject.schema,
        );
      }
      repoName = (decoded['name'] as String).trim();
    }
    if (decoded.containsKey('badgeLabel') &&
        !_isCleanDisplayText(decoded['badgeLabel'], 64)) {
      return const AniyomiMihonCatalogRejected(
        AniyomiMihonCatalogReject.schema,
      );
    }
    // contact hanya metadata repo; bentuk bebasnya tidak
    // diteruskan ke mana pun, tetapi tetap dibatasi supaya
    // schema tertutup berarti sesuatu.
    final contact = decoded['contact'];
    if (contact != null &&
        contact is! String &&
        !(contact is Map<String, dynamic> &&
            contact.length <= 8 &&
            contact.values.every((v) => v is String && v.length <= 512))) {
      return const AniyomiMihonCatalogRejected(
        AniyomiMihonCatalogReject.schema,
      );
    }
    if (contact is String && contact.length > 512) {
      return const AniyomiMihonCatalogRejected(
        AniyomiMihonCatalogReject.schema,
      );
    }
    repoSigningKey = IntegrityField.parse(decoded['signingKey']);
    if (repoSigningKey.malformed) {
      return const AniyomiMihonCatalogRejected(
        AniyomiMihonCatalogReject.malformedRepoSigningKey,
      );
    }
    final extensionList = decoded['extensionList'];
    if (extensionList is! Map<String, dynamic> ||
        !_closedKeys(extensionList, const {'extensions'}) ||
        extensionList['extensions'] is! List) {
      return const AniyomiMihonCatalogRejected(
        AniyomiMihonCatalogReject.schema,
      );
    }
    rawEntries = extensionList['extensions'] as List<dynamic>;
  } else {
    return const AniyomiMihonCatalogRejected(
      AniyomiMihonCatalogReject.schema,
    );
  }

  if (rawEntries.length > aniyomiMihonMaxEntries) {
    return const AniyomiMihonCatalogRejected(
      AniyomiMihonCatalogReject.tooManyEntries,
    );
  }
  final entries = <AniyomiMihonCatalogEntry>[];
  final seenPackages = <String>{};
  var dropped = 0;
  var totalSources = 0;
  for (final raw in rawEntries) {
    final entry = modern
        ? _modernEntry(raw, repoSigningKey)
        : _legacyEntry(raw, base);
    if (entry == null) {
      dropped++;
      continue;
    }
    if (!seenPackages.add(entry.pkg)) {
      return const AniyomiMihonCatalogRejected(
        AniyomiMihonCatalogReject.duplicatePackage,
      );
    }
    totalSources += entry.sources.length;
    if (totalSources > aniyomiMihonMaxTotalSources) {
      return const AniyomiMihonCatalogRejected(
        AniyomiMihonCatalogReject.tooManyEntries,
      );
    }
    entries.add(entry);
  }
  return AniyomiMihonCatalogOk(
    AniyomiMihonCatalog(
      ecosystem: ecosystem,
      repoBaseUrl: base,
      repoName: repoName,
      signingKey: repoSigningKey,
      entries: entries,
      droppedCount: dropped,
    ),
  );
}
