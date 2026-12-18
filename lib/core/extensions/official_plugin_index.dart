import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Official plugin index v2 (managed extensions, stage 1.1).
///
/// The official index is data, never code. Schema v2 binds every entry
/// document to its manifest with a required `entrySha256`, closing the
/// install-time TOFU gap of index v1 (the artifact was hash-bound, the
/// entry was pinned as-is at install). Parsing is strict and fail-closed:
/// unknown fields, duplicate JSON keys (including nested), credential
/// fields, a non-official base URL, malformed hashes, duplicate ids, a
/// stale `generatedAt` (older than [officialPluginIndexMaxAge]) or one
/// from the future all reject the whole index.
///
/// This module is pure Dart with no network or file IO: the generator
/// (`tool/generate_official_plugin_index.dart`) builds the index from the
/// seed registry plus the exact artifact/entry bytes, and install/load
/// callers verify downloaded bytes against the manifest hashes before
/// interpreting anything. Arbitrary third-party code is never run here.
const String hutatsuOfficialPluginBaseUrl =
    'https://hutatsu-assets.njirlah.workers.dev/ext-index/plugins/';
const String hutatsuOfficialPluginIndexUrl =
    '${hutatsuOfficialPluginBaseUrl}index.json';

const int officialPluginIndexSchemaVersion = 2;

/// The app refuses an index older than this; republish is mandatory
/// before `generatedAt + officialPluginIndexMaxAge`.
const Duration officialPluginIndexMaxAge = Duration(days: 30);

/// Scheduled republish becomes due well before the hard expiry so a
/// failed run still leaves margin (weekly automation + 9 days slack).
const Duration officialPluginIndexRepublishAfter = Duration(days: 21);

const int officialPluginIndexMaxBytes = 1024 * 1024;
const int officialPluginEntryMaxBytes = 1024 * 1024;
const int officialPluginArtifactMaxBytes = 16 * 1024 * 1024;
const int officialPluginIndexMaxEntries = 256;

enum OfficialPluginIndexReject {
  tooLarge,
  malformed,
  duplicateKey,
  unknownField,
  missingField,
  credentialField,
  badSchemaVersion,
  badGeneratedAt,
  staleIndex,
  futureIndex,
  badBaseUrl,
  badId,
  duplicateId,
  badName,
  badVersion,
  badKind,
  badCapability,
  badPath,
  duplicatePath,
  badUrl,
  badSha256,
  badEntrySha256,
  hashMismatch,
  entryHashMismatch,
  identityMismatch,
  hookNotInCapabilities,
  badRuntime,
}

class OfficialPluginIndexException implements Exception {
  const OfficialPluginIndexException(this.reject, this.message);

  final OfficialPluginIndexReject reject;
  final String message;

  @override
  String toString() => 'OfficialPluginIndexException($reject): $message';
}

Never _reject(OfficialPluginIndexReject reject, String message) =>
    throw OfficialPluginIndexException(reject, message);

class OfficialPluginIndexEntry {
  const OfficialPluginIndexEntry({
    required this.id,
    required this.name,
    required this.version,
    required this.kind,
    required this.capabilities,
    required this.entryUrl,
    required this.artifactUrl,
    required this.sha256,
    required this.entrySha256,
    required this.nsfw,
    required this.minAppVersion,
    required this.author,
    required this.homepage,
  });

  final String id;
  final String name;
  final String version;
  final String kind;
  final List<String> capabilities;
  final String entryUrl;
  final String artifactUrl;

  /// SHA-256 of the exact artifact bytes.
  final String sha256;

  /// SHA-256 of the exact entry bytes (schema v2; absent in v1).
  final String entrySha256;
  final bool nsfw;
  final String minAppVersion;
  final String author;
  final String homepage;
}

class OfficialPluginIndex {
  const OfficialPluginIndex({required this.generatedAt, required this.entries});

