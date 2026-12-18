/// Parser + validator `index.json` repo ekstensi resmi Hutatsu.
///
/// FAIL-CLOSED di semua sisi:
/// * Field tak dikenal DITOLAK, di level index maupun entri. Alasan:
///   index adalah permukaan kepercayaan (hash + URL artefak); field baru
///   yang diam-diam diabaikan bisa menyembunyikan makna keamanan yang
///   belum dipahami versi aplikasi ini. Menambah field = naikkan
///   [hutatsuExtIndexSchemaVersion] dan ajari parser ini dulu.
/// * Field wajib hilang / tipe salah / nilai rusak → seluruh index
///   ditolak, bukan entri bermasalahnya saja yang dibuang diam-diam.
/// * `artifactUrl` wajib https tanpa user-info dan bukan domain
///   blacklist; `sha256` wajib 64 hex huruf kecil; `version` wajib
///   semver ketat; id duplikat ditolak.
///
/// Parser ini murni: tidak mengunduh apa pun. Verifikasi hash artefak
/// ada di `hutatsu_ext_artifact.dart`, gate pasang/aktifkan di
/// `hutatsu_ext_gate.dart`.
library;

import 'dart:convert';

import 'hutatsu_ext_catalog.dart';

/// Satu-satunya versi skema index yang dipahami parser ini.
const int hutatsuExtIndexSchemaVersion = 1;

/// Alasan penolakan index, untuk pesan UI/log yang jujur.
enum HutatsuExtIndexReject {
  malformedJson,
  notAnObject,
  unknownField,
  missingField,
  wrongType,
  unsupportedSchemaVersion,
  badGeneratedAt,
  entriesNotAList,
  entryNotAnObject,
  badId,
  duplicateId,
  badName,
  badVersion,
  badLang,
  nonHttpsArtifact,
  blacklistedDomain,
  badSha256,
  tooLarge,
}

/// Penolakan index dengan alasan terstruktur.
class HutatsuExtIndexException implements Exception {
  const HutatsuExtIndexException(this.reason, this.detail);

  final HutatsuExtIndexReject reason;
  final String detail;

  @override
  String toString() => 'HutatsuExtIndexException(${reason.name}: $detail)';
}

/// Satu entri index: artefak ekstensi yang bisa dipasang.
class HutatsuExtIndexEntry {
  const HutatsuExtIndexEntry({
    required this.id,
    required this.name,
    required this.version,
    required this.lang,
    required this.nsfw,
    required this.artifactUrl,
    required this.sha256,
  });

  final String id;
  final String name;

  /// Semver ketat, mis. `1.2.3` atau `1.2.3-beta.1+build.5`.
  final String version;

  /// Bahasa konten, mis. `id`.
  final String lang;

  /// Eksplisit dari index; tidak ada default.
  final bool nsfw;

  /// URL https artefak.
  final Uri artifactUrl;

  /// SHA-256 artefak, 64 hex huruf kecil.
  final String sha256;
}

/// Index yang sudah lolos validasi penuh.
class HutatsuExtIndex {
  const HutatsuExtIndex({
    required this.schemaVersion,
    required this.generatedAt,
    required this.entries,
  });

  final int schemaVersion;

  /// Waktu index dibuat, selalu dengan zona waktu eksplisit di JSON.
  final DateTime generatedAt;

  final List<HutatsuExtIndexEntry> entries;

  HutatsuExtIndexEntry? entryById(String id) {
    for (final entry in entries) {
      if (entry.id == id) return entry;
    }
    return null;
  }
}

const Set<String> _indexFields = <String>{
  'schemaVersion',
  'generatedAt',
  'entries',
};

const Set<String> _entryFields = <String>{
  'id',
  'name',
  'version',
  'lang',
  'nsfw',
  'artifactUrl',
  'sha256',
};

