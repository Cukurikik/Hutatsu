/// Ekstensi Terkelola 5.3 — adapter katalog komunitas
/// Mangayomi (`index.json`/`anime_index.json`/dst.) dan
/// LNReader (`plugins.min.json`), deklaratif saja.
///
/// Parser lama sengaja longgar demi kompatibilitas:
/// LNReader `LnReaderPluginMeta.fromMap` mengisi field
/// hilang dengan string kosong diam-diam (id/nama/url
/// kosong diterima), tanpa cap ukuran/jumlah, kunci JSON
/// duplikat diterima, field tak dikenal diabaikan, dan
/// tidak ada sinyal NSFW sama sekali. Mangayomi bridge
/// menerima `baseUrl` http, `isNsfw` hilang berarti
/// bersih, field tak dikenal diabaikan, dan host
/// blacklist owner tidak dicek di isi katalog. Untuk
/// jalur Ekstensi Terkelola itu tidak cukup, jadi lapisan
/// ini menambah parser ketat tanpa mengubah permukaan
/// lama: schema tertutup, cap byte/entri/string, kunci
/// duplikat ditolak dari teks mentah, identitas/URL kode
/// ganda menolak SELURUH katalog, NSFW fail-closed
/// (tidak dinyatakan = dewasa), blacklist
/// animeindo.cloud + myanimeku.com di semua URL, dan
/// rencana pasang komunitas yang tidak pernah otomatis
/// dan selalu berlabel belum terverifikasi.
///
/// Lapisan ini tidak mengunduh, memasang, atau
/// menjalankan kode pihak ketiga apa pun; katalog tidak
/// membuktikan kapabilitas apa yang didaftarkan isi
/// berkas kode. Eksekusi tetap di belakang gerbang
/// sandbox/DEX Tahap 4.
///
/// Catatan merge gelombang 4: implementasi 5.3 kedua (box6) hidup
/// berdampingan dengan mangayomi_lnreader_catalog.dart (plum);
/// penyatuan API adalah ronde tersendiri.
library;

import 'dart:convert';

import '../hutatsu_plugin/hutatsu_plugin_gate.dart';
import '../hutatsu_plugin/hutatsu_plugin_strict_json.dart';
import '../hutatsu_plugin/hutatsu_plugin_url.dart';

enum CommunityCatalogEcosystem { mangayomi, lnreader }

enum CommunityCatalogReject {
  tooLarge,
  malformedJson,
  duplicateKeys,
  notArray,
  tooManyEntries,
  repositoryUrlInvalid,
  repositoryBlacklisted,
  duplicateIdentity,
  duplicateCodeUrl,
}

class CommunityCatalogException implements Exception {
  const CommunityCatalogException(this.reject);

  final CommunityCatalogReject reject;

  @override
  String toString() => 'CommunityCatalogException($reject)';
}

enum CommunityContentKind { manga, video, novel }

enum CommunityCodeLanguage { dart, javascript }

/// Satu entri katalog komunitas yang lolos parser ketat.
/// [verified] dan [automatic] selalu false: entri
/// komunitas tidak pernah terpasang otomatis dan selalu
/// ditampilkan dengan label belum terverifikasi.
class CommunityCatalogEntry {
  const CommunityCatalogEntry({
    required this.ecosystem,
    required this.identity,
    required this.name,
    required this.lang,
    required this.version,
    required this.contentKind,
    required this.codeLanguage,
    required this.siteUrl,
    required this.codeUrl,
    required this.iconUrl,
    required this.apiUrl,
    required this.nsfw,
    required this.nsfwDeclared,
    required this.hasCloudflare,
    required this.sha256,
    required this.signer,
  });

  final CommunityCatalogEcosystem ecosystem;

  /// Identitas stabil dalam katalog: Mangayomi
  /// `mg:<itemType>:<sourceCodeLanguage>:<id>`, LNReader
  /// `lnr:<id huruf kecil>`.
  final String identity;
  final String name;

  /// Bahasa ternormalisasi huruf kecil (`pt-BR` →
  /// `pt-br`), `all` untuk sumber multibahasa Mangayomi.
  final String lang;
  final String version;
  final CommunityContentKind contentKind;
  final CommunityCodeLanguage codeLanguage;

