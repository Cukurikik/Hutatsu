import '../network/public_https_url.dart';

/// Nuvio plugin-repository manifest parsing (ronde 49).
///
/// There is no reachable official Nuvio developer documentation for
/// the plugin format; the shape below is reconstructed from the six
/// owner-documented manifests (all `{name, version, scrapers[]}`),
/// the Nuvio user wiki, and third-party importer documentation.
/// The parser is therefore deliberately tolerant: unknown fields
/// (including Stremio add-on fields mixed into a scraper entry, as
/// one real manifest does) are ignored, optional fields may be
/// missing or empty, and one broken entry never fails the repo.
///
/// This is NOT the Nuvio add-on protocol: a manifest with
/// `resources` and no `scrapers` is a Stremio-style add-on and is
/// rejected here, however the file is named.
/// Why a document is not a Nuvio plugin-repository manifest.
/// The screen localizes by kind; [NuvioManifestException.message]
/// keeps the exact English wording for logs and tests.
enum NuvioManifestErrorKind { notRepositoryManifest, stremioManifest }

class NuvioManifestException implements Exception {
  const NuvioManifestException(this.kind);
  final NuvioManifestErrorKind kind;
  String get message => switch (kind) {
    NuvioManifestErrorKind.notRepositoryManifest =>
      'That URL is not a Nuvio plugin repository manifest.',
    NuvioManifestErrorKind.stremioManifest =>
      'That URL is not a Nuvio plugin repository manifest. '
          'Stremio-style addon manifests belong under Stremio addons.',
  };
  @override
  String toString() => message;
}

/// One scraper entry from a manifest, normalised.
class NuvioScraperInfo {
  const NuvioScraperInfo({
    required this.id,
    required this.name,
    required this.description,
    required this.version,
    required this.author,
    required this.supportedTypes,
    this.typesDeclared = false,
    required this.filename,
    required this.codeUrl,
    required this.manifestEnabled,
    required this.disabledPlatforms,
    required this.contentLanguages,
    required this.formats,
    required this.limited,
    required this.hasSettings,
  });

  final String id;
  final String name;
  final String description;
  final String version;
  final String author;

  /// Normalised subset of `movie` / `tv` / `anime`. Empty means the
  /// manifest did not declare types; such a scraper is offered for
  /// both movie and tv (the tolerant reading — one real manifest
  /// omits the field), and a failure is isolated per scraper.
  final Set<String> supportedTypes;

  /// Whether the manifest declared `supportedTypes` at all. A
  /// declaration of only unknown values normalises to an empty
  /// [supportedTypes] too, but that scraper declared types Hutatsu
  /// does not serve — it is offered for neither movie nor tv,
  /// unlike the undeclared case above.
  final bool typesDeclared;

  /// The manifest's own `filename` value, verbatim.
  final String filename;

  /// [filename] resolved against the manifest URL, already checked
  /// against the public-https boundary.
  final String codeUrl;

  /// `enabled` in the manifest. Semantics chosen explicitly (the
  /// field is not officially documented): `enabled: false` means
  /// the repository author switched this scraper off, so Hutatsu
  /// lists it but never offers it and the user cannot switch it on.
  final bool manifestEnabled;

  /// `disabledPlatforms`, lower-cased. A scraper listing the current
  /// platform here is treated exactly like [manifestEnabled] false.
  final Set<String> disabledPlatforms;

  final List<String> contentLanguages;
  final List<String> formats;

  /// Recorded from the manifest; no behaviour is claimed for it
  /// beyond showing it in the scraper list.
  final bool limited;

  /// The scraper declares its own settings form. Hutatsu does not
  /// render that form yet; the scraper still runs with empty
  /// `SCRAPER_SETTINGS`, which may make it return nothing.
  final bool hasSettings;

  bool supportsType(String mediaType) =>
      (supportedTypes.isEmpty && !typesDeclared) ||
      supportedTypes.contains(mediaType);

  bool get supportsMovie => supportsType('movie');
  bool get supportsTv => supportsType('tv');

  /// Whether the manifest itself permits running on [platform]
  /// (`android`, `ios`, ...), before the user's own toggle.
  bool allowedOn(String platform) =>
      manifestEnabled && !disabledPlatforms.contains(platform);

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'version': version,
    'author': author,
    'supportedTypes': supportedTypes.toList(),
    'typesDeclared': typesDeclared,
    'filename': filename,
    'codeUrl': codeUrl,
    'manifestEnabled': manifestEnabled,
    'disabledPlatforms': disabledPlatforms.toList(),
    'contentLanguages': contentLanguages,
    'formats': formats,
    'limited': limited,
    'hasSettings': hasSettings,
  };

  factory NuvioScraperInfo.fromJson(Map<dynamic, dynamic> json) =>
      NuvioScraperInfo(
        id: '${json['id'] ?? ''}',
        name: '${json['name'] ?? ''}',
        description: '${json['description'] ?? ''}',
        version: '${json['version'] ?? ''}',
        author: '${json['author'] ?? ''}',
        supportedTypes: _stringSet(json['supportedTypes']),
        typesDeclared: json['typesDeclared'] == true,
        filename: '${json['filename'] ?? ''}',
        codeUrl: '${json['codeUrl'] ?? ''}',
        manifestEnabled: json['manifestEnabled'] != false,
        disabledPlatforms: _stringSet(json['disabledPlatforms']),
        contentLanguages: _stringList(json['contentLanguages']),
        formats: _stringList(json['formats']),
        limited: json['limited'] == true,
        hasSettings: json['hasSettings'] == true,
      );
}