final RegExp _idPattern = RegExp(r'^[a-z0-9][a-z0-9._-]*$');
final RegExp _langPattern = RegExp(r'^[a-z]{2,3}(-[A-Za-z]{2,4})?$');
final RegExp _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');
final RegExp _semverPattern = RegExp(
  r'^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)'
  r'(?:-((?:0|[1-9]\d*|\d*[a-zA-Z-][0-9a-zA-Z-]*)'
  r'(?:\.(?:0|[1-9]\d*|\d*[a-zA-Z-][0-9a-zA-Z-]*))*))?'
  r'(?:\+([0-9a-zA-Z-]+(?:\.[0-9a-zA-Z-]+)*))?$',
);
final RegExp _timezoneSuffix = RegExp(r'(Z|[+-]\d{2}:?\d{2})$');

Never _reject(HutatsuExtIndexReject reason, String detail) =>
    throw HutatsuExtIndexException(reason, detail);

Map<String, Object?> _asObject(Object? value, HutatsuExtIndexReject reason) {
  if (value is! Map) _reject(reason, 'bukan objek JSON');
  final result = <String, Object?>{};
  for (final entry in value.entries) {
    final key = entry.key;
    if (key is! String) _reject(reason, 'kunci bukan string');
    result[key] = entry.value;
  }
  return result;
}

void _checkFields(
  Map<String, Object?> object,
  Set<String> allowed,
  String where,
) {
  for (final key in object.keys) {
    if (!allowed.contains(key)) {
      _reject(
        HutatsuExtIndexReject.unknownField,
        '$where: field tak dikenal "$key" (fail-closed, naikkan '
        'schemaVersion bila memang disengaja)',
      );
    }
  }
  for (final field in allowed) {
    if (!object.containsKey(field)) {
      _reject(
        HutatsuExtIndexReject.missingField,
        '$where: field wajib "$field" hilang',
      );
    }
  }
}

String _asString(Map<String, Object?> object, String field, String where) {
  final value = object[field];
  if (value is! String) {
    _reject(
      HutatsuExtIndexReject.wrongType,
      '$where: "$field" harus string',
    );
  }
  return value;
}

/// Parse + validasi [jsonText] sebagai index ekstensi resmi.
///
/// Melempar [HutatsuExtIndexException] pada pelanggaran apa pun;
/// tidak pernah mengembalikan index setengah valid.
const int hutatsuExtIndexMaxBytes = 1024 * 1024;
const int hutatsuExtIndexMaxEntries = 512;
const int hutatsuExtIndexMaxNameLength = 120;
const int hutatsuExtIndexMaxIdLength = 80;

