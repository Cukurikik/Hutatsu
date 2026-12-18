/// Ekstensi Terkelola 5.4 — adapter katalog komunitas
/// Shosetsu (`index.json` repo direktori statis:
/// `libraries`/`scripts`/`styles`), deklaratif saja.
///
/// Shosetsu belum punya parser katalog di jalur
/// Ekstensi Terkelola (audit klaster B: format baru +
/// runtime Lua baru). Ronde ini hanya lapisan katalog
/// ketat mengikuti pola adapter Mangayomi/LNReader 5.3:
/// schema tertutup, cap byte sebelum decode, kunci JSON
/// duplikat ditolak dari teks mentah, identitas/URL kode
/// ganda menolak SELURUH katalog, entri rusak dibuang +
/// hitungan jujur, URL HTTPS kanonik tanpa
/// traversal/kredensial, blacklist animeindo.cloud +
/// myanimeku.com di semua URL, NSFW fail-closed (tanpa
/// sinyal eksplisit = dewasa), dan rencana pasang
/// komunitas immutable yang tidak pernah otomatis dan
/// selalu berlabel belum terverifikasi.
///
/// Bentuk kawat mengikuti audit klaster B + guide repo
/// Shosetsu: repo adalah direktori statis (`icons/`,
/// `lib/`, `src/`, `index.json`), skrip Lua diunduh
/// kelak dari `src/<lang>/<fileName>.lua`, library
/// bersama dari `lib/<name>.lua` (atau `url` eksternal
/// HTTPS + `hash` SHA-256), dan `md5` skrip bersifat
/// opsional/boleh kosong menurut guide — jadi md5 yang
/// dinyatakan hanya dicatat apa adanya dan tidak pernah
/// diklaim bukti integritas kuat.
///
/// Lapisan ini tidak mengunduh, memasang, atau
/// menjalankan kode Lua pihak ketiga apa pun; katalog
/// tidak membuktikan kapabilitas isi berkas skrip.
/// Eksekusi tetap di belakang gerbang sandbox Tahap 4.
library;

import 'dart:convert';

import '../hutatsu_plugin/hutatsu_plugin_gate.dart';
import '../hutatsu_plugin/hutatsu_plugin_strict_json.dart';
import '../hutatsu_plugin/hutatsu_plugin_url.dart';

enum ShosetsuCatalogReject {
  tooLarge,
  malformedJson,
  duplicateKeys,
  notObject,
  unknownTopLevelKeys,
  tooManyEntries,
  repositoryUrlInvalid,
  repositoryBlacklisted,
  duplicateIdentity,
  duplicateCodeUrl,
  duplicateLibrary,
}

class ShosetsuCatalogException implements Exception {
  const ShosetsuCatalogException(this.reject);

  final ShosetsuCatalogReject reject;

  @override
  String toString() => 'ShosetsuCatalogException($reject)';
}

/// Library bersama Shosetsu (`lib/<name>.lua` atau URL
/// eksternal). Hanya dicatat; tidak diunduh lapisan ini.
class ShosetsuLibrary {
  const ShosetsuLibrary({
    required this.name,
    required this.version,
    required this.url,
    required this.sha256,
    required this.external,
  });

  final String name;
  final String version;

  /// URL berkas Lua library, HTTPS kanonik tanpa query.
  final String url;

  /// Fingerprint SHA-256 bila dinyatakan katalog;
  /// membuktikan kontinuitas repo pilihan pengguna,
  /// bukan kebaikan library.
  final String? sha256;

  /// True bila `url` eksternal dinyatakan katalog,
  /// false bila diturunkan dari `lib/` repo sendiri.
  final bool external;
}

/// Satu entri skrip katalog Shosetsu yang lolos parser
/// ketat. [verified] dan [automatic] selalu false:
/// entri komunitas tidak pernah terpasang otomatis dan
/// selalu ditampilkan dengan label belum terverifikasi.
class ShosetsuCatalogEntry {
  ShosetsuCatalogEntry({
    required this.identity,
    required this.id,
    required this.name,
    required this.lang,
    required this.version,
    required this.libVersion,
    required this.fileName,
    required this.codeUrl,
    required this.iconUrl,
    required this.author,
    required this.nsfw,
    required this.nsfwDeclared,
    required this.declaredMd5,
    required this.sha256,
    required List<String> dependencies,
    required this.dependenciesDeclared,
  }) : dependencies = List.unmodifiable(dependencies);