/// A parsed plugin repository manifest.
class NuvioManifest {
  const NuvioManifest({
    required this.name,
    required this.version,
    required this.scrapers,
    required this.skippedEntries,
  });

  final String name;
  final String version;
  final List<NuvioScraperInfo> scrapers;

  /// Entries dropped as unusable (no id/filename, duplicate id, or
  /// a filename outside the fetch boundary). Counted, never fatal.
  final int skippedEntries;
}

Set<String> _stringSet(Object? raw) => {
  if (raw is List)
    for (final e in raw)
      if (e is String && e.isNotEmpty) e,
};

List<String> _stringList(Object? raw) => [
  if (raw is List)
    for (final e in raw)
      if (e is String && e.isNotEmpty) e,
];

String _str(Object? raw) => raw is String ? raw.trim() : '';

/// Normalises one `supportedTypes` spelling. The manifests use
/// `movie`/`tv`; variant spellings are folded the way third-party
/// importer documentation describes, anything else is dropped.
String? normalizeNuvioType(String raw) => switch (raw.trim().toLowerCase()) {
  'movie' || 'movies' || 'film' || 'films' => 'movie',
  'tv' || 'series' || 'show' || 'shows' => 'tv',
  'anime' => 'anime',
  _ => null,
};

/// Resolves a scraper `filename` against [manifestUrl], or null
/// when it leaves the public-https boundary: only a relative path
/// inside the manifest's directory (subfolders included) or an
/// absolute public-https URL is accepted. Root-relative,
/// protocol-relative, `http://`, other schemes, and `../` escapes
/// (including percent-encoded ones) are refused.
String? resolveNuvioCodeUrl(String manifestUrl, String filename) {
  final name = filename.trim();
  if (name.isEmpty) return null;
  final manifest = Uri.tryParse(manifestUrl);
  if (manifest == null || !isPublicHttpsUrl(manifest)) return null;
  if (name.startsWith('//') || name.startsWith('/')) return null;
  final parsed = Uri.tryParse(name);
  if (parsed == null) return null;
  if (parsed.hasScheme) {
    return isPublicHttpsUrl(parsed) ? parsed.toString() : null;
  }
  // Relative: walk the segments by hand so an escape above the
  // manifest directory is refused instead of normalised away.
  final dir = manifest.pathSegments.toList();
  if (dir.isNotEmpty) dir.removeLast();
  final baseDepth = dir.length;
  for (final rawSegment in name.split('/')) {
    if (rawSegment.isEmpty || rawSegment == '.') continue;
    final String segment;
    try {
      segment = Uri.decodeComponent(rawSegment);
    } on ArgumentError {
      // A malformed escape (e.g. `%zz.js`) makes this filename
      // unusable — the entry is skipped, the repo is not.
      return null;
    }
    if (segment == '..') {
      if (dir.length <= baseDepth) return null;
      dir.removeLast();
    } else if (segment.contains('/') || segment.contains(r'\')) {
      return null;
    } else {
      dir.add(segment);
    }
  }
  if (dir.length <= baseDepth) return null;
  final resolved = manifest.replace(pathSegments: dir, query: null);
  return isPublicHttpsUrl(resolved) ? resolved.toString() : null;
}

/// Parses a decoded manifest [json] fetched from [manifestUrl].
/// Throws [NuvioManifestException] only when the document is not a
/// plugin manifest at all; individual bad entries are skipped.
NuvioManifest parseNuvioManifest(Object? json, String manifestUrl) {
  if (json is! Map) {
    throw const NuvioManifestException(
      NuvioManifestErrorKind.notRepositoryManifest,
    );
  }
  final rawScrapers = json['scrapers'];
  if (rawScrapers is! List) {
    throw const NuvioManifestException(
      NuvioManifestErrorKind.stremioManifest,
    );
  }
  final scrapers = <NuvioScraperInfo>[];
  final seenIds = <String>{};
  var skipped = 0;
  for (final entry in rawScrapers) {
    if (entry is! Map) {
      skipped++;
      continue;
    }
    final id = _str(entry['id']);
    final filename = _str(entry['filename']);
    if (id.isEmpty || filename.isEmpty || seenIds.contains(id)) {
      skipped++;
      continue;
    }
    final codeUrl = resolveNuvioCodeUrl(manifestUrl, filename);
    if (codeUrl == null) {
      // A broken entry does not consume its id: a later valid
      // entry with the same id still registers.
      skipped++;
      continue;
    }
    seenIds.add(id);
    final declaredTypes = _stringList(entry['supportedTypes']);
    final types = <String>{
      for (final t in declaredTypes) ?normalizeNuvioType(t),
    };
    scrapers.add(
      NuvioScraperInfo(
        id: id,
        name: _str(entry['name']).isEmpty ? id : _str(entry['name']),
        description: _str(entry['description']),
        version: _str(entry['version']),
        author: _str(entry['author']),
        supportedTypes: types,
        typesDeclared: declaredTypes.isNotEmpty,
        filename: filename,
        codeUrl: codeUrl,
        manifestEnabled: entry['enabled'] != false,
        disabledPlatforms: {
          for (final p in _stringList(entry['disabledPlatforms']))
            p.toLowerCase(),
        },
        contentLanguages: _stringList(entry['contentLanguage']),
        formats: _stringList(entry['formats']),
        limited: entry['limited'] == true,
        hasSettings: entry['hasSettings'] == true,
      ),
    );
  }
  return NuvioManifest(
    name: _str(json['name']),
    version: _str(json['version']),
    scrapers: scrapers,
    skippedEntries: skipped,
  );
}