HutatsuExtIndex parseHutatsuExtIndex(String jsonText, {DateTime? now}) {
  if (jsonText.length > hutatsuExtIndexMaxBytes) {
    _reject(HutatsuExtIndexReject.tooLarge,
        'index melebihi $hutatsuExtIndexMaxBytes byte');
  }
  Object? decoded;
  try {
    decoded = jsonDecode(jsonText);
  } on FormatException catch (e) {
    _reject(HutatsuExtIndexReject.malformedJson, e.message);
  }
  final root = _asObject(decoded, HutatsuExtIndexReject.notAnObject);
  _checkFields(root, _indexFields, 'index');

  final schemaVersion = root['schemaVersion'];
  if (schemaVersion is! int) {
    _reject(
      HutatsuExtIndexReject.wrongType,
      'index: "schemaVersion" harus int',
    );
  }
  if (schemaVersion != hutatsuExtIndexSchemaVersion) {
    _reject(
      HutatsuExtIndexReject.unsupportedSchemaVersion,
      'schemaVersion $schemaVersion tidak didukung '
      '(hanya $hutatsuExtIndexSchemaVersion)',
    );
  }

  final generatedAtRaw = _asString(root, 'generatedAt', 'index');
  if (!_timezoneSuffix.hasMatch(generatedAtRaw.trim())) {
    _reject(
      HutatsuExtIndexReject.badGeneratedAt,
      'generatedAt wajib ISO-8601 dengan zona waktu: "$generatedAtRaw"',
    );
  }
  final generatedAt = DateTime.tryParse(generatedAtRaw.trim());
  if (generatedAt != null &&
      generatedAt.isAfter((now ?? DateTime.now()).add(
          const Duration(hours: 24)))) {
    _reject(HutatsuExtIndexReject.badGeneratedAt,
        'generatedAt terlalu jauh di masa depan');
  }
  if (generatedAt == null) {
    _reject(
      HutatsuExtIndexReject.badGeneratedAt,
      'generatedAt tidak terbaca: "$generatedAtRaw"',
    );
  }

  final rawEntries = root['entries'];
  if (rawEntries is! List) {
    _reject(HutatsuExtIndexReject.entriesNotAList, 'index: "entries" '
        'harus array');
  }

  if (rawEntries.length > hutatsuExtIndexMaxEntries) {
    _reject(HutatsuExtIndexReject.tooLarge,
        'entries melebihi $hutatsuExtIndexMaxEntries');
  }
  final entries = <HutatsuExtIndexEntry>[];
  final seenIds = <String>{};
  for (var i = 0; i < rawEntries.length; i++) {
    final where = 'entries[$i]';
    final object =
        _asObject(rawEntries[i], HutatsuExtIndexReject.entryNotAnObject);
    _checkFields(object, _entryFields, where);

    final id = _asString(object, 'id', where);
    if (id.length > hutatsuExtIndexMaxIdLength ||
        !_idPattern.hasMatch(id)) {
      _reject(HutatsuExtIndexReject.badId, '$where: id tidak valid "$id"');
    }
    if (!seenIds.add(id)) {
      _reject(HutatsuExtIndexReject.duplicateId, '$where: id duplikat "$id"');
    }

    final name = _asString(object, 'name', where);
    if (name.trim().isEmpty ||
        name.trim().length > hutatsuExtIndexMaxNameLength) {
      _reject(HutatsuExtIndexReject.badName, '$where: name kosong');
    }

    final version = _asString(object, 'version', where);
    if (!_semverPattern.hasMatch(version)) {
      _reject(
        HutatsuExtIndexReject.badVersion,
        '$where: version bukan semver ketat "$version"',
      );
    }

    final lang = _asString(object, 'lang', where);
    if (!_langPattern.hasMatch(lang)) {
      _reject(HutatsuExtIndexReject.badLang, '$where: lang tidak valid '
          '"$lang"');
    }

    final nsfw = object['nsfw'];
    if (nsfw is! bool) {
      _reject(
        HutatsuExtIndexReject.wrongType,
        '$where: "nsfw" harus bool eksplisit',
      );
    }

    final artifactRaw = _asString(object, 'artifactUrl', where);
    final artifactUrl = Uri.tryParse(artifactRaw.trim());
    if (artifactUrl == null ||
        artifactUrl.scheme != 'https' ||
        artifactUrl.host.isEmpty ||
        artifactUrl.userInfo.isNotEmpty) {
      _reject(
        HutatsuExtIndexReject.nonHttpsArtifact,
        '$where: artifactUrl wajib https tanpa user-info: "$artifactRaw"',
      );
    }
    if (isHutatsuExtBlacklistedHost(artifactUrl.host)) {
      _reject(
        HutatsuExtIndexReject.blacklistedDomain,
        '$where: artifactUrl domain blacklist: ${artifactUrl.host}',
      );
    }

    final sha256 = _asString(object, 'sha256', where);
    if (!_sha256Pattern.hasMatch(sha256)) {
      _reject(
        HutatsuExtIndexReject.badSha256,
        '$where: sha256 wajib 64 hex huruf kecil',
      );
    }

    entries.add(
      HutatsuExtIndexEntry(
        id: id,
        name: name.trim(),
        version: version,
        lang: lang,
        nsfw: nsfw,
        artifactUrl: artifactUrl,
        sha256: sha256,
      ),
    );
  }

  return HutatsuExtIndex(
    schemaVersion: schemaVersion,
    generatedAt: generatedAt,
    entries: List<HutatsuExtIndexEntry>.unmodifiable(entries),
  );
}
