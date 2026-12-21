import '../network/public_https_url.dart';

/// Seanime marketplace / manifest parsing (ronde 51).
///
/// Only the two content-provider types Hutatsu supports are ever
/// registered: `onlinestream-provider` and `manga-provider`.
/// `anime-torrent-provider`, `plugin`, `custom-source`, and any
/// unknown type are filtered out here — counted, so the screen can
/// state how many were not supported, but never offered, never
/// enabled, and their manifests are never fetched for execution.
/// The same filter is re-applied to every manifest at enable time
/// (see [parseSeanimeManifest]), so a marketplace entry that
/// claims to be manga while its manifest declares a torrent
/// provider is rejected before any payload is evaluated.

enum SeanimeExtensionType { onlineStream, manga }

extension SeanimeExtensionTypeWire on SeanimeExtensionType {
  String get wire => switch (this) {
    SeanimeExtensionType.onlineStream => 'onlinestream-provider',
    SeanimeExtensionType.manga => 'manga-provider',
  };

  static SeanimeExtensionType? fromWire(Object? raw) => switch (raw) {
    'onlinestream-provider' => SeanimeExtensionType.onlineStream,
    'manga-provider' => SeanimeExtensionType.manga,
    _ => null,
  };
}

/// Wire names of the types that are filtered out by name; anything
/// else unknown is counted under [seanimeUnknownTypeKey].
const Set<String> seanimeFilteredTypes = {
  'anime-torrent-provider',
  'plugin',
  'custom-source',
};
const String seanimeUnknownTypeKey = 'unknown';

/// Why a marketplace/manifest body failed to parse (siklus37:
/// berkind so the manager maps it to a localized install kind
/// instead of snacking the raw English message).
enum SeanimeFormatErrorKind {
  notMarketplace,
  notManifest,
  unsupportedType,
  unsupportedTypeUnknown,
  manifestTypeMismatch,
  manifestNoId,
  manifestIdMismatch,
  manifestNoCode,
  codeUrlNotPublicHttps,
}

class SeanimeFormatException implements Exception {
  const SeanimeFormatException(this.kind, {this.detail});
  final SeanimeFormatErrorKind kind;

  /// Raw extension type for
  /// [SeanimeFormatErrorKind.unsupportedType] only.
  final String? detail;
  String get message => switch (kind) {
    SeanimeFormatErrorKind.notMarketplace =>
      'That URL did not return a Seanime marketplace.',
    SeanimeFormatErrorKind.notManifest =>
      'That URL did not return a Seanime extension manifest.',
    SeanimeFormatErrorKind.unsupportedType =>
      'Unsupported Seanime extension type: $detail. '
          'Only online-stream and manga providers are supported.',
    SeanimeFormatErrorKind.unsupportedTypeUnknown =>
      'Unsupported Seanime extension type.',
    SeanimeFormatErrorKind.manifestTypeMismatch =>
      'The extension manifest type does not match its '
          'marketplace entry.',
    SeanimeFormatErrorKind.manifestNoId =>
      'The extension manifest has no id.',
    SeanimeFormatErrorKind.manifestIdMismatch =>
      'The extension manifest id does not match its '
          'marketplace entry.',
    SeanimeFormatErrorKind.manifestNoCode =>
      'The extension manifest carries no code.',
    SeanimeFormatErrorKind.codeUrlNotPublicHttps =>
      'The extension code URL is not a public https URL.',
  };
  @override
  String toString() => message;
}

/// One supported extension as listed by a marketplace (or by a
/// manually added single manifest).
class SeanimeExtensionInfo {
  const SeanimeExtensionInfo({
    required this.id,
    required this.name,
    required this.type,
    required this.manifestUri,
    this.description = '',
    this.author = '',
    this.icon,
    this.website,
    this.language = '',
    this.lang = '',
    this.tags = const [],
    this.version = '',
    this.isNsfw = false,
    this.broken = false,
    this.deprecated = false,
  });

  final String id;
  final String name;
  final SeanimeExtensionType type;