  /// Identitas stabil dalam satu repo: `sho:<id>`.
  /// Id Shosetsu hanya unik di dalam repo-nya, jadi
  /// identitas wajib dipasangkan dengan
  /// [ShosetsuCatalog.repositoryUrl] oleh pemakai.
  final String identity;
  final int id;
  final String name;

  /// Bahasa ternormalisasi huruf kecil (`pt-BR` →
  /// `pt-br`), `all`/`other` untuk folder khusus.
  final String lang;
  final String version;

  /// `libVer` yang dinyatakan katalog, atau null bila
  /// tidak dinyatakan (bukan klaim kompatibilitas).
  final String? libVersion;

  /// Nama berkas dasar tanpa ekstensi; berkas skrip
  /// adalah `src/<lang>/<fileName>.lua` di repo.
  final String fileName;

  /// URL berkas Lua turunan repo, HTTPS kanonik tanpa
  /// query. Hanya dicatat; tidak diunduh lapisan ini.
  final String codeUrl;
  final String? iconUrl;
  final String? author;

  /// Fail-closed: true kecuali katalog menyatakan
  /// eksplisit `isNsfw: false`/`nsfw: false`. Katalog
  /// Shosetsu umumnya tanpa flag, jadi ketiadaannya
  /// bukan klaim bersih.
  final bool nsfw;

  /// Apakah katalog menyatakan flag NSFW sama sekali.
  final bool nsfwDeclared;

  /// `md5` apa adanya bila dinyatakan (32 hex huruf
  /// kecil). MD5 lemah dan opsional di format Shosetsu:
  /// ini bukan bukti integritas, hanya kontinuitas
  /// kasar terhadap repo pilihan pengguna.
  final String? declaredMd5;

  /// Fingerprint SHA-256 bila dinyatakan katalog.
  final String? sha256;

  /// Nama library dependensi yang dinyatakan katalog
  /// (`dep`) dan terverifikasi ada di `libraries`.
  final List<String> dependencies;

  /// Apakah katalog menyatakan `dep` sama sekali.
  /// Header berkas Lua bisa menyatakan dependensi lain;
  /// katalog tidak membuktikannya.
  final bool dependenciesDeclared;

  bool get verified => false;
  bool get automatic => false;
}

class ShosetsuCatalog {
  ShosetsuCatalog({
    required this.repositoryUrl,
    required List<ShosetsuCatalogEntry> entries,
    required List<ShosetsuLibrary> libraries,
    required List<String> styleNames,
    required this.droppedCount,
    required this.droppedLibraryCount,
    required this.droppedStyleCount,
  }) : entries = List.unmodifiable(entries),
       libraries = List.unmodifiable(libraries),
       styleNames = List.unmodifiable(styleNames);

  /// URL dasar repo direktori pilihan pengguna, HTTPS
  /// kanonik berakhiran `/`.
  final String repositoryUrl;
  final List<ShosetsuCatalogEntry> entries;
  final List<ShosetsuLibrary> libraries;

  /// Nama style yang dinyatakan katalog; style tidak
  /// ikut rencana pasang ronde ini.
  final List<String> styleNames;

  /// Entri skrip rusak yang dibuang parser, dihitung
  /// jujur untuk ditampilkan UI (bukan diklaim utuh).
  final int droppedCount;
  final int droppedLibraryCount;
  final int droppedStyleCount;
}

enum ShosetsuInstallPlanReject {
  gateBlocked,
  notFound,
  nsfwNeedsAdultToggle,
  explicitChoiceRequired,
  unverifiedLabelNotAcknowledged,
}

class ShosetsuInstallPlanException implements Exception {
  const ShosetsuInstallPlanException(this.reject);

  final ShosetsuInstallPlanReject reject;

  @override
  String toString() => 'ShosetsuInstallPlanException($reject)';
}

/// Rencana pasang komunitas immutable. Hanya lahir dari
/// pilihan eksplisit pengguna + pengakuan label belum
/// terverifikasi; tidak pernah otomatis, tidak pernah
/// mengizinkan eksekusi, dan tidak mengklaim kapabilitas
/// isi berkas Lua.
class ShosetsuInstallPlan {
  ShosetsuInstallPlan({
    required this.repositoryUrl,
    required this.identity,
    required this.name,
    required this.version,
    required this.codeUrl,
    required this.declaredMd5,
    required this.sha256,
    required List<ShosetsuLibrary> libraries,
  }) : libraries = List.unmodifiable(libraries);