  final DateTime generatedAt;
  final List<OfficialPluginIndexEntry> entries;

  /// Hard deadline: the index must be republished before this instant.
  DateTime get expiresAt => generatedAt.add(officialPluginIndexMaxAge);

  /// When scheduled republish becomes due (before [expiresAt]).
  DateTime get republishDueAt =>
      generatedAt.add(officialPluginIndexRepublishAfter);

  bool republishDue(DateTime now) => !now.isBefore(republishDueAt);
}

final RegExp _idPattern = RegExp(r'^[a-z0-9]+(\.[a-z0-9]+)+$');
final RegExp _versionPattern = RegExp(r'^\d+\.\d+\.\d+$');
final RegExp _identifierPattern = RegExp(r'^[A-Za-z][A-Za-z0-9]*$');
final RegExp _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');

const Set<String> _credentialFields = {
  'password',
  'passwd',
  'token',
  'accesstoken',
  'refreshtoken',
  'secret',
  'apikey',
  'credential',
  'credentials',
  'authorization',
  'cookie',
  'privatekey',
  'clientsecret',
};

String _normalizeField(String key) =>
    key.toLowerCase().replaceAll(RegExp(r'[_\-]'), '');

void _rejectCredentialFields(Object? node) {
  if (node is Map) {
    for (final entry in node.entries) {
      final key = entry.key;
      if (key is String &&
          _credentialFields.contains(_normalizeField(key))) {
        _reject(
          OfficialPluginIndexReject.credentialField,
          'credential field "$key" is not allowed',
        );
      }
      _rejectCredentialFields(entry.value);
    }
  } else if (node is List) {
    for (final item in node) {
      _rejectCredentialFields(item);
    }
  }
}

/// Scans raw JSON text for duplicate keys inside any single object.
/// `jsonDecode` stays the authority on JSON validity; this only adds the
/// duplicate detection it silently drops.
bool _hasDuplicateKeys(String text) {
  var i = 0;
  final n = text.length;

  String? readString() {
    if (i >= n || text[i] != '"') return null;
    i++;
    final buffer = StringBuffer();
    while (i < n) {
      final ch = text[i];
      if (ch == r'\') {
        if (i + 1 >= n) return null;
        final esc = text[i + 1];
        if (esc == 'u' && i + 5 < n) {
          final code = int.tryParse(text.substring(i + 2, i + 6), radix: 16);
          if (code == null) return null;
          buffer.writeCharCode(code);
          i += 6;
        } else {
          buffer.write(esc);
          i += 2;
        }
      } else if (ch == '"') {
        i++;
        return buffer.toString();
      } else {
        buffer.write(ch);
        i++;
      }
    }
    return null;
  }

  void skipWhitespaceAndSeparators() {
    while (i < n && ' \t\n\r,:'.contains(text[i])) {
      i++;
    }
  }

  // Stack of object key sets; null marks an array context.
  final stack = <Set<String>?>[];
  var expectingKey = false;
  while (i < n) {
    skipWhitespaceAndSeparators();
    if (i >= n) break;
    final ch = text[i];
    if (ch == '{') {
      stack.add(<String>{});
      expectingKey = true;
      i++;
    } else if (ch == '[') {
      stack.add(null);
      expectingKey = false;
      i++;
    } else if (ch == '}' || ch == ']') {
      if (stack.isNotEmpty) stack.removeLast();
      // A closed container was a value; inside a parent object the
      // next string is a key again.
      expectingKey = stack.isNotEmpty && stack.last != null;
      i++;
    } else if (ch == '"') {
      final value = readString();
      if (value == null) return false;
      if (expectingKey && stack.isNotEmpty && stack.last != null) {
        if (!stack.last!.add(value)) return true;
        expectingKey = false;
      } else if (stack.isNotEmpty && stack.last != null) {
        // A string value inside an object: next string is a key again.
        expectingKey = true;
      }
    } else {
      // Number / true / false / null literal.
      while (i < n && !' \t\n\r,}]'.contains(text[i])) {
        i++;
      }
      if (stack.isNotEmpty && stack.last != null) expectingKey = true;
    }
  }
  return false;
}