  /// URL situs sumber (Mangayomi `baseUrl`, LNReader
  /// `site`), HTTPS kanonik publik bukan blacklist.
  final String siteUrl;

  /// URL berkas kode (Mangayomi `sourceCodeUrl` `.dart`/
  /// `.js`, LNReader `url` `.js`), HTTPS kanonik tanpa
  /// query. Hanya dicatat; tidak diunduh lapisan ini.
  final String codeUrl;
  final String? iconUrl;
  final String? apiUrl;

  /// Fail-closed: true kecuali katalog menyatakan
  /// eksplisit `isNsfw: false`. Ketiadaan flag bukan
  /// klaim bersih.
  final bool nsfw;

  /// Apakah katalog menyatakan flag NSFW sama sekali.
  final bool nsfwDeclared;
  final bool hasCloudflare;

  /// Fingerprint berkas kode bila dinyatakan katalog
  /// (alias hash wajib sepakat); membuktikan kontinuitas
  /// repo pilihan pengguna, bukan kebaikan ekstensi.
  final String? sha256;
  final String? signer;

  bool get verified => false;
  bool get automatic => false;
}

class CommunityCatalog {
  CommunityCatalog({
    required this.ecosystem,
    required this.repositoryUrl,
    required List<CommunityCatalogEntry> entries,
    required this.droppedCount,
  }) : entries = List.unmodifiable(entries);

  final CommunityCatalogEcosystem ecosystem;

  /// URL index repo pilihan pengguna, HTTPS kanonik.
  final String repositoryUrl;
  final List<CommunityCatalogEntry> entries;

  /// Entri rusak yang dibuang parser, dihitung jujur
  /// untuk ditampilkan UI (bukan diklaim utuh).
  final int droppedCount;
}

enum CommunityInstallPlanReject {
  gateBlocked,
  notFound,
  nsfwNeedsAdultToggle,
  explicitChoiceRequired,
  unverifiedLabelNotAcknowledged,
}

class CommunityInstallPlanException implements Exception {
  const CommunityInstallPlanException(this.reject);

  final CommunityInstallPlanReject reject;

  @override
  String toString() => 'CommunityInstallPlanException($reject)';
}

/// Rencana pasang komunitas immutable. Hanya lahir dari
/// pilihan eksplisit pengguna + pengakuan label belum
/// terverifikasi; tidak pernah otomatis, tidak pernah
/// mengizinkan eksekusi, dan tidak mengklaim kapabilitas
/// isi berkas kode.
class CommunityInstallPlan {
  const CommunityInstallPlan({
    required this.ecosystem,
    required this.identity,
    required this.name,
    required this.version,
    required this.codeUrl,
    required this.sha256,
    required this.signer,
  });

  final CommunityCatalogEcosystem ecosystem;
  final String identity;
  final String name;
  final String version;
  final String codeUrl;
  final String? sha256;
  final String? signer;

  bool get automatic => false;
  bool get verified => false;
  bool get executionAllowed => false;
  bool get requiresSandboxGate => true;
  bool get capabilityDeclared => false;
}

const int _maxCatalogBytes = 16 * 1024 * 1024;
const int _maxEntries = 5000;

final RegExp _langPattern = RegExp(r'^[a-z]{2,3}(-[a-z0-9]{2,8})*$');
final RegExp _versionPattern =
    RegExp(r'^\d{1,6}(\.\d{1,6}){0,3}([+-][0-9A-Za-z.-]{1,32})?$');
final RegExp _fingerprintPattern = RegExp(r'^[0-9a-fA-F]{64}$');
final RegExp _lnReaderIdPattern =
    RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$');

bool _isCleanText(String value, int maxLength) {
  if (value.isEmpty || value.length > maxLength) return false;
  if (value != value.trim()) return false;
  for (final unit in value.codeUnits) {
    if (unit < 0x20 || unit == 0x7f) return false;
    // Bidi override/isolate + zero-width: nama tampil
    // tidak boleh menyamar lewat karakter tak terlihat.
    if ((unit >= 0x202a && unit <= 0x202e) ||
        (unit >= 0x2066 && unit <= 0x2069) ||
        unit == 0x200b ||
        unit == 0x200c ||
        unit == 0x200d ||
        unit == 0xfeff) {
      return false;
    }
  }
  return true;
}

