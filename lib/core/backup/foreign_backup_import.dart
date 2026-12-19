import 'dart:convert';

import 'package:hutatsu/core/metadata/catalog_id_mapping.dart';

/// Import preview for backup/list files from OTHER apps.
///
/// Preview only: this library parses, normalises, dedupes, and builds
/// an import plan — it never writes to the library. The caller shows
/// the preview, the user confirms, and only then does an apply step
/// (outside this file) merge [ImportPlan.toAdd]. Entries that carry no
/// catalogue id are title-only: they land in [ImportPlan.needsReview],
/// never in the auto-apply set, because joining them by title is
/// exactly how the wrong show ends up in a library.
///
/// Supported shapes (JSON):
///  * legacy manga-reader backup (`{version, mangas: [...], categories}`)
///  * tracker/list export (`{entries|list|anime|manga: [...]}` with ids)
///  * a bare JSON array of title entries with ids/status/progress
///  * this app's own backup payload — recognised and routed back to
///    the existing restore flow instead of being half-imported here.
///
/// Binary backups (gzip/protobuf containers from reader apps) are
/// detected and reported as unsupported with the reason, not guessed
/// at. Everything is capped and sanitised: a hostile or corrupt file
/// produces a preview with skipped rows, not a crash or a huge alloc.

enum ForeignBackupFormat {
  hutatsu,
  legacyMangaJson,
  trackerListJson,
  genericListJson,
  unsupportedBinary,
  unknown,
}

enum ImportStatus { watching, completed, planned, paused, dropped, unknown }

class ForeignImportEntry {
  const ForeignImportEntry({
    required this.title,
    required this.ids,
    this.status = ImportStatus.unknown,
    this.progress,
    this.score,
    this.categories = const [],
  });

  final String title;
  final CatalogIds ids;
  final ImportStatus status;

  /// Episodes watched / chapters read, when the source states it.
  final int? progress;

  /// Normalised to 0..10 (100-point scales are divided by 10).
  final double? score;
  final List<String> categories;

  /// True when the entry can be joined by id. Title-only entries must
  /// be reviewed, never auto-applied.
  bool get hasId => !ids.isEmpty;

  String get dedupeKey =>
      ids.dedupeKey ?? 'title:${CatalogIdResolver.normalizeTitle(title)}';

  ForeignImportEntry mergeDuplicate(ForeignImportEntry other) {
    final progresses = [progress, other.progress].whereType<int>();
    final scores = [score, other.score].whereType<double>();
    return ForeignImportEntry(
      title: title.isNotEmpty ? title : other.title,
      ids: ids.merge(other.ids),
      status: status != ImportStatus.unknown ? status : other.status,
      progress: progresses.isEmpty
          ? null
          : progresses.reduce((a, b) => a > b ? a : b),
      score: scores.isEmpty ? null : scores.first,
      categories: {...categories, ...other.categories}.take(20).toList(),
    );
  }
}

class SkippedImportRow {
  const SkippedImportRow({required this.index, required this.reason});
  final int index;
  final String reason;
}

class ForeignImportPreview {
  const ForeignImportPreview({
    required this.format,
    required this.entries,
    required this.totalRows,
    this.skipped = const [],
    this.duplicateCount = 0,
    this.conflictCount = 0,
    this.warnings = const [],
    this.bundleNames = const [],
  });

  final ForeignBackupFormat format;

  /// Deduped entries, in first-seen order.
  final List<ForeignImportEntry> entries;
  final int totalRows;
  final List<SkippedImportRow> skipped;

  /// Rows merged away as duplicates of an earlier entry.
  final int duplicateCount;

  /// Duplicates whose status/progress disagreed with the kept entry.
  /// The preview keeps the furthest progress; the count lets the UI
  /// say so instead of silently choosing.
  final int conflictCount;
  final List<String> warnings;

  /// For [ForeignBackupFormat.hutatsu]: bundle names present, so the
  /// UI can hand off to the existing restore flow with context.
  final List<String> bundleNames;