Object? _strictJsonDecode(List<int> bytes, int maxBytes, String what) {
  if (bytes.length > maxBytes) {
    _reject(OfficialPluginIndexReject.tooLarge, '$what exceeds size cap');
  }
  final String text;
  try {
    text = utf8.decode(bytes);
  } on FormatException {
    _reject(OfficialPluginIndexReject.malformed, '$what is not valid UTF-8');
  }
  if (_hasDuplicateKeys(text)) {
    _reject(OfficialPluginIndexReject.duplicateKey, '$what has duplicate keys');
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(text);
  } on FormatException {
    _reject(OfficialPluginIndexReject.malformed, '$what is not valid JSON');
  }
  _rejectCredentialFields(decoded);
  return decoded;
}

Map<String, Object?> _closedMap(
  Object? node,
  Set<String> allowed,
  String what,
) {
  if (node is! Map) {
    _reject(OfficialPluginIndexReject.malformed, '$what must be an object');
  }
  final result = <String, Object?>{};
  for (final entry in node.entries) {
    final key = entry.key;
    if (key is! String || !allowed.contains(key)) {
      _reject(
        OfficialPluginIndexReject.unknownField,
        '$what has unknown field "$key"',
      );
    }
    result[key] = entry.value;
  }
  for (final field in allowed) {
    if (!result.containsKey(field)) {
      _reject(
        OfficialPluginIndexReject.missingField,
        '$what is missing field "$field"',
      );
    }
  }
  return result;
}

String _stringField(
  Map<String, Object?> map,
  String field,
  OfficialPluginIndexReject reject, {
  int maxLength = 256,
}) {
  final value = map[field];
  if (value is! String || value.isEmpty || value.length > maxLength) {
    _reject(reject, 'field "$field" must be a non-empty string');
  }
  return value;
}

List<String> _capabilitiesField(Map<String, Object?> map) {
  final value = map['capabilities'];
  if (value is! List || value.isEmpty || value.length > 32) {
    _reject(
      OfficialPluginIndexReject.badCapability,
      'capabilities must be a non-empty list',
    );
  }
  final capabilities = <String>[];
  for (final item in value) {
    if (item is! String ||
        !_identifierPattern.hasMatch(item) ||
        capabilities.contains(item)) {
      _reject(
        OfficialPluginIndexReject.badCapability,
        'invalid or duplicate capability "$item"',
      );
    }
    capabilities.add(item);
  }
  return List.unmodifiable(capabilities);
}

void _validateIdentityFields(Map<String, Object?> map) {
  final id = _stringField(map, 'id', OfficialPluginIndexReject.badId);
  if (!_idPattern.hasMatch(id)) {
    _reject(OfficialPluginIndexReject.badId, 'invalid plugin id "$id"');
  }
  _stringField(map, 'name', OfficialPluginIndexReject.badName);
  final version =
      _stringField(map, 'version', OfficialPluginIndexReject.badVersion);
  if (!_versionPattern.hasMatch(version)) {
    _reject(OfficialPluginIndexReject.badVersion, 'invalid version');
  }
  final kind = _stringField(map, 'kind', OfficialPluginIndexReject.badKind);
  if (!_identifierPattern.hasMatch(kind)) {
    _reject(OfficialPluginIndexReject.badKind, 'invalid kind');
  }
  final minApp = _stringField(
    map,
    'minAppVersion',
    OfficialPluginIndexReject.badVersion,
  );
  if (!_versionPattern.hasMatch(minApp)) {
    _reject(OfficialPluginIndexReject.badVersion, 'invalid minAppVersion');
  }
  _stringField(map, 'author', OfficialPluginIndexReject.badName);
  final homepage =
      _stringField(map, 'homepage', OfficialPluginIndexReject.badUrl);
  final homepageUri = Uri.tryParse(homepage);
  if (homepageUri == null ||
      homepageUri.scheme != 'https' ||
      homepageUri.host.isEmpty ||
      homepageUri.userInfo.isNotEmpty) {
    _reject(OfficialPluginIndexReject.badUrl, 'homepage must be https');
  }
  if (map['nsfw'] is! bool) {
    _reject(OfficialPluginIndexReject.malformed, 'nsfw must be a boolean');
  }
}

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

