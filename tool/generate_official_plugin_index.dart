/// Generator index plugin resmi Hutatsu.
///
/// Sumber kebenaran: `plugins/official/registry.json` +
/// byte artefak/entry di bawah `plugins/official/`.
/// Registry TIDAK menyimpan sha256: hash dihitung di sini
/// dari byte artefak persis, lalu manifest dibangun dari
/// `baseUrl` + path relatif dan divalidasi parser plugin
/// yang sama dengan aplikasi (manifest + index utuh).
/// Fail-closed: field tak dikenal, path traversal/
/// absolut, id/path duplikat, artefak/entry hilang atau
/// tidak cocok registry = exit nonzero, tidak menulis.
/// baseUrl registry wajib persis turunan konstanta
/// bawaan aplikasi [hutatsuPluginOfficialIndexUrl]
/// (host/prefix/port lain ditolak, index resmi tidak
/// bisa dialihkan registry), dan symlink di mana pun
/// di bawah plugins/official/ ditolak: byte yang
/// di-hash/ditulis wajib file reguler di dalam repo.
///
/// Pakai:
///   dart run tool/generate_official_plugin_index.dart
///   dart run tool/generate_official_plugin_index.dart --check
///
/// `--check` memvalidasi `plugins/official/index.json`
/// ter-commit cocok registry + hash artefak (generatedAt
/// diabaikan selain format ketatnya) tanpa menulis.
///
/// generatedAt ditulis UTC format ketat berzona
/// `YYYY-MM-DDTHH:MM:SSZ` yang diterima parser index.
/// Index basi sesudah 30 hari menurut gate aplikasi,
/// jadi publish ulang (generate + unggah) wajib sebelum
/// itu; lihat plugins/official/README.md.
library;

import 'dart:convert';
import 'dart:io';

import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

const Set<String> _registryFields = {'schemaVersion', 'baseUrl', 'plugins'};
const Set<String> _pluginFields = {
  'id',
  'name',
  'version',
  'kind',
  'capabilities',
  'nsfw',
  'minAppVersion',
  'author',
  'homepage',
  'artifactPath',
  'entryPath',
};
const Set<String> _pluginRequiredFields = {
  'id',
  'name',
  'version',
  'kind',
  'capabilities',
  'nsfw',
  'minAppVersion',
  'artifactPath',
  'entryPath',
};
const Set<String> _artifactFields = {
  'schemaVersion',
  'id',
  'kind',
  'version',
  'capabilities',
  'runtime',
  'provides',
};
const Set<String> _entryFields = {
  'schemaVersion',
  'id',
  'entrypoint',
  'hooks',
};

/// Cap sama dengan seam pemasangan aplikasi: artefak
/// 16 MiB, entry 1 MiB. Artefak/entry kosong ditolak.
const int _artifactMaxBytes = 16 * 1024 * 1024;
const int _entryMaxBytes = 1024 * 1024;

/// Cap registry/index JSON sebelum dibaca penuh.
const int _jsonMaxBytes = 1024 * 1024;

/// baseUrl satu-satunya yang sah: turunan konstanta
/// bawaan aplikasi, bukan pilihan registry. Sinkron
/// otomatis karena diimpor dari lib yang sama.
final String _officialBaseUrl = hutatsuPluginOfficialIndexUrl.substring(
  0,
  hutatsuPluginOfficialIndexUrl.length - '/index.json'.length,
);

/// Allowlist tertutup provides artefak deklaratif.
const Set<String> _providesAllowed = {
  'poster',
  'rating',
  'lyrics',
  'recommendations',
};

/// Path kanonik plugins/official/ sesudah symlink
/// direktori diverifikasi; semua file wajib ter-resolve
/// di bawahnya.
late final String _officialCanonical;

Never _fail(String message) {
  stderr.writeln('generate_official_plugin_index: $message');
  exit(1);
}

Directory _repoRoot() {
  final script = File.fromUri(Platform.script);
  // tool/generate_official_plugin_index.dart -> root repo.
  return script.parent.parent;
}

/// Tolak symlink dan bukan-file-reguler, verifikasi
/// path ter-resolve tetap di bawah plugins/official/,
/// dan cap ukuran dari stat SEBELUM baca penuh.
void _requireRegularFile(File file, String label, int maxBytes) {
  final type = FileSystemEntity.typeSync(file.path, followLinks: false);
  if (type == FileSystemEntityType.link) {
    _fail('$label adalah symlink, ditolak: ${file.path}');
  }
  if (type != FileSystemEntityType.file) {
    _fail('$label tidak ditemukan/bukan file reguler: ${file.path}');
  }
  final resolved = file.resolveSymbolicLinksSync();
  if (!resolved.startsWith('$_officialCanonical/')) {
    _fail('$label ter-resolve di luar plugins/official/: $resolved');
  }
  final size = file.statSync().size;
  if (size > maxBytes) {
    _fail('$label melebihi cap $maxBytes byte: ${file.path}');
  }
}