  final String repositoryUrl;
  final String identity;
  final String name;
  final String version;
  final String codeUrl;
  final String? declaredMd5;
  final String? sha256;

  /// Library dependensi terdeklarasi yang ikut rencana;
  /// seam pemasangan wajib menegakkan gerbang sandbox
  /// atas skrip + library ini sebelum kode apa pun
  /// dijalankan.
  final List<ShosetsuLibrary> libraries;

  bool get automatic => false;
  bool get verified => false;
  bool get executionAllowed => false;
  bool get requiresSandboxGate => true;
  bool get capabilityDeclared => false;

  /// True bila satu-satunya sinyal integritas katalog
  /// adalah md5 lemah (atau tidak ada sama sekali).
  bool get integrityIsWeakOrAbsent => sha256 == null;
}

const int _maxCatalogBytes = 16 * 1024 * 1024;
const int _maxScripts = 5000;
const int _maxLibraries = 1000;
const int _maxStyles = 1000;
const int _maxDependencies = 32;

final RegExp _langPattern = RegExp(r'^[a-z]{2,3}(-[a-z0-9]{2,8})*$');
final RegExp _versionPattern =
    RegExp(r'^\d{1,6}(\.\d{1,6}){0,3}([+-][0-9A-Za-z.-]{1,32})?$');
final RegExp _fingerprintPattern = RegExp(r'^[0-9a-fA-F]{64}$');
final RegExp _md5Pattern = RegExp(r'^[0-9a-fA-F]{32}$');
final RegExp _numericIdPattern = RegExp(r'^[0-9]{1,16}$');
final RegExp _fileNamePattern =
    RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$');
final RegExp _libraryNamePattern =
    RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$');