bool _claimsOfficial(String name) {
  final lower = name.toLowerCase();
  return lower.contains('hutatsu') &&
      (lower.contains('official') || lower.contains('resmi'));
}

String? _cleanName(Object? value) {
  if (value is! String) return null;
  final name = value.trim();
  if (!_isCleanText(name, 80) || _claimsOfficial(name)) return null;
  return name;
}

String? _cleanLang(Object? value) {
  if (value is! String) return null;
  final lang = value.trim().toLowerCase();
  if (lang == 'all' || lang == 'other') return lang;
  return _langPattern.hasMatch(lang) ? lang : null;
}

String? _cleanVersion(Object? value) {
  if (value is! String) return null;
  final version = value.trim();
  return _versionPattern.hasMatch(version) ? version : null;
}

/// URL HTTPS kanonik publik bukan blacklist, atau null.
/// Peran homepage mengizinkan query non-kredensial
/// (situs/ikon/index); peran entry menolak query apa
/// pun (berkas kode yang kelak diambil seam pemasangan).
String? _canonicalUrl(Object? value, HutatsuPluginUrlRole role) {
  if (value is! String) return null;
  // Index LNReader nyata memakai kurung siku di path
  // berkas kode (`ArNovel[madara].js`); bentuk persen
  // kanoniknya setara dan lolos klasifikasi URL.
  final raw = value
      .trim()
      .replaceAll('[', '%5B')
      .replaceAll(']', '%5D');
  if (raw.isEmpty || raw.length > 2048) return null;
  return hutatsuPluginCanonicalHttpsUrl(raw, role: role);
}

String? _optionalUrl(
  Map<String, dynamic> entry,
  String field,
  HutatsuPluginUrlRole role, {
  required bool Function() markInvalid,
}) {
  final value = entry[field];
  if (value == null || value == '') return null;
  final url = _canonicalUrl(value, role);
  if (url == null) markInvalid();
  return url;
}

/// Fingerprint dari alias hash yang dinyatakan; alias
/// ganda wajib sepakat, bentuk rusak membuang entri.
({String? value, bool valid}) _fingerprint(
  Map<String, dynamic> entry,
  List<String> aliases,
) {
  String? found;
  for (final alias in aliases) {
    final value = entry[alias];
    if (value == null) continue;
    if (value is! String || !_fingerprintPattern.hasMatch(value.trim())) {
      return (value: null, valid: false);
    }
    final normalized = value.trim().toLowerCase();
    if (found != null && found != normalized) {
      return (value: null, valid: false);
    }
    found = normalized;
  }
  return (value: found, valid: true);
}

({bool nsfw, bool declared, bool valid}) _nsfwFlag(
  Map<String, dynamic> entry,
) {
  final value = entry['isNsfw'] ?? entry['nsfw'];
  if (entry.containsKey('isNsfw') &&
      entry.containsKey('nsfw') &&
      entry['isNsfw'] != entry['nsfw']) {
    return (nsfw: true, declared: true, valid: false);
  }
  if (value == null) return (nsfw: true, declared: false, valid: true);
  if (value is! bool) return (nsfw: true, declared: true, valid: false);
  return (nsfw: value, declared: true, valid: true);
}

bool _optionalBool(Map<String, dynamic> entry, String field) =>
    entry[field] == true;

bool _boolFieldsValid(Map<String, dynamic> entry, List<String> fields) {
  for (final field in fields) {
    final value = entry[field];
    if (value != null && value is! bool) return false;
  }
  return true;
}

bool _optionalTextValid(
  Map<String, dynamic> entry,
  Map<String, int> fields,
) {
  for (final field in fields.entries) {
    final value = entry[field.key];
    if (value == null || value == '') continue;
    if (value is! String || !_isCleanText(value.trim(), field.value)) {
      return false;
    }
  }
  return true;
}