Map<String, dynamic> _readJsonObject(
  File file,
  String label, {
  int maxBytes = _jsonMaxBytes,
}) {
  _requireRegularFile(file, label, maxBytes);
  final raw = file.readAsStringSync();
  final scan = hutatsuPluginScanJsonKeys(raw);
  if (scan == HutatsuPluginJsonKeyScan.duplicate) {
    _fail('$label memuat kunci JSON duplikat');
  }
  if (scan == HutatsuPluginJsonKeyScan.malformed) {
    _fail('$label bukan JSON yang sah');
  }
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    _fail('$label bukan JSON yang sah');
  }
  if (decoded is! Map<String, dynamic>) {
    _fail('$label wajib objek JSON');
  }
  if (hutatsuPluginHasCredentialField(decoded)) {
    _fail('$label tidak boleh membawa field kredensial');
  }
  return decoded;
}

void _checkFields(
  Map<String, dynamic> map,
  Set<String> allowed,
  Set<String> required,
  String label,
) {
  for (final key in map.keys) {
    if (!allowed.contains(key)) {
      _fail('$label memuat field tak dikenal: $key');
    }
  }
  for (final key in required) {
    if (!map.containsKey(key)) {
      _fail('$label kekurangan field wajib: $key');
    }
  }
}

String _stringField(Map<String, dynamic> map, String key, String label) {
  final value = map[key];
  if (value is! String || value.isEmpty) {
    _fail('$label.$key wajib string tidak kosong');
  }
  return value;
}

/// Path relatif aman di bawah plugins/official/: tanpa
/// absolut, traversal, segmen kosong/`.`/`..`, backslash,
/// query/fragmen, atau segmen berbentuk kredensial.
String _relativePath(String raw, String label) {
  if (raw.startsWith('/') ||
      raw.endsWith('/') ||
      raw.contains('\\') ||
      raw.contains('?') ||
      raw.contains('#') ||
      raw.contains('%')) {
    _fail('$label bukan path relatif bersih: $raw');
  }
  final segments = raw.split('/');
  if (segments.length < 2) {
    _fail('$label wajib path bersarang di folder plugin: $raw');
  }
  for (final segment in segments) {
    if (segment.isEmpty || segment == '.' || segment == '..') {
      _fail('$label memuat segmen traversal/kosong: $raw');
    }
    if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*$').hasMatch(segment)) {
      _fail('$label memuat segmen tidak sah: $raw');
    }
    if (hutatsuPluginIsCredentialName(segment)) {
      _fail('$label memuat segmen berbentuk kredensial: $raw');
    }
  }
  if (!raw.endsWith('.json')) {
    _fail('$label wajib berkas .json: $raw');
  }
  return raw;
}

List<int> _readBytes(File file, String label, int maxBytes) {
  _requireRegularFile(file, label, maxBytes);
  final bytes = file.readAsBytesSync();
  if (bytes.isEmpty) _fail('$label kosong: ${file.path}');
  return bytes;
}

bool _stringListEquals(Object? value, List<String> expected) {
  if (value is! List || value.length != expected.length) return false;
  for (var i = 0; i < expected.length; i++) {
    if (value[i] != expected[i]) return false;
  }
  return true;
}

/// Artefak deklaratif jujur: identitasnya wajib cocok
/// registry, runtime deklaratif (eksekusi plugin belum
/// ada), tanpa field di luar daftar tertutup.
void _validateArtifact(
  Directory officialDir,
  String artifactPath,
  Map<String, dynamic> plugin,
  List<String> capabilities,
) {
  final file = File('${officialDir.path}/$artifactPath');
  final artifact = _readJsonObject(
    file,
    'artefak $artifactPath',
    maxBytes: _artifactMaxBytes,
  );
  _checkFields(
    artifact,
    _artifactFields,
    _artifactFields,
    'artefak $artifactPath',
  );
  if (artifact['schemaVersion'] != 1 ||
      artifact['id'] != plugin['id'] ||
      artifact['kind'] != plugin['kind'] ||
      artifact['version'] != plugin['version'] ||
      artifact['runtime'] != 'declarative' ||
      !_stringListEquals(artifact['capabilities'], capabilities)) {
    _fail('artefak $artifactPath tidak cocok registry');
  }
  final provides = artifact['provides'];
  if (provides is! List ||
      provides.isEmpty ||
      provides.any(
        (item) => item is! String || !_providesAllowed.contains(item),
      ) ||
      provides.toSet().length != provides.length) {
    _fail(
      'artefak $artifactPath.provides wajib subset allowlist '
      '$_providesAllowed tanpa duplikat',
    );
  }
}