OfficialPluginIndexEntry _parseManifest(Object? node) {
  final map = _closedMap(node, _manifestFields, 'index entry');
  if (map['schemaVersion'] != officialPluginIndexSchemaVersion) {
    _reject(
      OfficialPluginIndexReject.badSchemaVersion,
      'entry schemaVersion must be $officialPluginIndexSchemaVersion',
    );
  }
  _validateIdentityFields(map);
  final entryUrl = _stringField(map, 'entry', OfficialPluginIndexReject.badUrl);
  final artifactUrl =
      _stringField(map, 'artifact', OfficialPluginIndexReject.badUrl);
  for (final url in [entryUrl, artifactUrl]) {
    // Official content is pinned to the official prefix: a manifest in
    // the official index may not redirect downloads to another host.
    if (!url.startsWith(hutatsuOfficialPluginBaseUrl) ||
        url.contains('..') ||
        url.contains('%') ||
        url.contains('\\') ||
        !url.endsWith('.json')) {
      _reject(
        OfficialPluginIndexReject.badUrl,
        'official entry/artifact URL outside the official prefix',
      );
    }
  }
  if (entryUrl == artifactUrl) {
    _reject(OfficialPluginIndexReject.badUrl, 'entry and artifact must differ');
  }
  final sha = _stringField(map, 'sha256', OfficialPluginIndexReject.badSha256);
  if (!_sha256Pattern.hasMatch(sha)) {
    _reject(OfficialPluginIndexReject.badSha256, 'sha256 must be lowercase hex');
  }
  final entrySha = _stringField(
    map,
    'entrySha256',
    OfficialPluginIndexReject.badEntrySha256,
  );
  if (!_sha256Pattern.hasMatch(entrySha)) {
    _reject(
      OfficialPluginIndexReject.badEntrySha256,
      'entrySha256 must be lowercase hex',
    );
  }
  return OfficialPluginIndexEntry(
    id: map['id']! as String,
    name: map['name']! as String,
    version: map['version']! as String,
    kind: map['kind']! as String,
    capabilities: _capabilitiesField(map),
    entryUrl: entryUrl,
    artifactUrl: artifactUrl,
    sha256: sha,
    entrySha256: entrySha,
    nsfw: map['nsfw']! as bool,
    minAppVersion: map['minAppVersion']! as String,
    author: map['author']! as String,
    homepage: map['homepage']! as String,
  );
}

