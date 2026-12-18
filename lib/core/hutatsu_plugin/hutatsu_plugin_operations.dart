/// Spesifikasi operasi deklaratif ekstensi (Tahap 3.1).
///
/// Operasi adalah DATA di dalam entry terverifikasi hash:
/// template URL HTTPS dengan placeholder tertutup, path
/// item JSON, dan pemetaan peran field ke nama field JSON.
/// Host (executor) yang menafsirkan; plugin tidak
/// menyerahkan kode dalam bentuk apa pun. Runtime
/// non-deklaratif tetap ditolak parser entry, dan gerbang
/// kode arbitrer (Tahap 4) tidak dibuka oleh berkas ini.
///
/// Fail-closed: template wajib HTTPS bersih (host publik,
/// bukan blacklist, tanpa user-info/fragmen/query
/// kredensial), placeholder hanya {query}/{page} untuk
/// search dan {id} untuk detail/episodes dan hanya sesudah
/// authority, peran field tertutup per operasi, nama field
/// bukan kredensial, dan hook yang dibutuhkan operasi
/// wajib sudah dideklarasikan entry (searchProvide untuk
/// search, catalogProvide untuk detail/episodes, plus
/// networkFetch sensitif untuk semuanya).
library;

import 'hutatsu_plugin_manifest.dart';
import 'hutatsu_plugin_strict_json.dart';
import 'hutatsu_plugin_url.dart';

enum HutatsuPluginOperationKind { search, detail, episodes }

extension HutatsuPluginOperationKindInfo on HutatsuPluginOperationKind {
  String get wireName => name;

  /// Kemampuan hook yang wajib dideklarasikan untuk operasi
  /// ini, di luar networkFetch yang selalu wajib.
  HutatsuPluginCapability get requiredHook => switch (this) {
        HutatsuPluginOperationKind.search =>
          HutatsuPluginCapability.searchProvide,
        HutatsuPluginOperationKind.detail ||
        HutatsuPluginOperationKind.episodes =>
          HutatsuPluginCapability.catalogProvide,
      };

  Set<String> get allowedPlaceholders => switch (this) {
        HutatsuPluginOperationKind.search => const {'query', 'page'},
        HutatsuPluginOperationKind.detail ||
        HutatsuPluginOperationKind.episodes =>
          const {'id'},
      };

  String get requiredPlaceholder => switch (this) {
        HutatsuPluginOperationKind.search => 'query',
        HutatsuPluginOperationKind.detail ||
        HutatsuPluginOperationKind.episodes =>
          'id',
      };

  /// Peran field yang boleh dipetakan untuk operasi ini.
  Set<String> get allowedFieldRoles => switch (this) {
        HutatsuPluginOperationKind.search =>
          const {'id', 'title', 'cover', 'url', 'nsfw'},
        HutatsuPluginOperationKind.detail =>
          const {'id', 'title', 'synopsis', 'cover', 'url', 'nsfw'},
        HutatsuPluginOperationKind.episodes =>
          const {'id', 'title', 'number', 'url', 'nsfw'},
      };

  Set<String> get requiredFieldRoles => switch (this) {
        HutatsuPluginOperationKind.search =>
          const {'id', 'title'},
        HutatsuPluginOperationKind.detail => const {'title'},
        HutatsuPluginOperationKind.episodes =>
          const {'id', 'title'},
      };

  bool get needsItemsPath => this != HutatsuPluginOperationKind.detail;
}

HutatsuPluginOperationKind? hutatsuPluginOperationKindFromWire(
  String raw,
) {
  for (final kind in HutatsuPluginOperationKind.values) {
    if (kind.wireName == raw) return kind;
  }
  return null;
}

/// Satu operasi deklaratif terverifikasi; tak bisa diubah.
class HutatsuPluginOperationSpec {
  HutatsuPluginOperationSpec({
    required this.kind,
    required this.urlTemplate,
    required this.itemsPath,
    required Map<String, String> fields,
  }) : fields = Map.unmodifiable(fields);

  final HutatsuPluginOperationKind kind;

  /// Template HTTPS dengan placeholder tertutup; executor
  /// mengisi placeholder dengan encodeComponent lalu
  /// mengklasifikasi ulang URL akhir sebelum fetch.
  final String urlTemplate;

  /// Path bertitik ke daftar item (search/episodes);
  /// null untuk detail (objek akar).
  final String? itemsPath;

  /// Peran field (id/title/cover/...) -> nama field JSON.
  final Map<String, String> fields;

  String? fieldFor(String role) => fields[role];
}

const int hutatsuPluginOperationMaxTemplateLength = 2048;
const int hutatsuPluginOperationMaxItemsPathLength = 128;
const int hutatsuPluginOperationMaxItemsPathDepth = 4;

final RegExp _fieldNamePattern = RegExp(r'^[A-Za-z][A-Za-z0-9_]{0,63}$');
final RegExp _pathSegmentPattern = RegExp(r'^[A-Za-z][A-Za-z0-9_]{0,63}$');
final RegExp _placeholderPattern = RegExp(r'\{([^{}]*)\}');
final RegExp _controlPattern = RegExp(r'[\x00-\x20\x7f]');

const Set<String> _operationFields = {'url', 'items', 'fields'};