  bool get isSupported =>
      format != ForeignBackupFormat.unsupportedBinary &&
      format != ForeignBackupFormat.unknown;

  int get withIdCount => entries.where((e) => e.hasId).length;
  int get titleOnlyCount => entries.length - withIdCount;
}

class ImportPlan {
  const ImportPlan({
    required this.toAdd,
    required this.alreadyPresent,
    required this.needsReview,
  });

  /// Id-joined entries not already in the library: safe to apply
  /// after the user confirms the preview.
  final List<ForeignImportEntry> toAdd;

  /// Id-joined entries whose id is already in the library.
  final List<ForeignImportEntry> alreadyPresent;

  /// Title-only entries. Excluded from auto-apply on purpose.
  final List<ForeignImportEntry> needsReview;
}

/// Split a preview against the library's existing dedupe keys
/// (see [CatalogIds.dedupeKey]). Pure; writes nothing.
ImportPlan buildImportPlan(
  ForeignImportPreview preview,
  Set<String> existingKeys,
) {
  final toAdd = <ForeignImportEntry>[];
  final present = <ForeignImportEntry>[];
  final review = <ForeignImportEntry>[];
  for (final entry in preview.entries) {
    if (!entry.hasId) {
      review.add(entry);
    } else if (entry.ids.allKeys.any(existingKeys.contains)) {
      present.add(entry);
    } else {
      toAdd.add(entry);
    }
  }
  return ImportPlan(
    toAdd: toAdd,
    alreadyPresent: present,
    needsReview: review,
  );
}

const int _maxEntries = 20000;
const int _maxSkippedListed = 50;
const int _maxTitleLength = 300;

/// Preview from raw file bytes. Detects binary containers honestly
/// instead of feeding them to the JSON parser and reporting garbage.
ForeignImportPreview previewForeignBackupBytes(List<int> bytes) {
  if (bytes.length >= 2 && bytes[0] == 0x1f && bytes[1] == 0x8b) {
    return const ForeignImportPreview(
      format: ForeignBackupFormat.unsupportedBinary,
      entries: [],
      totalRows: 0,
      warnings: [
        'gzip container (reader-app protobuf backup): '
            'export a JSON list from that app instead',
      ],
    );
  }
  if (bytes.length >= 2 && bytes[0] == 0x50 && bytes[1] == 0x4b) {
    return const ForeignImportPreview(
      format: ForeignBackupFormat.unsupportedBinary,
      entries: [],
      totalRows: 0,
      warnings: ['zip container: extract the JSON list inside first'],
    );
  }
  final String text;
  try {
    text = utf8.decode(bytes);
  } on FormatException {
    return const ForeignImportPreview(
      format: ForeignBackupFormat.unsupportedBinary,
      entries: [],
      totalRows: 0,
      warnings: ['not UTF-8 text; binary backups are not importable here'],
    );
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(text);
  } on FormatException {
    return const ForeignImportPreview(
      format: ForeignBackupFormat.unknown,
      entries: [],
      totalRows: 0,
      warnings: ['not valid JSON'],
    );
  }
  return previewForeignBackup(decoded);
}

/// Preview from an already-decoded JSON value.
ForeignImportPreview previewForeignBackup(Object? decoded) {
  if (decoded is Map) {
    final map = Map<String, dynamic>.from(decoded);
    final bundles = map['bundles'];
    if (bundles is Map && map.containsKey('version')) {
      return ForeignImportPreview(
        format: ForeignBackupFormat.hutatsu,
        entries: const [],
        totalRows: 0,
        bundleNames: bundles.keys.map((k) => '$k').toList(),
        warnings: const [
          'this is a Hutatsu backup: use the normal restore flow',
        ],
      );
    }
    if (map['mangas'] is List) {
      return _previewLegacyManga(map);
    }
    for (final key in ['entries', 'list', 'anime', 'manga', 'items']) {
      if (map[key] is List) {
        return _previewEntryList(
          map[key] as List,
          ForeignBackupFormat.trackerListJson,
        );
      }
    }
    return const ForeignImportPreview(
      format: ForeignBackupFormat.unknown,
      entries: [],
      totalRows: 0,
      warnings: ['JSON object with no recognised entry list'],
    );
  }
  if (decoded is List) {
    return _previewEntryList(decoded, ForeignBackupFormat.genericListJson);
  }
  return const ForeignImportPreview(
    format: ForeignBackupFormat.unknown,
    entries: [],
    totalRows: 0,
    warnings: ['expected a JSON object or array'],
  );
}

