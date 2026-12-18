/// Index plugin ekstensi: daftar manifest utuh tervalidasi.
///
/// Fail-closed seperti index hutatsu_ext (batas 1 MiB / 512 entri,
/// field tak dikenal ditolak, duplikat ditolak, blacklist ditolak),
/// ditambah: generatedAt wajib zona waktu, tidak dari masa depan,
/// dan tidak basi; setiap entri adalah manifest plugin ekstensi
/// lengkap yang lolos validasi manifest penuh. Satu entri rusak =
/// seluruh index ditolak, bukan dibuang diam-diam.
library;

import 'dart:convert';

import 'extension_manifest.dart';
import 'extension_validation.dart';

/// Satu-satunya versi skema index yang dipahami.
const int hutatsuExtPluginIndexSchemaVersion = 1;

/// Batas ukuran index (byte UTF-8), sama dengan hutatsu_ext.
const int hutatsuExtPluginIndexMaxBytes = 1024 * 1024;

/// Batas jumlah entri, sama dengan hutatsu_ext.
const int hutatsuExtPluginIndexMaxEntries = 512;

/// Umur maksimum index sebelum dianggap basi.
const Duration hutatsuExtPluginIndexMaxAge = Duration(days: 90);

/// Toleransi jam untuk generatedAt di masa depan.
const Duration hutatsuExtPluginIndexFutureSkew = Duration(minutes: 5);

/// Alasan penolakan index.
enum HutatsuExtPluginIndexReject {
  malformedJson,
  duplicateKey,
  notAnObject,
  unknownField,
  credentialField,
  missingField,
  wrongType,
  unsupportedSchemaVersion,
  badGeneratedAt,
  generatedAtFuture,
  generatedAtStale,
  entriesNotAList,
  duplicateId,
  duplicateSite,
  badManifest,
  tooLarge,
}

/// Penolakan index terstruktur. [manifestReason] terisi bila
/// penolakan berasal dari manifest entri.
class HutatsuExtPluginIndexException implements Exception {
  const HutatsuExtPluginIndexException(
    this.reason,
    this.detail, {
    this.manifestReason,
  });

  final HutatsuExtPluginIndexReject reason;
  final String detail;
  final HutatsuExtPluginManifestReject? manifestReason;

  @override
  String toString() =>
      'HutatsuExtPluginIndexException(${reason.name}: $detail)';
}

/// Index yang sudah lolos validasi penuh.
class HutatsuExtPluginIndex {
  const HutatsuExtPluginIndex({
    required this.schemaVersion,
    required this.generatedAt,
    required this.entries,
  });

  final int schemaVersion;
  final DateTime generatedAt;
  final List<HutatsuExtPluginManifest> entries;

  HutatsuExtPluginManifest? entryById(String id) {
    for (final entry in entries) {
      if (entry.id == id) return entry;
    }
    return null;
  }
}

Never _reject(
  HutatsuExtPluginIndexReject reason,
  String detail, {
  HutatsuExtPluginManifestReject? manifestReason,
}) =>
    throw HutatsuExtPluginIndexException(reason, detail,
        manifestReason: manifestReason);

const Set<String> _indexFields = <String>{
  'schemaVersion',
  'generatedAt',
  'entries',
};

/// generatedAt kanonik ketat: `YYYY-MM-DDTHH:MM:SS[.fff](Z|±HH:MM)`.
/// Bentuk longgar DateTime.parse (spasi, tanpa titik dua offset,
/// tanggal overflow yang dinormalisasi diam-diam) ditolak.
final RegExp _generatedAtPattern = RegExp(
  r'^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})'
  r'(?:\.\d{1,6})?(Z|[+-]\d{2}:\d{2})$',
);