  /// Where the manifest (metadata + code) is fetched from, only
  /// when the user enables this extension. Always public-https:
  /// entries whose manifest URI is anything else never register.
  final String manifestUri;
  final String description;
  final String author;
  final String? icon;
  final String? website;

  /// Code language: `javascript` or `typescript` (anything else
  /// cannot be enabled and is badged as unsupported).
  final String language;

  /// Content language (ISO 639-1 or `multi`), as declared.
  final String lang;
  final List<String> tags;
  final String version;

  /// Adult signal from the marketplace only: an `nsfw`/`adult`
  /// tag, or an explicitly adult name/description/id. Seanime has
  /// no standard NSFW flag, so this is a heuristic gate, not a
  /// promise that unflagged extensions are clean.
  final bool isNsfw;

  /// Marketplace curation flags (Bas1874 `brokenTag` /
  /// `deprecatedTag`): badged honestly, still enable-able —
  /// third-party curation is not Hutatsu's verdict.
  final bool broken;
  final bool deprecated;

  bool get languageSupported =>
      language == 'javascript' || language == 'typescript';

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'type': type.wire,
    'manifestURI': manifestUri,
    'description': description,
    'author': author,
    'icon': icon,
    'website': website,
    'language': language,
    'lang': lang,
    'tags': tags,
    'version': version,
    'isNsfw': isNsfw,
    'broken': broken,
    'deprecated': deprecated,
  };

  factory SeanimeExtensionInfo.fromJson(Map<dynamic, dynamic> json) {
    return SeanimeExtensionInfo(
      id: '${json['id'] ?? ''}',
      name: '${json['name'] ?? ''}',
      type:
          SeanimeExtensionTypeWire.fromWire(json['type']) ??
          SeanimeExtensionType.onlineStream,
      manifestUri: '${json['manifestURI'] ?? ''}',
      description: '${json['description'] ?? ''}',
      author: '${json['author'] ?? ''}',
      icon: _publicIcon(json['icon']),
      website: json['website'] is String ? json['website'] as String : null,
      language: '${json['language'] ?? ''}',
      lang: '${json['lang'] ?? ''}',
      tags: [
        if (json['tags'] is List)
          for (final t in json['tags'] as List)
            if (t is String) t,
      ],
      version: '${json['version'] ?? ''}',
      isNsfw: json['isNsfw'] == true,
      broken: json['broken'] == true,
      deprecated: json['deprecated'] == true,
    );
  }
}

class SeanimeMarketplace {
  const SeanimeMarketplace({
    required this.extensions,
    required this.filteredCounts,
  });

  /// Supported extensions, in marketplace order.
  final List<SeanimeExtensionInfo> extensions;

  /// How many entries were filtered out, by wire type (unknown
  /// types under [seanimeUnknownTypeKey]). Stated to the user,
  /// never silently dropped.
  final Map<String, int> filteredCounts;

  int get filteredTotal =>
      filteredCounts.values.fold(0, (sum, n) => sum + n);
}

String _text(Object? raw) => raw is String ? raw.trim() : '';

/// An extension icon is fetched by the image cache when a tile
/// renders, outside the fetch boundary — so it gets the same
/// public-https rule as every other third-party URL. An icon
/// that is http, LAN, loopback, or cloud metadata is dropped
/// (the tile falls back to its letter), never requested.
String? _publicIcon(Object? raw) {
  final icon = _text(raw);
  if (icon.isEmpty) return null;
  final uri = Uri.tryParse(icon);
  return uri != null && isPublicHttpsUrl(uri) ? icon : null;
}

bool _adultSignal(String id, String name, String description, List<String> tags) {
  for (final tag in tags) {
    final t = tag.trim().toLowerCase();
    if (t == 'nsfw' || t == 'adult' || t == '18+' || t == 'hentai') {
      return true;
    }
  }
  final haystack = '$id $name $description'.toLowerCase();
  return haystack.contains('hentai') ||
      haystack.contains('nsfw') ||
      haystack.contains('18+');
}