ForeignImportPreview _previewLegacyManga(Map<String, dynamic> map) {
  final mangas = map['mangas'] as List;
  final categoryNames = <int, String>{};
  final rawCategories = map['categories'];
  if (rawCategories is List) {
    for (var i = 0; i < rawCategories.length; i++) {
      final c = rawCategories[i];
      if (c is Map && c['name'] != null) {
        categoryNames[i] = _clean('${c['name']}', 50);
      } else if (c is String) {
        categoryNames[i] = _clean(c, 50);
      }
    }
  }

  final rows = <Map<String, dynamic>>[];
  for (final item in mangas.take(_maxEntries)) {
    if (item is! Map) {
      rows.add(const {});
      continue;
    }
    final entry = Map<String, dynamic>.from(item);
    final manga = entry['manga'] is Map
        ? Map<String, dynamic>.from(entry['manga'] as Map)
        : entry;
    final chapters = entry['chapters'];
    int? readCount;
    if (chapters is List) {
      readCount = chapters
          .where((c) => c is Map && c['read'] == true)
          .length;
    }
    final cats = <String>[];
    final rawCats = entry['categories'];
    if (rawCats is List) {
      for (final c in rawCats) {
        if (c is num && categoryNames[c.toInt()] != null) {
          cats.add(categoryNames[c.toInt()]!);
        } else if (c is String) {
          cats.add(_clean(c, 50));
        }
      }
    }
    // Tracker links in this format key ids by an opaque sync-service
    // number. Guessing which service a number means would mis-join
    // entries, so only explicit id fields are read; the rest stay
    // title-only for review.
    rows.add({
      'title': manga['title'] ?? manga['name'],
      'malId': manga['malId'] ?? entry['malId'],
      'anilistId': manga['anilistId'] ?? entry['anilistId'],
      'kitsuId': manga['kitsuId'] ?? entry['kitsuId'],
      'progress': readCount,
      'categories': cats,
      'status': entry['status'],
    });
  }
  return _finish(rows, mangas.length, ForeignBackupFormat.legacyMangaJson);
}

ForeignImportPreview _previewEntryList(
  List<dynamic> list,
  ForeignBackupFormat format,
) {
  final rows = <Map<String, dynamic>>[];
  for (final item in list.take(_maxEntries)) {
    if (item is Map) {
      final entry = Map<String, dynamic>.from(item);
      // Tracker exports often nest the media under `media`/`entry`.
      final media = entry['media'] is Map
          ? Map<String, dynamic>.from(entry['media'] as Map)
          : entry['entry'] is Map
          ? Map<String, dynamic>.from(entry['entry'] as Map)
          : const <String, dynamic>{};
      rows.add({...media, ...entry});
    } else {
      rows.add(const {});
    }
  }
  return _finish(rows, list.length, format);
}

