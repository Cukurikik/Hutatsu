import 'dart:convert';

import '../network/public_https_url.dart';
import 'shosetsu_repo_url.dart';
import 'package:hutatsu/core/collections/stable_sort.dart';

/// Shosetsu repository index parsing (ronde 56).
///
/// A Shosetsu repo is a static directory: `index.json` at the base
/// lists `libraries` (shared Lua theme libraries under `lib/`) and
/// `scripts` (one Lua extension per site under `src/<lang>/`).
/// The shapes below are the ones proven by fetching the index of
/// the suggested repos only (14 Dec 2026) — no extension or
/// library Lua was downloaded or executed to learn them:
///
/// * extra top-level keys (`authors`, `styles`, `js`) and extra
///   per-script keys (`type: "LuaScript"`) occur and are ignored;
/// * a library's version field is `ver` in the wild (the guide
///   says `version`), with optional external `url` + `hash`;
/// * a script's `md5` may be empty, 32 hex (MD5) or 64 hex
///   (SHA-256) — it is verified when present and well-formed,
///   never trusted as an install gate on its own;
/// * `lang` is a short code (`en`, `ru`, `all`, …) and doubles
///   as the `src/<lang>/` folder name, so it is kept verbatim;
/// * there is NO NSFW field anywhere in the index. An entry is
///   therefore never "clean": the only per-extension signal is
///   an explicit adult word in its name/file name, gated by the
///   general 18+ toggle like Seanime.
class ShosetsuFormatException implements Exception {
  const ShosetsuFormatException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// The kotlin-lib version this host claims to implement. Scripts
/// declaring a newer `libVer` are marked unsupported instead of
/// being forced to run against a host that may lack their API.
const String shosetsuSupportedLibVer = '1.1.0';

int compareShosetsuVersions(String a, String b) {
  List<int> parts(String v) => [
    for (final p in v.split('.')) int.tryParse(p.trim()) ?? 0,
  ];
  final pa = parts(a);
  final pb = parts(b);
  for (var i = 0; i < 3; i++) {
    final x = i < pa.length ? pa[i] : 0;
    final y = i < pb.length ? pb[i] : 0;
    if (x != y) return x.compareTo(y);
  }
  return 0;
}

bool shosetsuLibVerSupported(String libVer) =>
    RegExp(r'^\d+(\.\d+){0,2}$').hasMatch(libVer) &&
    compareShosetsuVersions(libVer, shosetsuSupportedLibVer) <= 0;

final RegExp _safeSegment = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*$');
final RegExp _safeLang = RegExp(r'^[A-Za-z][A-Za-z0-9_-]*$');

bool isSafeShosetsuSegment(String value) =>
    _safeSegment.hasMatch(value) && !value.contains('..');

class ShosetsuLibraryInfo {
  const ShosetsuLibraryInfo({
    required this.name,
    required this.version,
    this.url,
    this.hash = '',
  });

  final String name;
  final String version;

  /// External library URL declared by the index, when present.
  /// Only public-https URLs survive parsing.
  final String? url;

  /// Declared integrity hash (may be empty). Verified against
  /// the downloaded bytes when its length names an algorithm.
  final String hash;

  Map<String, dynamic> toJson() => {
    'name': name,
    'version': version,
    if (url != null) 'url': url,
    'hash': hash,
  };

  static ShosetsuLibraryInfo? fromJson(Map<dynamic, dynamic> json) {
    final name = '${json['name'] ?? ''}'.trim();
    if (!isSafeShosetsuSegment(name)) return null;
    final rawUrl = '${json['url'] ?? ''}'.trim();
    String? url;
    if (rawUrl.isNotEmpty) {
      final uri = Uri.tryParse(rawUrl);
      if (uri == null || !isPublicHttpsUrl(uri)) return null;
      url = rawUrl;
    }
    return ShosetsuLibraryInfo(
      name: name,
      version: '${json['version'] ?? json['ver'] ?? ''}'.trim(),
      url: url,
      hash: '${json['hash'] ?? ''}'.trim().toLowerCase(),
    );
  }
}

class ShosetsuScriptInfo {
  const ShosetsuScriptInfo({
    required this.id,
    required this.name,
    required this.fileName,
    required this.lang,
    required this.version,
    required this.libVer,
    this.imageUrl,
    this.md5 = '',
    this.isNsfw = false,
  });