/// Parses and validates an official index v2 document, fail-closed.
/// [now] defaults to the current UTC time; freshness is always checked.
OfficialPluginIndex parseOfficialPluginIndex(
  List<int> bytes, {
  DateTime? now,
}) {
  final decoded = _strictJsonDecode(
    bytes,
    officialPluginIndexMaxBytes,
    'official index',
  );
  final map = _closedMap(
    decoded,
    const {'schemaVersion', 'generatedAt', 'plugins'},
    'official index',
  );
  if (map['schemaVersion'] != officialPluginIndexSchemaVersion) {
    _reject(
      OfficialPluginIndexReject.badSchemaVersion,
      'index schemaVersion must be $officialPluginIndexSchemaVersion '
      '(v1 indexes without entrySha256 are refused)',
    );
  }
  final generatedRaw = _stringField(
    map,
    'generatedAt',
    OfficialPluginIndexReject.badGeneratedAt,
  );
  final generatedAt = DateTime.tryParse(generatedRaw)?.toUtc();
  if (generatedAt == null || !generatedRaw.endsWith('Z')) {
    _reject(
      OfficialPluginIndexReject.badGeneratedAt,
      'generatedAt must be an ISO-8601 UTC timestamp',
    );
  }
  final effectiveNow = (now ?? DateTime.now().toUtc()).toUtc();
  if (generatedAt.isAfter(effectiveNow.add(const Duration(minutes: 5)))) {
    _reject(OfficialPluginIndexReject.futureIndex, 'index is from the future');
  }
  if (effectiveNow.difference(generatedAt) > officialPluginIndexMaxAge) {
    _reject(
      OfficialPluginIndexReject.staleIndex,
      'index is older than ${officialPluginIndexMaxAge.inDays} days; '
      'republish is overdue',
    );
  }
  final plugins = map['plugins'];
  if (plugins is! List ||
      plugins.isEmpty ||
      plugins.length > officialPluginIndexMaxEntries) {
    _reject(
      OfficialPluginIndexReject.malformed,
      'plugins must be a non-empty list',
    );
  }
  final entries = <OfficialPluginIndexEntry>[];
  final ids = <String>{};
  final urls = <String>{};
  for (final node in plugins) {
    final entry = _parseManifest(node);
    if (!ids.add(entry.id)) {
      _reject(
        OfficialPluginIndexReject.duplicateId,
        'duplicate plugin id "${entry.id}"',
      );
    }
    if (!urls.add(entry.entryUrl) || !urls.add(entry.artifactUrl)) {
      _reject(
        OfficialPluginIndexReject.duplicatePath,
        'duplicate entry/artifact URL',
      );
    }
    entries.add(entry);
  }
  return OfficialPluginIndex(
    generatedAt: generatedAt,
    entries: List.unmodifiable(entries),
  );
}

String officialPluginSha256Hex(List<int> bytes) =>
    sha256.convert(bytes).toString();

/// Verifies artifact bytes against the manifest hash before any use.
void verifyOfficialPluginArtifactBytes(
  OfficialPluginIndexEntry entry,
  List<int> bytes,
) {
  if (bytes.length > officialPluginArtifactMaxBytes) {
    _reject(OfficialPluginIndexReject.tooLarge, 'artifact exceeds size cap');
  }
  if (officialPluginSha256Hex(bytes) != entry.sha256) {
    _reject(
      OfficialPluginIndexReject.hashMismatch,
      'artifact bytes do not match manifest sha256',
    );
  }
}

/// Verifies entry bytes against `entrySha256` first (unbound bytes are
/// never interpreted), then parses the declarative entry and binds its
/// identity and hooks to the manifest. Returns the declared hooks.
List<String> verifyOfficialPluginEntryBytes(
  OfficialPluginIndexEntry entry,
  List<int> bytes,
) {
  if (bytes.length > officialPluginEntryMaxBytes) {
    _reject(OfficialPluginIndexReject.tooLarge, 'entry exceeds size cap');
  }
  if (officialPluginSha256Hex(bytes) != entry.entrySha256) {
    _reject(
      OfficialPluginIndexReject.entryHashMismatch,
      'entry bytes do not match manifest entrySha256',
    );
  }
  final decoded = _strictJsonDecode(bytes, officialPluginEntryMaxBytes, 'entry');
  final map = _closedMap(
    decoded,
    const {'schemaVersion', 'id', 'entrypoint', 'hooks'},
    'entry',
  );
  if (map['schemaVersion'] != 1) {
    _reject(OfficialPluginIndexReject.badSchemaVersion, 'entry schemaVersion');
  }
  if (map['id'] != entry.id) {
    _reject(
      OfficialPluginIndexReject.identityMismatch,
      'entry id does not match manifest id',
    );
  }
  if (map['entrypoint'] != 'declarative') {
    _reject(
      OfficialPluginIndexReject.badRuntime,
      'only declarative entries are accepted',
    );
  }
  final hooksNode = map['hooks'];
  if (hooksNode is! List || hooksNode.isEmpty || hooksNode.length > 32) {
    _reject(OfficialPluginIndexReject.badCapability, 'hooks must be non-empty');
  }
  final hooks = <String>[];
  for (final hook in hooksNode) {
    if (hook is! String || hooks.contains(hook)) {
      _reject(OfficialPluginIndexReject.badCapability, 'invalid hook');
    }
    if (!entry.capabilities.contains(hook)) {
      _reject(
        OfficialPluginIndexReject.hookNotInCapabilities,
        'hook "$hook" is not in manifest capabilities',
      );
    }
    hooks.add(hook);
  }
  return List.unmodifiable(hooks);
}

