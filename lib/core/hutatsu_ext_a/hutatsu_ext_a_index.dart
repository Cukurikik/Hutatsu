/// Parser + validator `index.json` ekstensi klaster A,
/// fail-closed: index adalah permukaan kepercayaan, jadi
/// field tak dikenal ditolak (field baru = naikkan
/// schemaVersion dulu), bukan diabaikan.
library;

import 'dart:convert';

import 'hutatsu_ext_a_artifact.dart';
import 'hutatsu_ext_a_catalog.dart';

enum HutatsuExtAIndexReject {
  tooLarge,
  notJsonObject,
  unknownField,
  missingField,
  badSchemaVersion,
  badGeneratedAt,
  generatedAtTooFarFuture,
  tooManyEntries,
  badEntry,
  duplicateId,
  unknownCatalogId,
  badVersion,
  badLang,
  badNsfw,
  badArtifactUrl,
  blacklistedHost,
  badSha256,
}

class HutatsuExtAIndexEntry {
  const HutatsuExtAIndexEntry({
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

class HutatsuExtAIndex {
  const HutatsuExtAIndex({
    required this.generatedAt,
    required this.entries,
  });

  final DateTime generatedAt;
  final List<HutatsuExtAIndexEntry> entries;
}

class HutatsuExtAIndexResult {
  const HutatsuExtAIndexResult.ok(this.index) : reject = null;
  const HutatsuExtAIndexResult.rejected(this.reject) : index = null;

  final HutatsuExtAIndex? index;
  final HutatsuExtAIndexReject? reject;
  bool get isOk => index != null;
}

const int hutatsuExtAIndexMaxBytes = 1024 * 1024;
const int hutatsuExtAIndexMaxEntries = 512;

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
  r'(-[0-9A-Za-z.-]+)?(\+[0-9A-Za-z.-]+)?$',
);
final RegExp _lang = RegExp(r'^[a-z]{2}(-[A-Z]{2})?$');
final RegExp _hasTimezone = RegExp(r'(Z|[+-]\d{2}:?\d{2})$');

HutatsuExtAIndexResult hutatsuExtAParseIndex(
  String raw, {
  DateTime? now,
}) {
  if (utf8.encode(raw).length > hutatsuExtAIndexMaxBytes) {
    return const HutatsuExtAIndexResult.rejected(
      HutatsuExtAIndexReject.tooLarge,
    );
  }
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return const HutatsuExtAIndexResult.rejected(
      HutatsuExtAIndexReject.notJsonObject,
    );
  }
  if (decoded is! Map<String, dynamic>) {
    return const HutatsuExtAIndexResult.rejected(
      HutatsuExtAIndexReject.notJsonObject,
    );
  }
  for (final key in decoded.keys) {
    if (!_indexFields.contains(key)) {
      return const HutatsuExtAIndexResult.rejected(
        HutatsuExtAIndexReject.unknownField,
      );
    }
  }
  for (final key in _indexFields) {
    if (!decoded.containsKey(key)) {
      return const HutatsuExtAIndexResult.rejected(
        HutatsuExtAIndexReject.missingField,
      );
    }
  }
  if (decoded['schemaVersion'] != 1) {
    return const HutatsuExtAIndexResult.rejected(
      HutatsuExtAIndexReject.badSchemaVersion,
    );
  }
  final generatedRaw = decoded['generatedAt'];
  if (generatedRaw is! String || !_hasTimezone.hasMatch(generatedRaw)) {
    return const HutatsuExtAIndexResult.rejected(
      HutatsuExtAIndexReject.badGeneratedAt,
    );
  }
  final generatedAt = DateTime.tryParse(generatedRaw);
  if (generatedAt == null) {
    return const HutatsuExtAIndexResult.rejected(
      HutatsuExtAIndexReject.badGeneratedAt,
    );
  }
  final reference = now ?? DateTime.now();
  if (generatedAt.isAfter(reference.add(const Duration(hours: 24)))) {
    return const HutatsuExtAIndexResult.rejected(
      HutatsuExtAIndexReject.generatedAtTooFarFuture,
    );
  }
  final rawEntries = decoded['entries'];
  if (rawEntries is! List) {
    return const HutatsuExtAIndexResult.rejected(
      HutatsuExtAIndexReject.badEntry,
    );
  }
  if (rawEntries.length > hutatsuExtAIndexMaxEntries) {
    return const HutatsuExtAIndexResult.rejected(
      HutatsuExtAIndexReject.tooManyEntries,
    );
  }
  final entries = <HutatsuExtAIndexEntry>[];
  final seen = <String>{};
  for (final rawEntry in rawEntries) {
    if (rawEntry is! Map<String, dynamic>) {
      return const HutatsuExtAIndexResult.rejected(
        HutatsuExtAIndexReject.badEntry,
      );
    }
    for (final key in rawEntry.keys) {
      if (!_entryFields.contains(key)) {
        return const HutatsuExtAIndexResult.rejected(
          HutatsuExtAIndexReject.unknownField,
        );
      }
    }
    for (final key in _entryFields) {
      if (!rawEntry.containsKey(key)) {
        return const HutatsuExtAIndexResult.rejected(
          HutatsuExtAIndexReject.missingField,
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
      return const HutatsuExtAIndexResult.rejected(
        HutatsuExtAIndexReject.badEntry,
      );
    }
    if (!seen.add(id)) {
      return const HutatsuExtAIndexResult.rejected(
        HutatsuExtAIndexReject.duplicateId,
      );
    }
    if (hutatsuExtAById(id) == null) {
      return const HutatsuExtAIndexResult.rejected(
        HutatsuExtAIndexReject.unknownCatalogId,
      );
    }
    if (name is! String || name.isEmpty || name.length > 120) {
      return const HutatsuExtAIndexResult.rejected(
        HutatsuExtAIndexReject.badEntry,
      );
    }
    if (version is! String || !_semver.hasMatch(version)) {
      return const HutatsuExtAIndexResult.rejected(
        HutatsuExtAIndexReject.badVersion,
      );
    }
    if (lang is! String || !_lang.hasMatch(lang)) {
      return const HutatsuExtAIndexResult.rejected(
        HutatsuExtAIndexReject.badLang,
      );
    }
    if (nsfw is! bool) {
      return const HutatsuExtAIndexResult.rejected(
        HutatsuExtAIndexReject.badNsfw,
      );
    }
    if (artifactUrl is! String) {
      return const HutatsuExtAIndexResult.rejected(
        HutatsuExtAIndexReject.badArtifactUrl,
      );
    }
    final uri = Uri.tryParse(artifactUrl);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return const HutatsuExtAIndexResult.rejected(
        HutatsuExtAIndexReject.badArtifactUrl,
      );
    }
    if (hutatsuExtAIsBlacklistedHost(uri.host)) {
      return const HutatsuExtAIndexResult.rejected(
        HutatsuExtAIndexReject.blacklistedHost,
      );
    }
    if (sha is! String || !hutatsuExtAIsSha256(sha)) {
      return const HutatsuExtAIndexResult.rejected(
        HutatsuExtAIndexReject.badSha256,
      );
    }
    entries.add(
      HutatsuExtAIndexEntry(
        id: id,
        name: name,
        version: version,
        lang: lang,
        nsfw: nsfw,
        artifactUrl: artifactUrl,
        sha256: sha,
      ),
    );
  }
  return HutatsuExtAIndexResult.ok(
    HutatsuExtAIndex(generatedAt: generatedAt, entries: entries),
  );
}