  /// Numeric id from the index, kept as its decimal string. Ids
  /// are only unique inside one repo, so the source id also
  /// carries the repo tag (see shosetsu_repo_url.dart).
  final String id;
  final String name;
  final String fileName;
  final String lang;
  final String version;
  final String libVer;

  /// Cover/icon URL, already resolved public-https or null.
  final String? imageUrl;

  /// Declared integrity value (may be empty, MD5 or SHA-256 hex).
  final String md5;

  /// Explicit adult signal in name/file name only — the index
  /// has no NSFW flag, so false never means "clean".
  final bool isNsfw;

  bool get libVerSupported => shosetsuLibVerSupported(libVer);

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'fileName': fileName,
    'lang': lang,
    'version': version,
    'libVer': libVer,
    if (imageUrl != null) 'imageURL': imageUrl,
    'md5': md5,
    'isNsfw': isNsfw,
  };

  static ShosetsuScriptInfo? fromStored(Map<dynamic, dynamic> json) {
    final id = '${json['id'] ?? ''}'.trim();
    final fileName = '${json['fileName'] ?? ''}'.trim();
    final lang = '${json['lang'] ?? ''}'.trim();
    if (id.isEmpty ||
        !isSafeShosetsuSegment(fileName) ||
        !_safeLang.hasMatch(lang)) {
      return null;
    }
    final rawImage = '${json['imageURL'] ?? ''}'.trim();
    final imageUri = rawImage.isEmpty ? null : Uri.tryParse(rawImage);
    return ShosetsuScriptInfo(
      id: id,
      name: '${json['name'] ?? ''}'.trim().isEmpty
          ? fileName
          : '${json['name']}'.trim(),
      fileName: fileName,
      lang: lang,
      version: '${json['version'] ?? ''}'.trim(),
      libVer: '${json['libVer'] ?? ''}'.trim(),
      imageUrl: imageUri != null && isPublicHttpsUrl(imageUri)
          ? rawImage
          : null,
      md5: '${json['md5'] ?? ''}'.trim().toLowerCase(),
      isNsfw: json['isNsfw'] == true,
    );
  }
}

class ShosetsuIndex {
  const ShosetsuIndex({required this.scripts, required this.libraries});
  final List<ShosetsuScriptInfo> scripts;
  final List<ShosetsuLibraryInfo> libraries;
}

bool shosetsuNsfwSignal(String name, String fileName) {
  final haystack = '$name $fileName'.toLowerCase();
  return haystack.contains('hentai') ||
      haystack.contains('nsfw') ||
      haystack.contains('18+');
}