const Set<String> _registryFields = {'schemaVersion', 'baseUrl', 'plugins'};
const Set<String> _registryPluginFields = {
  'id',
  'name',
  'version',
  'kind',
  'capabilities',
  'entryPath',
  'artifactPath',
  'nsfw',
  'minAppVersion',
  'author',
  'homepage',
};

void _validateRelativePath(String path) {
  final segments = path.split('/');
  if (path.isEmpty ||
      path.startsWith('/') ||
      path.contains('\\') ||
      path.contains('%') ||
      !path.endsWith('.json') ||
      segments.length < 2 ||
      segments.any((s) => s.isEmpty || s == '.' || s == '..')) {
    _reject(
      OfficialPluginIndexReject.badPath,
      'invalid seed path "$path"',
    );
  }
}

/// Builds the index v2 document (JSON-ready map) from the seed registry
/// and the exact artifact/entry bytes. Hashes are always computed here
/// from bytes; the registry never carries a hash that could drift.
/// [artifactBytesByPath]/[entryBytesByPath] are keyed by registry path.
Map<String, Object?> buildOfficialPluginIndex({
  required List<int> registryBytes,
  required Map<String, List<int>> artifactBytesByPath,
  required Map<String, List<int>> entryBytesByPath,
  required DateTime generatedAt,
}) {
  final decoded = _strictJsonDecode(
    registryBytes,
    officialPluginIndexMaxBytes,
    'registry',
  );
  final registry = _closedMap(decoded, _registryFields, 'registry');
  if (registry['schemaVersion'] != officialPluginIndexSchemaVersion) {
    _reject(
      OfficialPluginIndexReject.badSchemaVersion,
      'registry schemaVersion must be $officialPluginIndexSchemaVersion',
    );
  }
  if (registry['baseUrl'] != hutatsuOfficialPluginBaseUrl) {
    _reject(
      OfficialPluginIndexReject.badBaseUrl,
      'registry baseUrl must be the pinned official base URL',
    );
  }
  final plugins = registry['plugins'];
  if (plugins is! List ||
      plugins.isEmpty ||
      plugins.length > officialPluginIndexMaxEntries) {
    _reject(OfficialPluginIndexReject.malformed, 'registry plugins list');
  }
  final ids = <String>{};
  final paths = <String>{};
  final manifests = <Map<String, Object?>>[];
  for (final node in plugins) {
    final plugin = _closedMap(node, _registryPluginFields, 'registry plugin');
    _validateIdentityFields(plugin);
    final capabilities = _capabilitiesField(plugin);
    final id = plugin['id']! as String;
    if (!ids.add(id)) {
      _reject(OfficialPluginIndexReject.duplicateId, 'duplicate id "$id"');
    }
    final entryPath = _stringField(
      plugin,
      'entryPath',
      OfficialPluginIndexReject.badPath,
    );
    final artifactPath = _stringField(
      plugin,
      'artifactPath',
      OfficialPluginIndexReject.badPath,
    );
    _validateRelativePath(entryPath);
    _validateRelativePath(artifactPath);
    if (entryPath == artifactPath ||
        !paths.add(entryPath) ||
        !paths.add(artifactPath)) {
      _reject(OfficialPluginIndexReject.duplicatePath, 'duplicate seed path');
    }
    final artifactBytes = artifactBytesByPath[artifactPath];
    final entryBytes = entryBytesByPath[entryPath];
    if (artifactBytes == null || entryBytes == null) {
      _reject(
        OfficialPluginIndexReject.malformed,
        'seed bytes missing for "$id"',
      );
    }
    if (artifactBytes.length > officialPluginArtifactMaxBytes ||
        entryBytes.length > officialPluginEntryMaxBytes) {
      _reject(OfficialPluginIndexReject.tooLarge, 'seed file exceeds cap');
    }
    final manifest = <String, Object?>{
      'schemaVersion': officialPluginIndexSchemaVersion,
      'id': id,
      'name': plugin['name'],
      'version': plugin['version'],
      'kind': plugin['kind'],
      'capabilities': capabilities,
      'entry': '$hutatsuOfficialPluginBaseUrl$entryPath',
      'artifact': '$hutatsuOfficialPluginBaseUrl$artifactPath',
      'sha256': officialPluginSha256Hex(artifactBytes),
      'entrySha256': officialPluginSha256Hex(entryBytes),
      'nsfw': plugin['nsfw'],
      'minAppVersion': plugin['minAppVersion'],
      'author': plugin['author'],
      'homepage': plugin['homepage'],
    };
    // The built manifest must pass the same parser the app uses, and the
    // seed entry/artifact must bind to it (identity + hooks subset).
    final parsed = _parseManifest(manifest);
    verifyOfficialPluginEntryBytes(parsed, entryBytes);
    _verifyArtifactIdentity(parsed, artifactBytes);
    manifests.add(manifest);
  }
  final generatedUtc = generatedAt.toUtc();
  final document = <String, Object?>{
    'schemaVersion': officialPluginIndexSchemaVersion,
    'generatedAt': _formatGeneratedAt(generatedUtc),
    'plugins': manifests,
  };
  // Round-trip through the app parser (freshness judged at generatedAt).
  parseOfficialPluginIndex(
    utf8.encode(jsonEncode(document)),
    now: generatedUtc,
  );
  return document;
}