/// Parses a marketplace index: a JSON array of extension entries.
/// A non-array is a format error. Individual broken entries are
/// skipped (a broken entry never consumes an id a later valid
/// entry needs); unsupported types are counted as filtered.
SeanimeMarketplace parseSeanimeMarketplace(Object? decoded) {
  if (decoded is! List) {
    throw const SeanimeFormatException(SeanimeFormatErrorKind.notMarketplace);
  }
  final extensions = <SeanimeExtensionInfo>[];
  final seenIds = <String>{};
  final filtered = <String, int>{};
  void countFiltered(String key) => filtered[key] = (filtered[key] ?? 0) + 1;

  for (final entry in decoded) {
    if (entry is! Map) {
      countFiltered(seanimeUnknownTypeKey);
      continue;
    }
    final rawType = entry['type'];
    final type = SeanimeExtensionTypeWire.fromWire(rawType);
    if (type == null) {
      countFiltered(
        rawType is String && seanimeFilteredTypes.contains(rawType)
            ? rawType
            : seanimeUnknownTypeKey,
      );
      continue;
    }
    final id = _text(entry['id']);
    final manifestUri = _text(entry['manifestURI']);
    if (id.isEmpty || manifestUri.isEmpty) continue;
    final uri = Uri.tryParse(manifestUri);
    if (uri == null || !isPublicHttpsUrl(uri)) continue;
    if (!seenIds.add(id)) continue;
    final name = _text(entry['name']);
    final description = _text(entry['description']);
    final tags = <String>[
      if (entry['tags'] is List)
        for (final t in entry['tags'] as List)
          if (t is String) t,
    ];
    extensions.add(
      SeanimeExtensionInfo(
        id: id,
        name: name.isEmpty ? id : name,
        type: type,
        manifestUri: manifestUri,
        description: description,
        author: _text(entry['author']),
        icon: _publicIcon(entry['icon']),
        website:
            _text(entry['website']).isEmpty ? null : _text(entry['website']),
        language: _text(entry['language']).toLowerCase(),
        lang: _text(entry['lang']),
        tags: tags,
        version: _text(entry['version']),
        isNsfw: _adultSignal(id, name, description, tags),
        broken: entry['brokenTag'] == true,
        deprecated: entry['deprecatedTag'] == true,
      ),
    );
  }
  return SeanimeMarketplace(
    extensions: extensions,
    filteredCounts: filtered,
  );
}

/// One `userConfig` field. All values are strings in the Seanime
/// contract, including switch defaults (`"true"`).
class SeanimeUserConfigField {
  const SeanimeUserConfigField({
    required this.name,
    required this.label,
    required this.type,
    this.defaultValue = '',
    this.options = const [],
  });

  final String name;
  final String label;

  /// `text`, `switch`, or `select`.
  final String type;
  final String defaultValue;
  final List<({String label, String value})> options;

  Map<String, dynamic> toJson() => {
    'name': name,
    'label': label,
    'type': type,
    'default': defaultValue,
    'options': [
      for (final o in options) {'label': o.label, 'value': o.value},
    ],
  };

  factory SeanimeUserConfigField.fromJson(Map<dynamic, dynamic> json) {
    return SeanimeUserConfigField(
      name: '${json['name'] ?? ''}',
      label: '${json['label'] ?? json['name'] ?? ''}',
      type: '${json['type'] ?? 'text'}',
      defaultValue: '${json['default'] ?? ''}',
      options: [
        if (json['options'] is List)
          for (final o in json['options'] as List)
            if (o is Map)
              (label: '${o['label'] ?? o['value'] ?? ''}', value: '${o['value'] ?? ''}'),
      ],
    );
  }
}

class SeanimeUserConfig {
  const SeanimeUserConfig({
    this.requiresConfig = false,
    this.version = 0,
    this.fields = const [],
  });

  final bool requiresConfig;
  final int version;
  final List<SeanimeUserConfigField> fields;

  bool get isEmpty => fields.isEmpty;

  Map<String, String> get defaults => {
    for (final f in fields) f.name: f.defaultValue,
  };

  Map<String, dynamic> toJson() => {
    'requiresConfig': requiresConfig,
    'version': version,
    'fields': [for (final f in fields) f.toJson()],
  };