List<dynamic> _decodeCatalogArray(List<int> bytes) {
  if (bytes.length > _maxCatalogBytes) {
    throw const CommunityCatalogException(
      CommunityCatalogReject.tooLarge,
    );
  }
  final String raw;
  try {
    raw = utf8.decode(bytes);
  } on FormatException {
    throw const CommunityCatalogException(
      CommunityCatalogReject.malformedJson,
    );
  }
  final scan = hutatsuPluginScanJsonKeys(raw);
  if (scan == HutatsuPluginJsonKeyScan.duplicate) {
    throw const CommunityCatalogException(
      CommunityCatalogReject.duplicateKeys,
    );
  }
  if (scan != HutatsuPluginJsonKeyScan.ok) {
    throw const CommunityCatalogException(
      CommunityCatalogReject.malformedJson,
    );
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    throw const CommunityCatalogException(
      CommunityCatalogReject.malformedJson,
    );
  }
  if (decoded is! List) {
    throw const CommunityCatalogException(
      CommunityCatalogReject.notArray,
    );
  }
  if (decoded.length > _maxEntries) {
    throw const CommunityCatalogException(
      CommunityCatalogReject.tooManyEntries,
    );
  }
  return decoded;
}

String _repositoryCanonical(String repositoryUrl) {
  final raw = repositoryUrl.trim();
  final urlClass = hutatsuPluginClassifyUrl(
    raw,
    role: HutatsuPluginUrlRole.homepage,
  );
  if (urlClass == HutatsuPluginUrlClass.blacklistedHost) {
    throw const CommunityCatalogException(
      CommunityCatalogReject.repositoryBlacklisted,
    );
  }
  final canonical = hutatsuPluginCanonicalHttpsUrl(
    raw,
    role: HutatsuPluginUrlRole.homepage,
  );
  if (canonical == null) {
    throw const CommunityCatalogException(
      CommunityCatalogReject.repositoryUrlInvalid,
    );
  }
  return canonical;
}

CommunityCatalog _finishCatalog(
  CommunityCatalogEcosystem ecosystem,
  String repositoryUrl,
  List<CommunityCatalogEntry> entries,
  int droppedCount,
) {
  final codeUrls = <String>{};
  for (final entry in entries) {
    if (!codeUrls.add(entry.codeUrl)) {
      throw const CommunityCatalogException(
        CommunityCatalogReject.duplicateCodeUrl,
      );
    }
  }
  return CommunityCatalog(
    ecosystem: ecosystem,
    repositoryUrl: repositoryUrl,
    entries: entries,
    droppedCount: droppedCount,
  );
}

const Set<String> _mangayomiKeys = {
  'id',
  'name',
  'baseUrl',
  'sourceCodeUrl',
  'version',
  'itemType',
  'sourceCodeLanguage',
  'lang',
  'iconUrl',
  'apiUrl',
  'isNsfw',
  'nsfw',
  'hasCloudflare',
  'isFullData',
  'dateFormat',
  'dateFormatLocale',
  'additionalParams',
  'notes',
  'appMinVerReq',
  'sha256',
  'fileHash',
  'hash',
  'checksum',
  'signingKey',
  'signer',
};