final RegExp _relativeIconPattern = RegExp(
  r'^[A-Za-z0-9._~-]+(/[A-Za-z0-9._~-]+)*'
  r'\.(png|jpg|jpeg|webp|gif|ico)$',
);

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
String? _canonicalUrl(Object? value, HutatsuPluginUrlRole role) {
  if (value is! String) return null;
  final raw = value.trim();
  if (raw.isEmpty || raw.length > 2048) return null;
  return hutatsuPluginCanonicalHttpsUrl(raw, role: role);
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
    if (value == null || value == '') continue;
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

/// URL dasar repo direktori kanonik berakhiran `/`.
/// Query/fragmen ditolak (dasar join path tidak boleh
/// membawa query), berkas `.json` ditolak (itu index,
/// bukan direktori repo), blacklist dibedakan jujur.
String _repositoryBase(String repositoryUrl) {
  final raw = repositoryUrl.trim();
  final urlClass = hutatsuPluginClassifyUrl(
    raw,
    role: HutatsuPluginUrlRole.homepage,
  );
  if (urlClass == HutatsuPluginUrlClass.blacklistedHost) {
    throw const ShosetsuCatalogException(
      ShosetsuCatalogReject.repositoryBlacklisted,
    );
  }
  final canonical = hutatsuPluginCanonicalHttpsUrl(
    raw,
    role: HutatsuPluginUrlRole.homepage,
  );
  if (canonical == null) {
    throw const ShosetsuCatalogException(
      ShosetsuCatalogReject.repositoryUrlInvalid,
    );
  }
  final parsed = Uri.parse(canonical);
  if (parsed.hasQuery ||
      parsed.path.toLowerCase().endsWith('.json')) {
    throw const ShosetsuCatalogException(
      ShosetsuCatalogReject.repositoryUrlInvalid,
    );
  }
  return canonical.endsWith('/') ? canonical : '$canonical/';
}

/// URL turunan repo (`src/...`, `lib/...`, ikon relatif)
/// yang sudah lolos peran entry/homepage + blacklist,
/// atau null. Segmen turunan sudah divalidasi pola
/// ketat sebelum join, jadi tidak ada traversal.
String? _derivedUrl(
  String repositoryBase,
  String relativePath,
  HutatsuPluginUrlRole role,
) =>
    hutatsuPluginCanonicalHttpsUrl(
      '$repositoryBase$relativePath',
      role: role,
    );

Map<String, dynamic> _decodeCatalogObject(List<int> bytes) {
  if (bytes.length > _maxCatalogBytes) {
    throw const ShosetsuCatalogException(
      ShosetsuCatalogReject.tooLarge,
    );
  }
  final String raw;
  try {
    raw = utf8.decode(bytes);
  } on FormatException {
    throw const ShosetsuCatalogException(
      ShosetsuCatalogReject.malformedJson,
    );
  }
  final scan = hutatsuPluginScanJsonKeys(raw);
  if (scan == HutatsuPluginJsonKeyScan.duplicate) {
    throw const ShosetsuCatalogException(
      ShosetsuCatalogReject.duplicateKeys,
    );
  }
  if (scan != HutatsuPluginJsonKeyScan.ok) {
    throw const ShosetsuCatalogException(
      ShosetsuCatalogReject.malformedJson,
    );
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    throw const ShosetsuCatalogException(
      ShosetsuCatalogReject.malformedJson,
    );
  }
  if (decoded is! Map<String, dynamic>) {
    throw const ShosetsuCatalogException(
      ShosetsuCatalogReject.notObject,
    );
  }
  return decoded;
}

const Set<String> _topLevelKeys = {'libraries', 'scripts', 'styles'};

List<dynamic> _sectionList(
  Map<String, dynamic> catalog,
  String key, {
  required bool required,
  required int maxEntries,
}) {
  final value = catalog[key];
  if (value == null) {
    if (required) {
      throw const ShosetsuCatalogException(
        ShosetsuCatalogReject.malformedJson,
      );
    }
    return const [];
  }
  if (value is! List) {
    throw const ShosetsuCatalogException(
      ShosetsuCatalogReject.malformedJson,
    );
  }
  if (value.length > maxEntries) {
    throw const ShosetsuCatalogException(
      ShosetsuCatalogReject.tooManyEntries,
    );
  }
  return value;
}

const Set<String> _libraryKeys = {
  'name',
  'version',
  'url',
  'hash',
  'sha256',
};

ShosetsuLibrary? _libraryEntry(
  Map<String, dynamic> entry,
  String repositoryBase,
) {
  if (!entry.keys.every(_libraryKeys.contains)) return null;
  final rawName = entry['name'];
  if (rawName is! String) return null;
  final name = rawName.trim();
  if (!_libraryNamePattern.hasMatch(name) ||
      name.contains('..') ||
      name.endsWith('.')) {
    return null;
  }
  final version = _cleanVersion(entry['version']);
  if (version == null) return null;
  final hash = _fingerprint(entry, const ['hash', 'sha256']);
  if (!hash.valid) return null;
  final rawUrl = entry['url'];
  final String? url;
  final bool external;
  if (rawUrl == null || rawUrl == '') {
    url = _derivedUrl(
      repositoryBase,
      'lib/$name.lua',
      HutatsuPluginUrlRole.entryOrArtifact,
    );
    external = false;
  } else {
    url = _canonicalUrl(rawUrl, HutatsuPluginUrlRole.entryOrArtifact);
    external = true;
    if (url != null &&
        !Uri.parse(url).path.toLowerCase().endsWith('.lua')) {
      return null;
    }
  }
  if (url == null) return null;
  return ShosetsuLibrary(
    name: name,
    version: version,
    url: url,
    sha256: hash.value,
    external: external,
  );
}

const Set<String> _styleKeys = {'name', 'version'};

String? _styleEntry(Map<String, dynamic> entry) {
  if (!entry.keys.every(_styleKeys.contains)) return null;
  final name = _cleanName(entry['name']);
  if (name == null) return null;
  final version = entry['version'];
  if (version != null &&
      version != '' &&
      _cleanVersion(version) == null) {
    return null;
  }
  return name;
}

const Set<String> _scriptKeys = {
  'name',
  'fileName',
  'imageURL',
  'id',
  'lang',
  'ver',
  'libVer',
  'md5',
  'sha256',
  'isNsfw',
  'nsfw',
  'author',
  'dep',
};

int? _scriptId(Object? value) {
  final int? id;
  if (value is int) {
    id = value;
  } else if (value is String &&
      _numericIdPattern.hasMatch(value.trim())) {
    id = int.tryParse(value.trim());
  } else {
    return null;
  }
  if (id == null || id <= 0 || id > 9007199254740991) return null;
  return id;
}

String? _scriptFileName(Object? value) {
  if (value is! String) return null;
  var fileName = value.trim();
  // Sebagian repo menulis ekstensi; bentuk kanonik
  // katalog adalah nama dasar tanpa `.lua`.
  if (fileName.toLowerCase().endsWith('.lua')) {
    fileName = fileName.substring(0, fileName.length - 4);
  }
  if (!_fileNamePattern.hasMatch(fileName) ||
      fileName.contains('..') ||
      fileName.endsWith('.')) {
    return null;
  }
  return fileName;
}

String? _iconUrl(Object? value, String repositoryBase) {
  if (value == null || value == '') return null;
  if (value is! String) return null;
  final raw = value.trim();
  if (raw.isEmpty || raw.length > 2048) return null;
  if (raw.toLowerCase().startsWith('https://')) {
    return _canonicalUrl(raw, HutatsuPluginUrlRole.homepage);
  }
  // Ikon relatif repo (`icons/<nama>.png`): segmen pola
  // tertutup tanpa traversal/skema, lalu join ke dasar
  // repo dan validasi ulang sebagai URL kanonik.
  if (!_relativeIconPattern.hasMatch(raw) ||
      raw.contains('..') ||
      raw.contains('//')) {
    return null;
  }
  return _derivedUrl(
    repositoryBase,
    raw,
    HutatsuPluginUrlRole.homepage,
  );
}

ShosetsuCatalogEntry? _scriptEntry(
  Map<String, dynamic> entry,
  String repositoryBase,
  Map<String, ShosetsuLibrary> librariesByLowerName,
) {
  if (!entry.keys.every(_scriptKeys.contains)) return null;
  final id = _scriptId(entry['id']);
  final name = _cleanName(entry['name']);
  final lang = _cleanLang(entry['lang']);
  final version = _cleanVersion(entry['ver']);
  final fileName = _scriptFileName(entry['fileName']);
  if (id == null ||
      name == null ||
      lang == null ||
      version == null ||
      fileName == null) {
    return null;
  }
  final libVerRaw = entry['libVer'];
  final String? libVersion;
  if (libVerRaw == null || libVerRaw == '') {
    libVersion = null;
  } else {
    libVersion = _cleanVersion(libVerRaw);
    if (libVersion == null) return null;
  }
  final codeUrl = _derivedUrl(
    repositoryBase,
    'src/$lang/$fileName.lua',
    HutatsuPluginUrlRole.entryOrArtifact,
  );
  if (codeUrl == null) return null;
  final iconRaw = entry['imageURL'];
  final iconUrl = _iconUrl(iconRaw, repositoryBase);
  if (iconRaw != null && iconRaw != '' && iconUrl == null) {
    return null;
  }
  final authorRaw = entry['author'];
  String? author;
  if (authorRaw != null && authorRaw != '') {
    if (authorRaw is! String ||
        !_isCleanText(authorRaw.trim(), 80) ||
        _claimsOfficial(authorRaw.trim())) {
      return null;
    }
    author = authorRaw.trim();
  }
  final nsfw = _nsfwFlag(entry);
  if (!nsfw.valid) return null;
  final md5Raw = entry['md5'];
  String? declaredMd5;
  if (md5Raw != null && md5Raw != '') {
    if (md5Raw is! String || !_md5Pattern.hasMatch(md5Raw.trim())) {
      return null;
    }
    declaredMd5 = md5Raw.trim().toLowerCase();
  }
  final hash = _fingerprint(entry, const ['sha256']);
  if (!hash.valid) return null;
  final depRaw = entry['dep'];
  final dependencies = <String>[];
  var dependenciesDeclared = false;
  if (depRaw != null) {
    dependenciesDeclared = true;
    if (depRaw is! List || depRaw.length > _maxDependencies) {
      return null;
    }
    final seen = <String>{};
    for (final dep in depRaw) {
      if (dep is! String) return null;
      final depName = dep.trim();
      if (!_libraryNamePattern.hasMatch(depName)) return null;
      final library = librariesByLowerName[depName.toLowerCase()];
      // Dependensi yang tidak ada di katalog repo yang
      // sama berarti entri rusak, bukan rencana setengah.
      if (library == null) return null;
      if (!seen.add(library.name.toLowerCase())) return null;
      dependencies.add(library.name);
    }
  }
  return ShosetsuCatalogEntry(
    identity: 'sho:$id',
    id: id,
    name: name,
    lang: lang,
    version: version,
    libVersion: libVersion,
    fileName: fileName,
    codeUrl: codeUrl,
    iconUrl: iconUrl,
    author: author,
    nsfw: nsfw.nsfw,
    nsfwDeclared: nsfw.declared,
    declaredMd5: declaredMd5,
    sha256: hash.value,
    dependencies: dependencies,
    dependenciesDeclared: dependenciesDeclared,
  );
}

/// Parser ketat `index.json` Shosetsu. Entri rusak
/// dibuang + hitungan jujur per bagian; identitas id
/// ganda (termasuk varian int-vs-string), URL kode ganda
/// (termasuk varian kapital path), atau nama library
/// ganda menolak SELURUH katalog.
ShosetsuCatalog parseShosetsuCatalog(
  List<int> bytes, {
  required String repositoryUrl,
}) {
  final repositoryBase = _repositoryBase(repositoryUrl);
  final decoded = _decodeCatalogObject(bytes);
  if (!decoded.keys.every(_topLevelKeys.contains)) {
    throw const ShosetsuCatalogException(
      ShosetsuCatalogReject.unknownTopLevelKeys,
    );
  }
  final rawLibraries = _sectionList(
    decoded,
    'libraries',
    required: false,
    maxEntries: _maxLibraries,
  );
  final rawScripts = _sectionList(
    decoded,
    'scripts',
    required: true,
    maxEntries: _maxScripts,
  );
  final rawStyles = _sectionList(
    decoded,
    'styles',
    required: false,
    maxEntries: _maxStyles,
  );

  final libraries = <ShosetsuLibrary>[];
  final librariesByLowerName = <String, ShosetsuLibrary>{};
  var droppedLibraries = 0;
  for (final item in rawLibraries) {
    if (item is! Map<String, dynamic>) {
      droppedLibraries++;
      continue;
    }
    final library = _libraryEntry(item, repositoryBase);
    if (library == null) {
      droppedLibraries++;
      continue;
    }
    final key = library.name.toLowerCase();
    if (librariesByLowerName.containsKey(key)) {
      throw const ShosetsuCatalogException(
        ShosetsuCatalogReject.duplicateLibrary,
      );
    }
    librariesByLowerName[key] = library;
    libraries.add(library);
  }

  final styleNames = <String>[];
  final seenStyles = <String>{};
  var droppedStyles = 0;
  for (final item in rawStyles) {
    if (item is! Map<String, dynamic>) {
      droppedStyles++;
      continue;
    }
    final style = _styleEntry(item);
    if (style == null || !seenStyles.add(style.toLowerCase())) {
      droppedStyles++;
      continue;
    }
    styleNames.add(style);
  }

  final entries = <ShosetsuCatalogEntry>[];
  final identities = <String>{};
  final codeUrls = <String>{};
  var dropped = 0;
  for (final item in rawScripts) {
    if (item is! Map<String, dynamic>) {
      dropped++;
      continue;
    }
    final entry = _scriptEntry(
      item,
      repositoryBase,
      librariesByLowerName,
    );
    if (entry == null) {
      dropped++;
      continue;
    }
    if (!identities.add(entry.identity)) {
      throw const ShosetsuCatalogException(
        ShosetsuCatalogReject.duplicateIdentity,
      );
    }
    if (!codeUrls.add(entry.codeUrl.toLowerCase())) {
      throw const ShosetsuCatalogException(
        ShosetsuCatalogReject.duplicateCodeUrl,
      );
    }
    entries.add(entry);
  }

  return ShosetsuCatalog(
    repositoryUrl: repositoryBase,
    entries: entries,
    libraries: libraries,
    styleNames: styleNames,
    droppedCount: dropped,
    droppedLibraryCount: droppedLibraries,
    droppedStyleCount: droppedStyles,
  );
}

/// Gabungan beberapa index repo Shosetsu yang SAMA
/// (mis. cermin index yang sama). Id hanya unik per
/// repo, jadi gabungan antar-repo ditolak; identitas/
/// URL kode/library ganda antar-index menolak gabungan,
/// hitungan buangan dijumlah jujur.
ShosetsuCatalog mergeShosetsuCatalogs(
  List<ShosetsuCatalog> catalogs,
) {
  if (catalogs.isEmpty) {
    throw ArgumentError('catalogs must not be empty');
  }
  final repositoryUrl = catalogs.first.repositoryUrl;
  final identities = <String>{};
  final codeUrls = <String>{};
  final libraryNames = <String>{};
  final entries = <ShosetsuCatalogEntry>[];
  final libraries = <ShosetsuLibrary>[];
  final styleNames = <String>[];
  final seenStyles = <String>{};
  var dropped = 0;
  var droppedLibraries = 0;
  var droppedStyles = 0;
  for (final catalog in catalogs) {
    if (catalog.repositoryUrl != repositoryUrl) {
      throw ArgumentError('catalogs must share one repository');
    }
    dropped += catalog.droppedCount;
    droppedLibraries += catalog.droppedLibraryCount;
    droppedStyles += catalog.droppedStyleCount;
    for (final library in catalog.libraries) {
      if (!libraryNames.add(library.name.toLowerCase())) {
        throw const ShosetsuCatalogException(
          ShosetsuCatalogReject.duplicateLibrary,
        );
      }
      libraries.add(library);
    }
    for (final style in catalog.styleNames) {
      if (seenStyles.add(style.toLowerCase())) {
        styleNames.add(style);
      }
    }
    for (final entry in catalog.entries) {
      if (!identities.add(entry.identity)) {
        throw const ShosetsuCatalogException(
          ShosetsuCatalogReject.duplicateIdentity,
        );
      }
      if (!codeUrls.add(entry.codeUrl.toLowerCase())) {
        throw const ShosetsuCatalogException(
          ShosetsuCatalogReject.duplicateCodeUrl,
        );
      }
      entries.add(entry);
    }
  }
  return ShosetsuCatalog(
    repositoryUrl: repositoryUrl,
    entries: entries,
    libraries: libraries,
    styleNames: styleNames,
    droppedCount: dropped,
    droppedLibraryCount: droppedLibraries,
    droppedStyleCount: droppedStyles,
  );
}

bool _gateBlocked(HutatsuPluginGateContext context) =>
    !context.identityLoaded || context.isKids || context.isIncognito;

/// Entri yang terlihat profil ini. Identitas belum
/// termuat/Kids/incognito tidak melihat apa pun;
/// entri dewasa hanya dengan toggle 18+.
List<ShosetsuCatalogEntry> visibleShosetsuEntries(
  ShosetsuCatalog catalog,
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
ShosetsuInstallPlan planShosetsuInstall(
  ShosetsuCatalog catalog,
  String identity,
  HutatsuPluginGateContext context, {
  required bool explicitUserChoice,
  required bool unverifiedLabelAcknowledged,
}) {
  if (_gateBlocked(context)) {
    throw const ShosetsuInstallPlanException(
      ShosetsuInstallPlanReject.gateBlocked,
    );
  }
  ShosetsuCatalogEntry? found;
  for (final entry in catalog.entries) {
    if (entry.identity == identity) {
      found = entry;
      break;
    }
  }
  if (found == null) {
    throw const ShosetsuInstallPlanException(
      ShosetsuInstallPlanReject.notFound,
    );
  }
  if (found.nsfw && !context.adultToggle18) {
    throw const ShosetsuInstallPlanException(
      ShosetsuInstallPlanReject.nsfwNeedsAdultToggle,
    );
  }
  if (!explicitUserChoice) {
    throw const ShosetsuInstallPlanException(
      ShosetsuInstallPlanReject.explicitChoiceRequired,
    );
  }
  if (!unverifiedLabelAcknowledged) {
    throw const ShosetsuInstallPlanException(
      ShosetsuInstallPlanReject.unverifiedLabelNotAcknowledged,
    );
  }
  final librariesByLowerName = {
    for (final library in catalog.libraries)
      library.name.toLowerCase(): library,
  };
  final libraries = <ShosetsuLibrary>[];
  for (final dep in found.dependencies) {
    final library = librariesByLowerName[dep.toLowerCase()];
    // Katalog hasil parser selalu konsisten; katalog
    // rakitan tangan yang tidak konsisten ditolak
    // fail-closed, bukan rencana setengah.
    if (library == null) {
      throw const ShosetsuInstallPlanException(
        ShosetsuInstallPlanReject.notFound,
      );
    }
    libraries.add(library);
  }
  return ShosetsuInstallPlan(
    repositoryUrl: catalog.repositoryUrl,
    identity: found.identity,
    name: found.name,
    version: found.version,
    codeUrl: found.codeUrl,
    declaredMd5: found.declaredMd5,
    sha256: found.sha256,
    libraries: libraries,
  );
}