  factory SeanimeUserConfig.fromJson(Map<dynamic, dynamic> json) {
    return SeanimeUserConfig(
      requiresConfig: json['requiresConfig'] == true,
      version: json['version'] is num ? (json['version'] as num).toInt() : 0,
      fields: [
        if (json['fields'] is List)
          for (final f in json['fields'] as List)
            if (f is Map && _text(f['name']).isNotEmpty)
              SeanimeUserConfigField.fromJson(f),
      ],
    );
  }
}

/// A per-extension manifest: metadata plus code (`payload` inline
/// or `payloadURI`). Fetching one downloads code, so it happens
/// only at enable time (or when the user pastes a manifest URL
/// directly), never for listing or health checks.
class SeanimeManifest {
  const SeanimeManifest({
    required this.id,
    required this.name,
    required this.version,
    required this.type,
    required this.language,
    required this.lang,
    required this.payload,
    required this.payloadUri,
    required this.userConfig,
    this.description = '',
    this.author = '',
    this.icon,
  });

  final String id;
  final String name;
  final String version;
  final SeanimeExtensionType type;
  final String language;
  final String lang;

  /// Inline code, or empty when [payloadUri] carries it. When
  /// both are present the inline payload wins, as the host reads
  /// the manifest itself first.
  final String payload;
  final String payloadUri;
  final SeanimeUserConfig userConfig;
  final String description;
  final String author;
  final String? icon;
}

/// Parses and validates a manifest. [expectedType] / [expectedId]
/// come from the marketplace entry the user enabled: a manifest
/// whose type or id does not match is rejected before its payload
/// is evaluated. A filtered type (torrent/plugin/custom-source/
/// unknown) is rejected explicitly, `plugin.permissions` and all.
SeanimeManifest parseSeanimeManifest(
  Object? decoded, {
  SeanimeExtensionType? expectedType,
  String? expectedId,
}) {
  if (decoded is! Map) {
    throw const SeanimeFormatException(SeanimeFormatErrorKind.notManifest);
  }
  final rawType = decoded['type'];
  final type = SeanimeExtensionTypeWire.fromWire(rawType);
  if (type == null) {
    throw rawType is String && seanimeFilteredTypes.contains(rawType)
          ? SeanimeFormatException(
              SeanimeFormatErrorKind.unsupportedType,
              detail: rawType,
            )
          : const SeanimeFormatException(
              SeanimeFormatErrorKind.unsupportedTypeUnknown,
            );
  }
  if (expectedType != null && type != expectedType) {
    throw const SeanimeFormatException(SeanimeFormatErrorKind.manifestTypeMismatch);
  }
  final id = _text(decoded['id']);
  if (id.isEmpty) {
    throw const SeanimeFormatException(SeanimeFormatErrorKind.manifestNoId);
  }
  if (expectedId != null && id != expectedId) {
    throw const SeanimeFormatException(SeanimeFormatErrorKind.manifestIdMismatch);
  }
  final payload = decoded['payload'] is String
      ? decoded['payload'] as String
      : '';
  final payloadUri = _text(decoded['payloadURI']);
  if (payload.trim().isEmpty && payloadUri.isEmpty) {
    throw const SeanimeFormatException(SeanimeFormatErrorKind.manifestNoCode);
  }
  if (payload.trim().isEmpty && payloadUri.isNotEmpty) {
    final uri = Uri.tryParse(payloadUri);
    if (uri == null || !isPublicHttpsUrl(uri)) {
      throw const SeanimeFormatException(SeanimeFormatErrorKind.codeUrlNotPublicHttps);
    }
  }
  final rawConfig = decoded['userConfig'];
  return SeanimeManifest(
    id: id,
    name: _text(decoded['name']).isEmpty ? id : _text(decoded['name']),
    version: _text(decoded['version']),
    type: type,
    language: _text(decoded['language']).toLowerCase(),
    lang: _text(decoded['lang']),
    payload: payload,
    payloadUri: payloadUri,
    userConfig: rawConfig is Map
        ? SeanimeUserConfig.fromJson(rawConfig)
        : const SeanimeUserConfig(),
    description: _text(decoded['description']),
    author: _text(decoded['author']),
    icon: _publicIcon(decoded['icon']),
  );
}