void _verifyArtifactIdentity(
  OfficialPluginIndexEntry entry,
  List<int> artifactBytes,
) {
  verifyOfficialPluginArtifactBytes(entry, artifactBytes);
  final decoded = _strictJsonDecode(
    artifactBytes,
    officialPluginArtifactMaxBytes,
    'artifact',
  );
  if (decoded is! Map) {
    _reject(OfficialPluginIndexReject.malformed, 'artifact must be an object');
  }
  if (decoded['id'] != entry.id ||
      decoded['version'] != entry.version ||
      decoded['kind'] != entry.kind ||
      decoded['runtime'] != 'declarative') {
    _reject(
      OfficialPluginIndexReject.identityMismatch,
      'artifact identity does not match registry',
    );
  }
  final capabilities = decoded['capabilities'];
  if (capabilities is! List ||
      capabilities.length != entry.capabilities.length ||
      !capabilities.every(entry.capabilities.contains)) {
    _reject(
      OfficialPluginIndexReject.identityMismatch,
      'artifact capabilities do not match registry',
    );
  }
}

String _formatGeneratedAt(DateTime utc) {
  final iso = utc.toIso8601String();
  // Whole seconds, e.g. 2026-12-18T07:17:45Z (matches index v1 shape).
  return '${iso.substring(0, 19)}Z';
}

/// Canonical index file bytes: 2-space indent + trailing newline.
List<int> encodeOfficialPluginIndex(Map<String, Object?> document) =>
    utf8.encode('${const JsonEncoder.withIndent('  ').convert(document)}\n');