DateTime? _parseGeneratedAtStrict(String raw) {
  final match = _generatedAtPattern.firstMatch(raw);
  if (match == null) return null;
  final year = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final day = int.parse(match.group(3)!);
  final hour = int.parse(match.group(4)!);
  final minute = int.parse(match.group(5)!);
  final second = int.parse(match.group(6)!);
  if (month < 1 || month > 12) return null;
  if (hour > 23 || minute > 59 || second > 59) return null;
  final leap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0;
  const daysInMonth = <int>[31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
  final maxDay = month == 2 && leap ? 29 : daysInMonth[month - 1];
  if (day < 1 || day > maxDay) return null;
  final zone = match.group(7)!;
  if (zone != 'Z') {
    final offsetHour = int.parse(zone.substring(1, 3));
    final offsetMinute = int.parse(zone.substring(4, 6));
    if (offsetMinute > 59) return null;
    // Offset nyata: -12:00..+14:00.
    final total = offsetHour * 60 + offsetMinute;
    if (zone.startsWith('+') && total > 14 * 60) return null;
    if (zone.startsWith('-') && total > 12 * 60) return null;
  }
  return DateTime.tryParse(raw);
}

/// Parse + validasi index plugin ekstensi. Tidak pernah crash:
/// pelanggaran menjadi [HutatsuExtPluginIndexException].
HutatsuExtPluginIndex parseHutatsuExtPluginIndex(
  String jsonText, {
  DateTime? now,
}) {
  try {
    if (utf8.encode(jsonText).length > hutatsuExtPluginIndexMaxBytes) {
      _reject(HutatsuExtPluginIndexReject.tooLarge,
          'index melebihi $hutatsuExtPluginIndexMaxBytes byte');
    }
    if (hutatsuExtPluginJsonHasDuplicateKeys(jsonText)) {
      _reject(HutatsuExtPluginIndexReject.duplicateKey,
          'kunci JSON duplikat ditolak (fail-closed)');
    }
    Object? decoded;
    try {
      decoded = jsonDecode(jsonText);
    } on FormatException catch (e) {
      _reject(HutatsuExtPluginIndexReject.malformedJson, e.message);
    }
    if (decoded is! Map) {
      _reject(HutatsuExtPluginIndexReject.notAnObject,
          'index: bukan objek JSON');
    }
    final root = <String, Object?>{};
    for (final entry in decoded.entries) {
      final key = entry.key;
      if (key is! String) {
        _reject(HutatsuExtPluginIndexReject.wrongType,
            'index: kunci bukan string');
      }
      root[key] = entry.value;
    }
    for (final key in root.keys) {
      if (hutatsuExtPluginFieldIsCredential(key)) {
        _reject(HutatsuExtPluginIndexReject.credentialField,
            'index: field kredensial "$key" dilarang');
      }
      if (!_indexFields.contains(key)) {
        _reject(HutatsuExtPluginIndexReject.unknownField,
            'index: field tak dikenal "$key" (fail-closed)');
      }
    }
    for (final field in _indexFields) {
      if (!root.containsKey(field)) {
        _reject(HutatsuExtPluginIndexReject.missingField,
            'index: field wajib "$field" hilang');
      }
    }

    final schemaVersion = root['schemaVersion'];
    if (schemaVersion is! int) {
      _reject(HutatsuExtPluginIndexReject.wrongType,
          'index: "schemaVersion" harus int');
    }
    if (schemaVersion != hutatsuExtPluginIndexSchemaVersion) {
      _reject(
          HutatsuExtPluginIndexReject.unsupportedSchemaVersion,
          'schemaVersion $schemaVersion tidak didukung '
          '(hanya $hutatsuExtPluginIndexSchemaVersion)');
    }

    final generatedAtRaw = root['generatedAt'];
    if (generatedAtRaw is! String) {
      _reject(HutatsuExtPluginIndexReject.badGeneratedAt,
          'generatedAt wajib ISO-8601 kanonik dengan zona waktu');
    }
    final generatedAt = _parseGeneratedAtStrict(generatedAtRaw);
    if (generatedAt == null) {
      _reject(HutatsuExtPluginIndexReject.badGeneratedAt,
          'generatedAt tidak kanonik: "$generatedAtRaw"');
    }
    final effectiveNow = now ?? DateTime.now();
    if (generatedAt
        .isAfter(effectiveNow.add(hutatsuExtPluginIndexFutureSkew))) {
      _reject(HutatsuExtPluginIndexReject.generatedAtFuture,
          'generatedAt dari masa depan ditolak');
    }
    if (generatedAt
        .isBefore(effectiveNow.subtract(hutatsuExtPluginIndexMaxAge))) {
      _reject(HutatsuExtPluginIndexReject.generatedAtStale,
          'generatedAt basi (lebih dari '
          '${hutatsuExtPluginIndexMaxAge.inDays} hari)');
    }

    final rawEntries = root['entries'];
    if (rawEntries is! List) {
      _reject(HutatsuExtPluginIndexReject.entriesNotAList,
          'index: "entries" harus array');
    }
    if (rawEntries.length > hutatsuExtPluginIndexMaxEntries) {
      _reject(HutatsuExtPluginIndexReject.tooLarge,
          'entries melebihi $hutatsuExtPluginIndexMaxEntries');
    }

    final entries = <HutatsuExtPluginManifest>[];
    final seenIds = <String>{};
    final seenSites = <String>{};
    final seenBaseHosts = <String>{};
    for (var i = 0; i < rawEntries.length; i++) {
      HutatsuExtPluginManifest manifest;
      try {
        manifest = hutatsuExtPluginManifestFromJson(rawEntries[i],
            where: 'entries[$i]');
      } on HutatsuExtPluginManifestException catch (e) {
        _reject(HutatsuExtPluginIndexReject.badManifest, e.detail,
            manifestReason: e.reason);
      }
      if (!seenIds.add(manifest.id)) {
        _reject(HutatsuExtPluginIndexReject.duplicateId,
            'entries[$i]: id duplikat "${manifest.id}"');
      }
      if (!seenSites.add(manifest.site.siteId)) {
        _reject(HutatsuExtPluginIndexReject.duplicateSite,
            'entries[$i]: siteId duplikat "${manifest.site.siteId}"');
      }
      // Satu host base hanya boleh diklaim satu entri: dua plugin
      // berebut situs yang sama = ambiguitas kepercayaan.
      for (final host in manifest.site.baseHosts) {
        if (!seenBaseHosts.add(host)) {
          _reject(HutatsuExtPluginIndexReject.duplicateSite,
              'entries[$i]: host base duplikat antar-entri "$host"');
        }
      }
      entries.add(manifest);
    }

    return HutatsuExtPluginIndex(
      schemaVersion: schemaVersion,
      generatedAt: generatedAt,
      entries: List<HutatsuExtPluginManifest>.unmodifiable(entries),
    );
  } on HutatsuExtPluginIndexException {
    rethrow;
  } catch (e) {
    throw HutatsuExtPluginIndexException(
        HutatsuExtPluginIndexReject.malformedJson, 'tidak terbaca: $e');
  }
}