ForeignImportPreview _finish(
  List<Map<String, dynamic>> rows,
  int totalRows,
  ForeignBackupFormat format,
) {
  final skipped = <SkippedImportRow>[];
  final warnings = <String>[];
  if (totalRows > _maxEntries) {
    warnings.add(
      'file has $totalRows rows; only the first $_maxEntries are previewed',
    );
  }
  final byKey = <String, ForeignImportEntry>{};
  final order = <String>[];
  var duplicates = 0;
  var conflicts = 0;

  for (var i = 0; i < rows.length; i++) {
    final entry = _parseEntry(rows[i]);
    if (entry == null) {
      if (skipped.length < _maxSkippedListed) {
        skipped.add(
          SkippedImportRow(index: i, reason: 'no usable title or id'),
        );
      }
      continue;
    }
    final key = entry.dedupeKey;
    final existing = byKey[key];
    if (existing == null) {
      byKey[key] = entry;
      order.add(key);
    } else {
      duplicates++;
      if ((existing.progress != null &&
              entry.progress != null &&
              existing.progress != entry.progress) ||
          (existing.status != ImportStatus.unknown &&
              entry.status != ImportStatus.unknown &&
              existing.status != entry.status)) {
        conflicts++;
      }
      byKey[key] = existing.mergeDuplicate(entry);
    }
  }

  return ForeignImportPreview(
    format: format,
    entries: [for (final key in order) byKey[key]!],
    totalRows: totalRows,
    skipped: skipped,
    duplicateCount: duplicates,
    conflictCount: conflicts,
    warnings: warnings,
  );
}

ForeignImportEntry? _parseEntry(Map<String, dynamic> row) {
  if (row.isEmpty) return null;
  final rawTitle =
      row['title'] ?? row['name'] ?? row['romaji'] ?? row['english'];
  final title = rawTitle is Map
      ? _clean(
          '${rawTitle['romaji'] ?? rawTitle['english'] ?? rawTitle['native'] ?? ''}',
          _maxTitleLength,
        )
      : _clean('${rawTitle ?? ''}', _maxTitleLength);
  final ids = CatalogIds.fromJson(row);
  if (title.isEmpty && ids.isEmpty) return null;

  int? progress;
  for (final key in [
    'progress',
    'watched_episodes',
    'watchedEpisodes',
    'read_chapters',
    'chaptersRead',
    'episodesWatched',
  ]) {
    final v = row[key];
    if (v is num) {
      progress = v.toInt().clamp(0, 100000);
      break;
    }
  }

  double? score;
  final rawScore = row['score'] ?? row['rating'] ?? row['my_score'];
  if (rawScore is num && rawScore > 0) {
    // 100-point scales normalise to 0..10; a stated 0 means unrated
    // in these exports, not a zero score.
    score = (rawScore > 10 ? rawScore / 10 : rawScore.toDouble()).clamp(
      0.0,
      10.0,
    );
  }

  final categories = <String>[];
  final rawCats = row['categories'] ?? row['tags'] ?? row['lists'];
  if (rawCats is List) {
    for (final c in rawCats.take(20)) {
      final name = c is Map ? '${c['name'] ?? ''}' : '$c';
      final cleaned = _clean(name, 50);
      if (cleaned.isNotEmpty) categories.add(cleaned);
    }
  }

  return ForeignImportEntry(
    title: title,
    ids: ids,
    status: _parseStatus(row['status'] ?? row['my_status']),
    progress: progress,
    score: score,
    categories: categories,
  );
}

ImportStatus _parseStatus(Object? raw) {
  final s = '${raw ?? ''}'.toLowerCase().replaceAll(RegExp('[^a-z]'), '');
  return switch (s) {
    'watching' || 'reading' || 'current' || 'inprogress' =>
      ImportStatus.watching,
    'completed' || 'complete' || 'finished' => ImportStatus.completed,
    'planned' ||
    'plantowatch' ||
    'plantoread' ||
    'planning' => ImportStatus.planned,
    'paused' || 'onhold' => ImportStatus.paused,
    'dropped' => ImportStatus.dropped,
    _ => ImportStatus.unknown,
  };
}

/// Strip control characters and cap length. Imported text is display
/// data only; nothing here is ever executed or fetched.
String _clean(String s, int maxLength) {
  final cleaned = s
      .replaceAll(RegExp(r'[\x00-\x1f\x7f]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return cleaned.length <= maxLength
      ? cleaned
      : cleaned.substring(0, maxLength).trim();
}