void _validateEntry(
  Directory officialDir,
  String entryPath,
  Map<String, dynamic> plugin,
  List<String> capabilities,
) {
  final file = File('${officialDir.path}/$entryPath');
  final entry = _readJsonObject(file, 'entry $entryPath');
  _checkFields(entry, _entryFields, _entryFields, 'entry $entryPath');
  if (entry['schemaVersion'] != 1 ||
      entry['id'] != plugin['id'] ||
      entry['entrypoint'] != 'declarative') {
    _fail('entry $entryPath tidak cocok registry');
  }
  final hooks = entry['hooks'];
  if (hooks is! List ||
      hooks.isEmpty ||
      hooks.any((hook) => hook is! String || !capabilities.contains(hook)) ||
      hooks.toSet().length != hooks.length) {
    _fail(
      'entry $entryPath.hooks wajib subset capabilities '
      'registry tanpa duplikat',
    );
  }
}

String _formatGeneratedAt(DateTime utc) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${utc.year.toString().padLeft(4, '0')}-${two(utc.month)}-'
      '${two(utc.day)}T${two(utc.hour)}:${two(utc.minute)}:'
      '${two(utc.second)}Z';
}

bool _deepEquals(Object? a, Object? b) {
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (!b.containsKey(key) || !_deepEquals(a[key], b[key])) {
        return false;
      }
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_deepEquals(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

void main(List<String> args) {
  final checkOnly = args.length == 1 && args.single == '--check';
  if (args.isNotEmpty && !checkOnly) {
    stderr.writeln(
      'Pakai: dart run tool/generate_official_plugin_index.dart [--check]',
    );
    exit(2);
  }

  final root = _repoRoot();
  final officialDir = Directory('${root.path}/plugins/official');
  // Direktori plugins/official sendiri tidak boleh
  // symlink: path kanoniknya wajib persis di bawah
  // root repo ter-resolve.
  final rootCanonical = root.resolveSymbolicLinksSync();
  _officialCanonical = officialDir.resolveSymbolicLinksSync();
  if (_officialCanonical != '$rootCanonical/plugins/official') {
    _fail(
      'plugins/official ter-resolve di luar repo '
      '(symlink?): $_officialCanonical',
    );
  }
  final registryFile = File('${officialDir.path}/registry.json');
  final indexFile = File('${officialDir.path}/index.json');

  final registry = _readJsonObject(registryFile, 'registry.json');
  _checkFields(registry, _registryFields, _registryFields, 'registry.json');
  if (registry['schemaVersion'] != 1) {
    _fail('registry.json.schemaVersion wajib 1');
  }
  final baseUrl = _stringField(registry, 'baseUrl', 'registry.json');
  // Pin persis: host/prefix/port lain (termasuk prefix
  // lain di host resmi) ditolak, registry tidak bisa
  // mengalihkan index resmi ke sumber lain.
  if (baseUrl != _officialBaseUrl) {
    _fail(
      'registry.json.baseUrl wajib persis $_officialBaseUrl, '
      'bukan $baseUrl',
    );
  }
  final rawPlugins = registry['plugins'];
  if (rawPlugins is! List || rawPlugins.isEmpty) {
    _fail('registry.json.plugins wajib daftar tidak kosong');
  }
  if (rawPlugins.length > hutatsuPluginIndexMaxPlugins) {
    _fail('registry.json.plugins melebihi cap index');
  }

  final manifests = <Map<String, dynamic>>[];
  final seenIds = <String>{};
  final seenPaths = <String>{};
  for (final rawPlugin in rawPlugins) {
    if (rawPlugin is! Map<String, dynamic>) {
      _fail('registry.json.plugins wajib daftar objek');
    }
    _checkFields(
      rawPlugin,
      _pluginFields,
      _pluginRequiredFields,
      'registry plugin',
    );
    final id = _stringField(rawPlugin, 'id', 'registry plugin');
    if (!seenIds.add(id)) _fail('id plugin duplikat di registry: $id');
    final artifactPath = _relativePath(
      _stringField(rawPlugin, 'artifactPath', 'registry plugin $id'),
      'artifactPath $id',
    );
    final entryPath = _relativePath(
      _stringField(rawPlugin, 'entryPath', 'registry plugin $id'),
      'entryPath $id',
    );
    if (artifactPath == entryPath ||
        !seenPaths.add(artifactPath) ||
        !seenPaths.add(entryPath)) {
      _fail('path artefak/entry duplikat di registry: $id');
    }
    final rawCapabilities = rawPlugin['capabilities'];
    if (rawCapabilities is! List ||
        rawCapabilities.any((cap) => cap is! String)) {
      _fail('capabilities $id wajib daftar string');
    }
    final capabilities = [
      for (final cap in rawCapabilities) cap as String,
    ];

    final artifactBytes = _readBytes(
      File('${officialDir.path}/$artifactPath'),
      'artefak $id',
      _artifactMaxBytes,
    );
    _readBytes(
      File('${officialDir.path}/$entryPath'),
      'entry $id',
      _entryMaxBytes,
    );
    _validateArtifact(officialDir, artifactPath, rawPlugin, capabilities);
    _validateEntry(officialDir, entryPath, rawPlugin, capabilities);

    final manifest = <String, dynamic>{
      'schemaVersion': 1,
      'id': id,
      'name': rawPlugin['name'],
      'version': rawPlugin['version'],
      'kind': rawPlugin['kind'],
      'capabilities': capabilities,
      'entry': '$baseUrl/$entryPath',
      'artifact': '$baseUrl/$artifactPath',
      'sha256': hutatsuPluginSha256Hex(artifactBytes),
      'nsfw': rawPlugin['nsfw'],
      'minAppVersion': rawPlugin['minAppVersion'],
      if (rawPlugin.containsKey('author')) 'author': rawPlugin['author'],
      if (rawPlugin.containsKey('homepage'))
        'homepage': rawPlugin['homepage'],
    };
    final parsed = hutatsuPluginManifestFromMap(manifest);
    if (!parsed.isOk) {
      _fail('manifest $id ditolak parser: ${parsed.reject}');
    }
    manifests.add(manifest);
  }
  manifests.sort(
    (a, b) => (a['id'] as String).compareTo(b['id'] as String),
  );

  if (checkOnly) {
    final committed = _readJsonObject(indexFile, 'index.json');
    _checkFields(
      committed,
      const {'schemaVersion', 'generatedAt', 'plugins'},
      const {'schemaVersion', 'generatedAt', 'plugins'},
      'index.json',
    );
    final generatedRaw = committed['generatedAt'];
    final generatedAt = generatedRaw is String
        ? hutatsuPluginParseStrictDateTime(generatedRaw)
        : null;
    if (generatedAt == null) {
      _fail('index.json.generatedAt bukan format ketat berzona');
    }
    // Parse utuh dengan now = generatedAt index itu
    // sendiri: --check tidak boleh time-bomb sesudah
    // 30 hari, kebasian adalah urusan publish ulang.
    final parsedIndex = hutatsuPluginParseIndex(
      indexFile.readAsStringSync(),
      now: generatedAt,
    );
    if (!parsedIndex.isOk) {
      _fail('index.json ditolak parser: ${parsedIndex.reject}');
    }
    if (committed['schemaVersion'] != 1 ||
        !_deepEquals(committed['plugins'], manifests)) {
      _fail(
        'index.json tidak cocok registry/hash artefak; '
        'jalankan generator tanpa --check',
      );
    }
    stdout.writeln(
      'index plugin resmi cocok: ${manifests.length} plugin, '
      'generatedAt $generatedRaw',
    );
    return;
  }

  final generatedAt = DateTime.now().toUtc();
  final index = <String, dynamic>{
    'schemaVersion': 1,
    'generatedAt': _formatGeneratedAt(generatedAt),
    'plugins': manifests,
  };
  final encoded = '${const JsonEncoder.withIndent('  ').convert(index)}\n';
  final parsedIndex = hutatsuPluginParseIndex(encoded, now: generatedAt);
  if (!parsedIndex.isOk) {
    _fail('index hasil generate ditolak parser: ${parsedIndex.reject}');
  }
  // index.json yang sudah ada tidak boleh symlink:
  // rename tidak boleh menimpa target di luar repo.
  final indexType = FileSystemEntity.typeSync(
    indexFile.path,
    followLinks: false,
  );
  if (indexType == FileSystemEntityType.link) {
    _fail('index.json adalah symlink, ditolak: ${indexFile.path}');
  }
  if (indexType != FileSystemEntityType.file &&
      indexType != FileSystemEntityType.notFound) {
    _fail('index.json bukan file reguler: ${indexFile.path}');
  }
  // Tulis atomik: temp nama unik dibuat exclusive
  // (symlink/file yang sudah ada di nama itu gagal,
  // tidak ditimpa), fsync, lalu rename. Index setengah
  // tertulis tidak boleh ter-commit/terpublish.
  final temp = File(
    '${indexFile.path}.tmp.$pid.'
    '${DateTime.now().microsecondsSinceEpoch}',
  );
  temp.createSync(exclusive: true);
  final raf = temp.openSync(mode: FileMode.write);
  try {
    raf.writeStringSync(encoded);
    raf.flushSync();
  } finally {
    raf.closeSync();
  }
  temp.renameSync(indexFile.path);
  stdout.writeln(
    'index plugin resmi ditulis: ${manifests.length} plugin, '
    'generatedAt ${index['generatedAt']}',
  );
}