CommunityCatalogEntry? _mangayomiEntry(Map<String, dynamic> entry) {
  if (!entry.keys.every(_mangayomiKeys.contains)) return null;
  final id = entry['id'];
  final itemType = entry['itemType'];
  final codeLanguage = entry['sourceCodeLanguage'];
  if (id is! int || id <= 0 || id > 9007199254740991) return null;
  if (itemType is! int || itemType < 0 || itemType > 2) return null;
  if (codeLanguage is! int || codeLanguage < 0 || codeLanguage > 1) {
    return null;
  }
  final name = _cleanName(entry['name']);
  final lang = _cleanLang(entry['lang']);
  final version = _cleanVersion(entry['version']);
  final siteUrl = _canonicalUrl(
    entry['baseUrl'],
    HutatsuPluginUrlRole.homepage,
  );
  final codeUrl = _canonicalUrl(
    entry['sourceCodeUrl'],
    HutatsuPluginUrlRole.entryOrArtifact,
  );
  if (name == null ||
      lang == null ||
      version == null ||
      siteUrl == null ||
      codeUrl == null) {
    return null;
  }
  // Ekstensi berkas kode wajib cocok bahasa yang
  // dinyatakan: .dart untuk Dart, .js untuk JavaScript.
  final codePath = Uri.parse(codeUrl).path.toLowerCase();
  final expectedExtension = codeLanguage == 0 ? '.dart' : '.js';
  if (!codePath.endsWith(expectedExtension)) return null;
  var invalid = false;
  final iconUrl = _optionalUrl(
    entry,
    'iconUrl',
    HutatsuPluginUrlRole.homepage,
    markInvalid: () => invalid = true,
  );
  final apiUrl = _optionalUrl(
    entry,
    'apiUrl',
    HutatsuPluginUrlRole.homepage,
    markInvalid: () => invalid = true,
  );
  if (invalid) return null;
  if (!_boolFieldsValid(entry, const [
    'hasCloudflare',
    'isFullData',
  ])) {
    return null;
  }
  if (!_optionalTextValid(entry, const {
    'dateFormat': 64,
    'dateFormatLocale': 32,
    'additionalParams': 512,
    'notes': 512,
  })) {
    return null;
  }
  final minApp = entry['appMinVerReq'];
  if (minApp != null &&
      minApp != '' &&
      _cleanVersion(minApp) == null) {
    return null;
  }
  final nsfw = _nsfwFlag(entry);
  if (!nsfw.valid) return null;
  final hash = _fingerprint(entry, const [
    'sha256',
    'fileHash',
    'hash',
    'checksum',
  ]);
  final signer = _fingerprint(entry, const ['signingKey', 'signer']);
  if (!hash.valid || !signer.valid) return null;
  return CommunityCatalogEntry(
    ecosystem: CommunityCatalogEcosystem.mangayomi,
    identity: 'mg:$itemType:$codeLanguage:$id',
    name: name,
    lang: lang,
    version: version,
    contentKind: CommunityContentKind.values[itemType],
    codeLanguage: CommunityCodeLanguage.values[codeLanguage],
    siteUrl: siteUrl,
    codeUrl: codeUrl,
    iconUrl: iconUrl,
    apiUrl: apiUrl,
    nsfw: nsfw.nsfw,
    nsfwDeclared: nsfw.declared,
    hasCloudflare: _optionalBool(entry, 'hasCloudflare'),
    sha256: hash.value,
    signer: signer.value,
  );
}

/// Parser ketat index Mangayomi. Entri rusak dibuang +
/// [CommunityCatalog.droppedCount]; identitas ganda yang
/// konflik atau URL kode ganda menolak seluruh katalog.
/// Satu id multibahasa yang sama persis kecuali `lang`
/// digabung menjadi `lang: all` (pola repo nyata),
/// bukan ditolak.
CommunityCatalog parseMangayomiCatalog(
  List<int> bytes, {
  required String repositoryUrl,
}) {
  final repository = _repositoryCanonical(repositoryUrl);
  final decoded = _decodeCatalogArray(bytes);
  final byIdentity = <String, CommunityCatalogEntry>{};
  var dropped = 0;
  for (final item in decoded) {
    if (item is! Map<String, dynamic>) {
      dropped++;
      continue;
    }
    final entry = _mangayomiEntry(item);
    if (entry == null) {
      dropped++;
      continue;
    }
    final existing = byIdentity[entry.identity];
    if (existing == null) {
      byIdentity[entry.identity] = entry;
      continue;
    }
    if (_sameExceptLang(existing, entry)) {
      byIdentity[entry.identity] = _withLangAll(existing);
      continue;
    }
    throw const CommunityCatalogException(
      CommunityCatalogReject.duplicateIdentity,
    );
  }
  return _finishCatalog(
    CommunityCatalogEcosystem.mangayomi,
    repository,
    byIdentity.values.toList(),
    dropped,
  );
}

bool _sameExceptLang(
  CommunityCatalogEntry a,
  CommunityCatalogEntry b,
) =>
    a.name == b.name &&
    a.version == b.version &&
    a.contentKind == b.contentKind &&
    a.codeLanguage == b.codeLanguage &&
    a.siteUrl == b.siteUrl &&
    a.codeUrl == b.codeUrl &&
    a.iconUrl == b.iconUrl &&
    a.apiUrl == b.apiUrl &&
    a.nsfw == b.nsfw &&
    a.nsfwDeclared == b.nsfwDeclared &&
    a.hasCloudflare == b.hasCloudflare &&
    a.sha256 == b.sha256 &&
    a.signer == b.signer;