/// Parses one repo `index.json` body. [repoBaseUrl] is the
/// normalised base the index was fetched from; relative icon
/// URLs resolve against it and must stay public-https.
/// Per-entry tolerance: a broken script/library is skipped, the
/// rest of the index still counts. A body that is not an object
/// with a `scripts` list is a format error, not an empty repo.
ShosetsuIndex parseShosetsuIndex(String body, {required String repoBaseUrl}) {
  final Object? decoded;
  try {
    decoded = jsonDecode(body);
  } on FormatException {
    throw const ShosetsuFormatException(
      'That URL did not return a Shosetsu repository index.',
    );
  }
  if (decoded is! Map) {
    throw const ShosetsuFormatException(
      'That URL did not return a Shosetsu repository index.',
    );
  }
  final rawScripts = decoded['scripts'];
  if (rawScripts is! List) {
    throw const ShosetsuFormatException(
      'That URL did not return a Shosetsu repository index.',
    );
  }
  final base = shosetsuIndexUrl(repoBaseUrl);
  final byId = <String, ShosetsuScriptInfo>{};
  for (final raw in rawScripts) {
    if (raw is! Map) continue;
    final idValue = raw['id'];
    final id = idValue is num
        ? '${idValue.toInt()}'
        : '${idValue ?? ''}'.trim();
    final fileName = '${raw['fileName'] ?? ''}'.trim();
    final lang = '${raw['lang'] ?? ''}'.trim();
    final name = '${raw['name'] ?? ''}'.trim();
    if (id.isEmpty ||
        int.tryParse(id) == null ||
        !isSafeShosetsuSegment(fileName) ||
        !_safeLang.hasMatch(lang)) {
      continue;
    }
    // The code URL must resolve inside the public-https
    // boundary — the same bar health and add apply.
    if (resolveShosetsuScriptUrl(repoBaseUrl, lang, fileName) == null) {
      continue;
    }
    String? imageUrl;
    final rawImage = '${raw['imageURL'] ?? ''}'.trim();
    if (rawImage.isNotEmpty) {
      final resolved = Uri.tryParse(base)?.resolve(rawImage);
      if (resolved != null && isPublicHttpsUrl(resolved)) {
        imageUrl = resolved.toString();
      }
    }
    final info = ShosetsuScriptInfo(
      id: id,
      name: name.isEmpty ? fileName : name,
      fileName: fileName,
      lang: lang,
      version: '${raw['ver'] ?? raw['version'] ?? ''}'.trim(),
      libVer: '${raw['libVer'] ?? ''}'.trim(),
      imageUrl: imageUrl,
      md5: '${raw['md5'] ?? ''}'.trim().toLowerCase(),
      isNsfw: shosetsuNsfwSignal(name, fileName),
    );
    final existing = byId[id];
    // Duplicate id: the higher version wins; a same-version
    // duplicate never replaces the first entry silently.
    if (existing == null ||
        compareShosetsuVersions(info.version, existing.version) > 0) {
      byId[id] = info;
    }
  }
  final libraries = <ShosetsuLibraryInfo>[];
  final seenLibraries = <String>{};
  final rawLibraries = decoded['libraries'];
  if (rawLibraries is List) {
    for (final raw in rawLibraries) {
      if (raw is! Map) continue;
      final info = ShosetsuLibraryInfo.fromJson(raw);
      if (info == null || !seenLibraries.add(info.name)) continue;
      libraries.add(info);
    }
  }
  final scripts = stableSorted(
    byId.values.toList(),
    ((ShosetsuScriptInfo a, ShosetsuScriptInfo b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()))
        .thenBy((s) => s.id)
        .thenBy((s) => s.fileName),
  );
  return ShosetsuIndex(scripts: scripts, libraries: libraries);
}

/// The `-- {json}` header on the first line of a script/library.
class ShosetsuScriptHeader {
  const ShosetsuScriptHeader({
    this.id,
    this.version = '',
    this.libVer = '',
    this.dep = const [],
  });
  final String? id;
  final String version;
  final String libVer;

  /// Declared library dependencies (`Name` or `Name>=x.y.z`).
  final List<String> dep;
}

ShosetsuScriptHeader? parseShosetsuHeader(String code) {
  final firstLine = code.split('\n').first.trim();
  if (!firstLine.startsWith('--')) return null;
  final jsonText = firstLine.substring(2).trim();
  if (!jsonText.startsWith('{')) return null;
  final Object? decoded;
  try {
    decoded = jsonDecode(jsonText);
  } on FormatException {
    return null;
  }
  if (decoded is! Map) return null;
  final dep = <String>[];
  final rawDep = decoded['dep'];
  if (rawDep is List) {
    for (final entry in rawDep) {
      final name = '$entry'.split('>=').first.trim();
      if (isSafeShosetsuSegment(name)) dep.add(name);
    }
  }
  final idValue = decoded['id'];
  return ShosetsuScriptHeader(
    id: idValue is num
        ? '${idValue.toInt()}'
        : (idValue == null ? null : '$idValue'.trim()),
    version: '${decoded['ver'] ?? decoded['version'] ?? ''}'.trim(),
    libVer: '${decoded['libVer'] ?? ''}'.trim(),
    dep: dep,
  );
}
