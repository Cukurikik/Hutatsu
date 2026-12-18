/// Parser + validator `index.json` ekstensi klaster B,
/// fail-closed: index adalah permukaan kepercayaan, jadi
/// field tak dikenal ditolak (field baru = naikkan
/// schemaVersion dulu), bukan diabaikan.
library;

import 'dart:convert';

import 'hutatsu_ext_b_artifact.dart';
import 'hutatsu_ext_b_catalog.dart';
import 'hutatsu_ext_b_url.dart';

enum HutatsuExtBIndexReject {
  tooLarge,
  notJsonObject,
  duplicateKey,
  unknownField,
  missingField,
  badSchemaVersion,
  badGeneratedAt,
  generatedAtTooFarFuture,
  generatedAtStale,
  emptyEntries,
  tooManyEntries,
  badEntry,
  duplicateId,
  unknownCatalogId,
  badVersion,
  badLang,
  badNsfw,
  badArtifactUrl,
  blacklistedHost,
  privateHost,
  nameMismatch,
  langMismatch,
  badSha256,
}

class HutatsuExtBIndexEntry {
  const HutatsuExtBIndexEntry({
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
  final String version;
  final String lang;

  /// Wajib bool eksplisit di index; ketiadaan field ditolak,
  /// tidak dianggap false.
  final bool nsfw;
  final String artifactUrl;
  final String sha256;
}

class HutatsuExtBIndex {
  const HutatsuExtBIndex({
    required this.generatedAt,
    required this.entries,
  });

  final DateTime generatedAt;
  final List<HutatsuExtBIndexEntry> entries;
}

class HutatsuExtBIndexResult {
  const HutatsuExtBIndexResult.ok(this.index) : reject = null;
  const HutatsuExtBIndexResult.rejected(this.reject) : index = null;

  final HutatsuExtBIndex? index;
  final HutatsuExtBIndexReject? reject;
  bool get isOk => index != null;
}

const int hutatsuExtBIndexMaxBytes = 1024 * 1024;
const int hutatsuExtBIndexMaxEntries = 512;

/// Freshness index: generatedAt tidak boleh lebih tua dari
/// ini (index basi = artefak/hash lama tidak dipercaya
/// lagi) dan tidak boleh lebih dari 24 jam di masa depan.
const Duration hutatsuExtBIndexMaxAge = Duration(days: 30);
const Duration hutatsuExtBIndexMaxFutureSkew = Duration(hours: 24);

const Set<String> _indexFields = {'schemaVersion', 'generatedAt', 'entries'};
const Set<String> _entryFields = {
  'id',
  'name',
  'version',
  'lang',
  'nsfw',
  'artifactUrl',
  'sha256',
};

final RegExp _semver = RegExp(
  r'^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)'
  r'(-(0|[1-9]\d*|[0-9A-Za-z-]*[A-Za-z-][0-9A-Za-z-]*)'
  r'(\.(0|[1-9]\d*|[0-9A-Za-z-]*[A-Za-z-][0-9A-Za-z-]*))*)?'
  r'(\+[0-9A-Za-z-]+(\.[0-9A-Za-z-]+)*)?$',
);
final RegExp _lang = RegExp(r'^[a-z]{2}(-[A-Z]{2})?$');

/// Batas panjang versi: regex semver dengan grup
/// prerelease bersarang bisa dipaksa kerja kuadratik oleh
/// string raksasa, jadi panjang ditolak SEBELUM regex.
const int hutatsuExtBMaxVersionLength = 128;

/// Semver ketat yang sama untuk parser index dan gate
/// (entry manual tidak boleh melewati validasi versi).
bool hutatsuExtBIsSemver(String version) =>
    version.length <= hutatsuExtBMaxVersionLength &&
    _semver.hasMatch(version);

/// Format tag bahasa index (`id` / `id-ID`); gate memakai
/// pemeriksaan yang sama untuk entry manual, jadi bentuk
/// seperti `id-` atau `id-ID-extra` tidak lolos hanya
/// karena subtag pertamanya cocok katalog.
bool hutatsuExtBIsLangTag(String lang) => _lang.hasMatch(lang);

/// Tanggal ketat: hanya `YYYY-MM-DDTHH:MM:SS(.fff)?(Z|±HH:MM)`.
/// Bentuk longgar yang diterima DateTime.tryParse (tanpa T,
/// tanpa zona, offset tanpa titik dua, tanggal mustahil
/// yang digeser diam-diam seperti 30 Feb) ditolak.
final RegExp _strictGeneratedAt = RegExp(
  r'^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})'
  r'(\.\d{1,6})?(Z|([+-])(\d{2}):(\d{2}))$',
);

DateTime? _parseStrictGeneratedAt(String raw) {
  final m = _strictGeneratedAt.firstMatch(raw);
  if (m == null) return null;
  final year = int.parse(m.group(1)!);
  final month = int.parse(m.group(2)!);
  final day = int.parse(m.group(3)!);
  final hour = int.parse(m.group(4)!);
  final minute = int.parse(m.group(5)!);
  final second = int.parse(m.group(6)!);
  if (year < 2020 || year > 2100) return null;
  if (month < 1 || month > 12 || hour > 23 || minute > 59 || second > 59) {
    return null;
  }
  final leap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0;
  const daysInMonth = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
  final maxDay = month == 2 && leap ? 29 : daysInMonth[month - 1];
  if (day < 1 || day > maxDay) return null;
  if (m.group(8) != 'Z') {
    final offHour = int.parse(m.group(10)!);
    final offMinute = int.parse(m.group(11)!);
    if (offHour > 14 || offMinute > 59) return null;
    if (offHour == 14 && offMinute != 0) return null;
  }
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return null;
  // Verifikasi komponen tidak digeser parser.
  final utc = parsed.toUtc();
  if (m.group(8) == 'Z' &&
      (utc.year != year ||
          utc.month != month ||
          utc.day != day ||
          utc.hour != hour ||
          utc.minute != minute ||
          utc.second != second)) {
    return null;
  }
  return parsed;
}

/// Hasil pindai kunci JSON mentah sebelum [jsonDecode]:
/// decoder Dart diam-diam memakai nilai terakhir untuk
/// kunci duplikat, jadi `{"id":"drakorid","id":"jahat"}`
/// harus ditolak dari teks mentahnya, bukan hasil decode.
/// Kunci dibandingkan sesudah escape didekode, sehingga
/// `"id"` dan `"\u0069d"` adalah kunci yang sama.
enum _JsonKeyScan { ok, duplicate, malformed }

class _JsonKeyScanner {
  _JsonKeyScanner(this.raw);

  final String raw;
  int _pos = 0;

  static const int _maxDepth = 64;

  _JsonKeyScan scan() {
    final result = _value(0);
    if (result != _JsonKeyScan.ok) return result;
    _skipWhitespace();
    return _pos == raw.length ? _JsonKeyScan.ok : _JsonKeyScan.malformed;
  }

  void _skipWhitespace() {
    while (_pos < raw.length) {
      final unit = raw.codeUnitAt(_pos);
      if (unit != 0x20 && unit != 0x09 && unit != 0x0a && unit != 0x0d) {
        return;
      }
      _pos++;
    }
  }

  bool _consume(String char) {
    _skipWhitespace();
    if (_pos < raw.length && raw[_pos] == char) {
      _pos++;
      return true;
    }
    return false;
  }

  _JsonKeyScan _value(int depth) {
    if (depth > _maxDepth) return _JsonKeyScan.malformed;
    _skipWhitespace();
    if (_pos >= raw.length) return _JsonKeyScan.malformed;
    final char = raw[_pos];
    if (char == '{') return _object(depth);
    if (char == '[') return _array(depth);
    if (char == '"') {
      return _string() == null
          ? _JsonKeyScan.malformed
          : _JsonKeyScan.ok;
    }
    // Primitif (angka/true/false/null): konsumsi sampai
    // pemisah; kesahihannya diputuskan jsonDecode.
    final start = _pos;
    while (_pos < raw.length &&
        !',}] \t\n\r'.contains(raw[_pos])) {
      _pos++;
    }
    return _pos > start ? _JsonKeyScan.ok : _JsonKeyScan.malformed;
  }

  _JsonKeyScan _object(int depth) {
    _pos++; // '{'
    final keys = <String>{};
    if (_consume('}')) return _JsonKeyScan.ok;
    while (true) {
      _skipWhitespace();
      if (_pos >= raw.length || raw[_pos] != '"') {
        return _JsonKeyScan.malformed;
      }
      final key = _string();
      if (key == null) return _JsonKeyScan.malformed;
      if (!keys.add(key)) return _JsonKeyScan.duplicate;
      if (!_consume(':')) return _JsonKeyScan.malformed;
      final value = _value(depth + 1);
      if (value != _JsonKeyScan.ok) return value;
      if (_consume(',')) continue;
      if (_consume('}')) return _JsonKeyScan.ok;
      return _JsonKeyScan.malformed;
    }
  }

  _JsonKeyScan _array(int depth) {
    _pos++; // '['
    if (_consume(']')) return _JsonKeyScan.ok;
    while (true) {
      final value = _value(depth + 1);
      if (value != _JsonKeyScan.ok) return value;
      if (_consume(',')) continue;
      if (_consume(']')) return _JsonKeyScan.ok;
      return _JsonKeyScan.malformed;
    }
  }

  /// String JSON terdekode, atau null bila rusak. Escape
  /// termasuk `\uXXXX` (pasangan surrogate digabung) wajib
  /// didekode supaya perbandingan kunci tidak bisa
  /// diselundupi lewat ejaan escape lain.
  String? _string() {
    _pos++; // '"'
    final buffer = StringBuffer();
    while (_pos < raw.length) {
      final unit = raw.codeUnitAt(_pos);
      if (unit == 0x22) {
        _pos++;
        return buffer.toString();
      }
      if (unit < 0x20) return null;
      if (unit != 0x5c) {
        buffer.writeCharCode(unit);
        _pos++;
        continue;
      }
      _pos++;
      if (_pos >= raw.length) return null;
      final escape = raw[_pos];
      _pos++;
      switch (escape) {
        case '"':
          buffer.write('"');
        case '\\':
          buffer.write('\\');
        case '/':
          buffer.write('/');
        case 'b':
          buffer.write('\b');
        case 'f':
          buffer.write('\f');
        case 'n':
          buffer.write('\n');
        case 'r':
          buffer.write('\r');
        case 't':
          buffer.write('\t');
        case 'u':
          final first = _hex4();
          if (first == null) return null;
          if (first >= 0xd800 && first <= 0xdbff &&
              raw.startsWith('\\u', _pos)) {
            final saved = _pos;
            _pos += 2;
            final second = _hex4();
            if (second != null && second >= 0xdc00 && second <= 0xdfff) {
              buffer.writeCharCode(
                0x10000 + ((first - 0xd800) << 10) + (second - 0xdc00),
              );
            } else {
              _pos = saved;
              buffer.writeCharCode(first);
            }
          } else {
            buffer.writeCharCode(first);
          }
        default:
          return null;
      }
    }
    return null;
  }

  int? _hex4() {
    if (_pos + 4 > raw.length) return null;
    final value = int.tryParse(raw.substring(_pos, _pos + 4), radix: 16);
    if (value == null) return null;
    _pos += 4;
    return value;
  }
}

HutatsuExtBIndexResult hutatsuExtBParseIndex(
  String raw, {
  DateTime? now,
}) {
  if (raw.length > hutatsuExtBIndexMaxBytes ||
      utf8.encode(raw).length > hutatsuExtBIndexMaxBytes) {
    return const HutatsuExtBIndexResult.rejected(
      HutatsuExtBIndexReject.tooLarge,
    );
  }
  // Kunci duplikat di objek mana pun (atas/entry/bersarang)
  // ditolak dari teks mentah sebelum decoder memilih nilai
  // terakhir secara diam-diam.
  final keyScan = _JsonKeyScanner(raw).scan();
  if (keyScan == _JsonKeyScan.duplicate) {
    return const HutatsuExtBIndexResult.rejected(
      HutatsuExtBIndexReject.duplicateKey,
    );
  }
  if (keyScan == _JsonKeyScan.malformed) {
    return const HutatsuExtBIndexResult.rejected(
      HutatsuExtBIndexReject.notJsonObject,
    );
  }
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return const HutatsuExtBIndexResult.rejected(
      HutatsuExtBIndexReject.notJsonObject,
    );
  }
  if (decoded is! Map<String, dynamic>) {
    return const HutatsuExtBIndexResult.rejected(
      HutatsuExtBIndexReject.notJsonObject,
    );
  }
  for (final key in decoded.keys) {
    if (!_indexFields.contains(key)) {
      return const HutatsuExtBIndexResult.rejected(
        HutatsuExtBIndexReject.unknownField,
      );
    }
  }
  for (final key in _indexFields) {
    if (!decoded.containsKey(key)) {
      return const HutatsuExtBIndexResult.rejected(
        HutatsuExtBIndexReject.missingField,
      );
    }
  }
  if (decoded['schemaVersion'] is! int || decoded['schemaVersion'] != 1) {
    return const HutatsuExtBIndexResult.rejected(
      HutatsuExtBIndexReject.badSchemaVersion,
    );
  }
  final generatedRaw = decoded['generatedAt'];
  if (generatedRaw is! String) {
    return const HutatsuExtBIndexResult.rejected(
      HutatsuExtBIndexReject.badGeneratedAt,
    );
  }
  final generatedAt = _parseStrictGeneratedAt(generatedRaw);
  if (generatedAt == null) {
    return const HutatsuExtBIndexResult.rejected(
      HutatsuExtBIndexReject.badGeneratedAt,
    );
  }
  final reference = now ?? DateTime.now();
  if (generatedAt.isAfter(reference.add(hutatsuExtBIndexMaxFutureSkew))) {
    return const HutatsuExtBIndexResult.rejected(
      HutatsuExtBIndexReject.generatedAtTooFarFuture,
    );
  }
  if (generatedAt.isBefore(reference.subtract(hutatsuExtBIndexMaxAge))) {
    return const HutatsuExtBIndexResult.rejected(
      HutatsuExtBIndexReject.generatedAtStale,
    );
  }
  final rawEntries = decoded['entries'];
  if (rawEntries is! List) {
    return const HutatsuExtBIndexResult.rejected(
      HutatsuExtBIndexReject.badEntry,
    );
  }
  if (rawEntries.isEmpty) {
    return const HutatsuExtBIndexResult.rejected(
      HutatsuExtBIndexReject.emptyEntries,
    );
  }
  if (rawEntries.length > hutatsuExtBIndexMaxEntries) {
    return const HutatsuExtBIndexResult.rejected(
      HutatsuExtBIndexReject.tooManyEntries,
    );
  }
  final entries = <HutatsuExtBIndexEntry>[];
  final seen = <String>{};
  for (final rawEntry in rawEntries) {
    if (rawEntry is! Map<String, dynamic>) {
      return const HutatsuExtBIndexResult.rejected(
        HutatsuExtBIndexReject.badEntry,
      );
    }
    for (final key in rawEntry.keys) {
      if (!_entryFields.contains(key)) {
        return const HutatsuExtBIndexResult.rejected(
          HutatsuExtBIndexReject.unknownField,
        );
      }
    }
    for (final key in _entryFields) {
      if (!rawEntry.containsKey(key)) {
        return const HutatsuExtBIndexResult.rejected(
          HutatsuExtBIndexReject.missingField,
        );
      }
    }
    final id = rawEntry['id'];
    final name = rawEntry['name'];
    final version = rawEntry['version'];
    final lang = rawEntry['lang'];
    final nsfw = rawEntry['nsfw'];
    final artifactUrl = rawEntry['artifactUrl'];
    final sha = rawEntry['sha256'];
    if (id is! String || id.isEmpty || id.length > 80) {
      return const HutatsuExtBIndexResult.rejected(
        HutatsuExtBIndexReject.badEntry,
      );
    }
    if (!seen.add(id)) {
      return const HutatsuExtBIndexResult.rejected(
        HutatsuExtBIndexReject.duplicateId,
      );
    }
    final site = hutatsuExtBById(id);
    if (site == null) {
      return const HutatsuExtBIndexResult.rejected(
        HutatsuExtBIndexReject.unknownCatalogId,
      );
    }
    // Nama index wajib persis nama katalog: index tidak
    // boleh mengganti identitas entri yang dikenal.
    if (name is! String || name != site.name) {
      return const HutatsuExtBIndexResult.rejected(
        HutatsuExtBIndexReject.nameMismatch,
      );
    }
    if (version is! String || !hutatsuExtBIsSemver(version)) {
      return const HutatsuExtBIndexResult.rejected(
        HutatsuExtBIndexReject.badVersion,
      );
    }
    if (lang is! String || !hutatsuExtBIsLangTag(lang)) {
      return const HutatsuExtBIndexResult.rejected(
        HutatsuExtBIndexReject.badLang,
      );
    }
    // Bahasa index wajib salah satu bahasa katalog entri
    // (subtag wilayah, bila ada, tidak mengubah bahasa).
    if (!site.languages.contains(lang.split('-').first)) {
      return const HutatsuExtBIndexResult.rejected(
        HutatsuExtBIndexReject.langMismatch,
      );
    }
    if (nsfw is! bool) {
      return const HutatsuExtBIndexResult.rejected(
        HutatsuExtBIndexReject.badNsfw,
      );
    }
    if (artifactUrl is! String) {
      return const HutatsuExtBIndexResult.rejected(
        HutatsuExtBIndexReject.badArtifactUrl,
      );
    }
    final canonicalArtifact = hutatsuExtBCanonicalHttpsUrl(artifactUrl);
    if (canonicalArtifact == null) {
      // Bedakan blacklist/privat dari URL rusak biasa pada
      // host hasil tafsir Uri (persen/trailing-dot/Unicode
      // dot sudah terlipat di sana atau di normalisasi).
      final parsedHost = Uri.tryParse(artifactUrl.trim())?.host ?? '';
      final normalized = hutatsuExtBNormalizedUrlHost(artifactUrl);
      if (normalized != null &&
          hutatsuExtBIsBlacklistedHost(normalized)) {
        return const HutatsuExtBIndexResult.rejected(
          HutatsuExtBIndexReject.blacklistedHost,
        );
      }
      if (parsedHost.isNotEmpty && normalized == null) {
        return const HutatsuExtBIndexResult.rejected(
          HutatsuExtBIndexReject.privateHost,
        );
      }
      return const HutatsuExtBIndexResult.rejected(
        HutatsuExtBIndexReject.badArtifactUrl,
      );
    }
    if (canonicalArtifact.contains('#')) {
      return const HutatsuExtBIndexResult.rejected(
        HutatsuExtBIndexReject.badArtifactUrl,
      );
    }
    if (hutatsuExtBIsBlacklistedHost(
      Uri.parse(canonicalArtifact).host,
    )) {
      return const HutatsuExtBIndexResult.rejected(
        HutatsuExtBIndexReject.blacklistedHost,
      );
    }
    if (sha is! String || !hutatsuExtBIsSha256(sha)) {
      return const HutatsuExtBIndexResult.rejected(
        HutatsuExtBIndexReject.badSha256,
      );
    }
    entries.add(
      HutatsuExtBIndexEntry(
        id: id,
        name: name,
        version: version,
        lang: lang,
        nsfw: nsfw,
        artifactUrl: canonicalArtifact,
        sha256: sha,
      ),
    );
  }
  return HutatsuExtBIndexResult.ok(
    HutatsuExtBIndex(generatedAt: generatedAt, entries: entries),
  );
}