CommunityCatalogEntry _withLangAll(CommunityCatalogEntry entry) =>
    CommunityCatalogEntry(
      ecosystem: entry.ecosystem,
      identity: entry.identity,
      name: entry.name,
      lang: 'all',
      version: entry.version,
      contentKind: entry.contentKind,
      codeLanguage: entry.codeLanguage,
      siteUrl: entry.siteUrl,
      codeUrl: entry.codeUrl,
      iconUrl: entry.iconUrl,
      apiUrl: entry.apiUrl,
      nsfw: entry.nsfw,
      nsfwDeclared: entry.nsfwDeclared,
      hasCloudflare: entry.hasCloudflare,
      sha256: entry.sha256,
      signer: entry.signer,
    );

const Set<String> _lnReaderKeys = {
  'id',
  'name',
  'site',
  'lang',
  'version',
  'url',
  'iconUrl',
  'isNsfw',
  'nsfw',
  'sha256',
  'fileHash',
  'hash',
  'checksum',
  'signingKey',
  'signer',
};

CommunityCatalogEntry? _lnReaderEntry(Map<String, dynamic> entry) {
  if (!entry.keys.every(_lnReaderKeys.contains)) return null;
  final id = entry['id'];
  if (id is! String || !_lnReaderIdPattern.hasMatch(id.trim())) {
    return null;
  }
  final name = _cleanName(entry['name']);
  // `lang` LNReader adalah nama tampil bahasa
  // (English/العربية/中文), bukan kode ISO.
  final langRaw = entry['lang'];
  final lang = langRaw is String && _isCleanText(langRaw.trim(), 64)
      ? langRaw.trim()
      : null;
  final version = _cleanVersion(entry['version']);
  final siteUrl = _canonicalUrl(
    entry['site'],
    HutatsuPluginUrlRole.homepage,
  );
  final codeUrl = _canonicalUrl(
    entry['url'],
    HutatsuPluginUrlRole.entryOrArtifact,
  );
  if (name == null ||
      lang == null ||
      version == null ||
      siteUrl == null ||
      codeUrl == null) {
    return null;
  }
  if (!Uri.parse(codeUrl).path.toLowerCase().endsWith('.js')) {
    return null;
  }
  var invalid = false;
  final iconUrl = _optionalUrl(
    entry,
    'iconUrl',
    HutatsuPluginUrlRole.homepage,
    markInvalid: () => invalid = true,
  );
  if (invalid) return null;
  final nsfw = _nsfwFlag(entry);
  if (!nsfw.valid) return null;
  final hash = _fingerprint(entry, const [
    'sha256',
    'fileHash',
    'hash',
    'checksum',
  ]);
  final signer = _fingerprint(entry, const ['signingKey', 'signer']);
  if (!hash.valid || !signer.valid) return null;
  return CommunityCatalogEntry(
    ecosystem: CommunityCatalogEcosystem.lnreader,
    identity: 'lnr:${id.trim().toLowerCase()}',
    name: name,
    lang: lang,
    version: version,
    contentKind: CommunityContentKind.novel,
    codeLanguage: CommunityCodeLanguage.javascript,
    siteUrl: siteUrl,
    codeUrl: codeUrl,
    iconUrl: iconUrl,
    apiUrl: null,
    nsfw: nsfw.nsfw,
    nsfwDeclared: nsfw.declared,
    hasCloudflare: false,
    sha256: hash.value,
    signer: signer.value,
  );
}