/// Parse blok `operations` entry. Mengembalikan null bila
/// bentuk apa pun tidak sah (pemanggil memetakan ke reject
/// entry). [hooks] adalah hook entry yang sudah terparse:
/// operasi tanpa hook wajibnya ditolak di sini supaya
/// entry tidak pernah menjanjikan operasi yang tidak
/// disetujui manifest.
Map<HutatsuPluginOperationKind, HutatsuPluginOperationSpec>?
    hutatsuPluginParseOperations(
  Object? raw,
  List<HutatsuPluginCapability> hooks,
) {
  if (raw is! Map<String, dynamic> || raw.isEmpty || raw.length > 3) {
    return null;
  }
  if (hutatsuPluginHasCredentialField(raw)) return null;
  final hookSet = hooks.toSet();
  final result = <HutatsuPluginOperationKind, HutatsuPluginOperationSpec>{};
  for (final entry in raw.entries) {
    final kind = hutatsuPluginOperationKindFromWire(entry.key);
    if (kind == null || result.containsKey(kind)) return null;
    final spec = _parseOperation(kind, entry.value);
    if (spec == null) return null;
    if (!hookSet.contains(kind.requiredHook) ||
        !hookSet.contains(HutatsuPluginCapability.networkFetch)) {
      return null;
    }
    result[kind] = spec;
  }
  return Map.unmodifiable(result);
}

HutatsuPluginOperationSpec? _parseOperation(
  HutatsuPluginOperationKind kind,
  Object? raw,
) {
  if (raw is! Map<String, dynamic>) return null;
  for (final key in raw.keys) {
    if (!_operationFields.contains(key)) return null;
  }
  final template = raw['url'];
  if (template is! String || !_isValidTemplate(kind, template)) {
    return null;
  }
  String? itemsPath;
  if (kind.needsItemsPath) {
    final items = raw['items'];
    if (items is! String || !_isValidItemsPath(items)) return null;
    itemsPath = items;
  } else if (raw.containsKey('items')) {
    return null;
  }
  final fieldsRaw = raw['fields'];
  if (fieldsRaw is! Map<String, dynamic> || fieldsRaw.isEmpty) {
    return null;
  }
  final fields = <String, String>{};
  for (final field in fieldsRaw.entries) {
    if (!kind.allowedFieldRoles.contains(field.key)) return null;
    final name = field.value;
    if (name is! String ||
        !_fieldNamePattern.hasMatch(name) ||
        hutatsuPluginIsCredentialName(name)) {
      return null;
    }
    fields[field.key] = name;
  }
  for (final required in kind.requiredFieldRoles) {
    if (!fields.containsKey(required)) return null;
  }
  return HutatsuPluginOperationSpec(
    kind: kind,
    urlTemplate: template,
    itemsPath: itemsPath,
    fields: fields,
  );
}

bool _isValidItemsPath(String path) {
  if (path.isEmpty ||
      path.length > hutatsuPluginOperationMaxItemsPathLength) {
    return false;
  }
  final segments = path.split('.');
  if (segments.length > hutatsuPluginOperationMaxItemsPathDepth) {
    return false;
  }
  for (final segment in segments) {
    if (!_pathSegmentPattern.hasMatch(segment) ||
        hutatsuPluginIsCredentialName(segment)) {
      return false;
    }
  }
  return true;
}

bool _isValidTemplate(HutatsuPluginOperationKind kind, String template) {
  if (template.isEmpty ||
      template.length > hutatsuPluginOperationMaxTemplateLength ||
      _controlPattern.hasMatch(template) ||
      template.contains('\\') ||
      template.contains('#')) {
    return false;
  }
  // Skema dan authority literal: placeholder tidak pernah
  // boleh menentukan skema/host/port/user-info.
  final authorityEnd = _authorityEnd(template);
  if (authorityEnd == null) return false;
  final authority = template.substring('https://'.length, authorityEnd);
  if (authority.isEmpty ||
      authority.contains('@') ||
      authority.contains('{') ||
      authority.contains('}')) {
    return false;
  }
  final placeholders = _placeholderPattern
      .allMatches(template)
      .map((match) => match.group(1)!)
      .toList();
  // Kurung kurawal yang tidak membentuk placeholder utuh
  // (mis. "{query" atau "query}") ditolak.
  final stripped = template.replaceAll(_placeholderPattern, '');
  if (stripped.contains('{') || stripped.contains('}')) return false;
  if (!placeholders.contains(kind.requiredPlaceholder)) return false;
  for (final placeholder in placeholders) {
    if (!kind.allowedPlaceholders.contains(placeholder)) return false;
  }
  for (final match in _placeholderPattern.allMatches(template)) {
    if (match.start < authorityEnd) return false;
  }
  // Klasifikasi bentuk terisi nilai jinak: menangkap host
  // privat/blacklist, query/path kredensial, dan URL yang
  // tidak bersih dengan aturan yang sama seperti manifest.
  final filled = template
      .replaceAll('{query}', 'hutatsu')
      .replaceAll('{id}', '123')
      .replaceAll('{page}', '1');
  return hutatsuPluginClassifyUrl(
        filled,
        role: HutatsuPluginUrlRole.homepage,
      ) ==
      HutatsuPluginUrlClass.ok;
}

/// Indeks akhir authority (posisi `/` atau `?` pertama
/// sesudah `https://`), atau null bila skema bukan https
/// literal huruf kecil persis.
int? _authorityEnd(String template) {
  const prefix = 'https://';
  if (!template.startsWith(prefix)) return null;
  for (var i = prefix.length; i < template.length; i++) {
    final char = template[i];
    if (char == '/' || char == '?') return i;
  }
  return template.length;
}