/// Parser ketat `plugins.min.json` LNReader. Katalog
/// nyata tidak membawa flag NSFW, jadi entri tanpa
/// pernyataan eksplisit diperlakukan dewasa
/// (fail-closed) dan hanya tampil dengan toggle 18+.
CommunityCatalog parseLnReaderCatalog(
  List<int> bytes, {
  required String repositoryUrl,
}) {
  final repository = _repositoryCanonical(repositoryUrl);
  final decoded = _decodeCatalogArray(bytes);
  final byIdentity = <String, CommunityCatalogEntry>{};
  var dropped = 0;
  for (final item in decoded) {
    if (item is! Map<String, dynamic>) {
      dropped++;
      continue;
    }
    final entry = _lnReaderEntry(item);
    if (entry == null) {
      dropped++;
      continue;
    }
    if (byIdentity.containsKey(entry.identity)) {
      throw const CommunityCatalogException(
        CommunityCatalogReject.duplicateIdentity,
      );
    }
    byIdentity[entry.identity] = entry;
  }
  return _finishCatalog(
    CommunityCatalogEcosystem.lnreader,
    repository,
    byIdentity.values.toList(),
    dropped,
  );
}

/// Gabungan beberapa index ekosistem yang sama (mis.
/// `index.json` + `anime_index.json` repo Mangayomi
/// yang sama). Identitas/URL kode ganda antar-index
/// menolak gabungan; `droppedCount` dijumlah jujur.
CommunityCatalog mergeCommunityCatalogs(
  List<CommunityCatalog> catalogs,
) {
  if (catalogs.isEmpty) {
    throw ArgumentError('catalogs must not be empty');
  }
  final ecosystem = catalogs.first.ecosystem;
  final identities = <String>{};
  final entries = <CommunityCatalogEntry>[];
  var dropped = 0;
  for (final catalog in catalogs) {
    if (catalog.ecosystem != ecosystem) {
      throw ArgumentError('catalogs must share one ecosystem');
    }
    dropped += catalog.droppedCount;
    for (final entry in catalog.entries) {
      if (!identities.add(entry.identity)) {
        throw const CommunityCatalogException(
          CommunityCatalogReject.duplicateIdentity,
        );
      }
      entries.add(entry);
    }
  }
  return _finishCatalog(
    ecosystem,
    catalogs.first.repositoryUrl,
    entries,
    dropped,
  );
}

bool _gateBlocked(HutatsuPluginGateContext context) =>
    !context.identityLoaded || context.isKids || context.isIncognito;

/// Entri yang terlihat profil ini. Identitas belum
/// termuat/Kids/incognito tidak melihat apa pun;
/// entri dewasa hanya dengan toggle 18+.
List<CommunityCatalogEntry> visibleCommunityEntries(
  CommunityCatalog catalog,
  HutatsuPluginGateContext context,
) {
  if (_gateBlocked(context)) return const [];
  return List.unmodifiable([
    for (final entry in catalog.entries)
      if (!entry.nsfw || context.adultToggle18) entry,
  ]);
}

/// Rencana pasang komunitas dari pilihan eksplisit
/// pengguna. Gate profil diperiksa sebelum pencarian
/// entri, sehingga Kids/incognito/identitas belum
/// termuat tidak bisa membedakan ada/tidaknya entri.
CommunityInstallPlan planCommunityInstall(
  CommunityCatalog catalog,
  String identity,
  HutatsuPluginGateContext context, {
  required bool explicitUserChoice,
  required bool unverifiedLabelAcknowledged,
}) {
  if (_gateBlocked(context)) {
    throw const CommunityInstallPlanException(
      CommunityInstallPlanReject.gateBlocked,
    );
  }
  CommunityCatalogEntry? found;
  for (final entry in catalog.entries) {
    if (entry.identity == identity) {
      found = entry;
      break;
    }
  }
  if (found == null) {
    throw const CommunityInstallPlanException(
      CommunityInstallPlanReject.notFound,
    );
  }
  if (found.nsfw && !context.adultToggle18) {
    throw const CommunityInstallPlanException(
      CommunityInstallPlanReject.nsfwNeedsAdultToggle,
    );
  }
  if (!explicitUserChoice) {
    throw const CommunityInstallPlanException(
      CommunityInstallPlanReject.explicitChoiceRequired,
    );
  }
  if (!unverifiedLabelAcknowledged) {
    throw const CommunityInstallPlanException(
      CommunityInstallPlanReject.unverifiedLabelNotAcknowledged,
    );
  }
  return CommunityInstallPlan(
    ecosystem: found.ecosystem,
    identity: found.identity,
    name: found.name,
    version: found.version,
    codeUrl: found.codeUrl,
    sha256: found.sha256,
    signer: found.signer,
  );
}
