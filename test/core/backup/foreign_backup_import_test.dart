import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/backup/foreign_backup_import.dart';

// Foreign backup import is preview-only: parse, dedupe, plan. Nothing
// here writes; title-only entries are never auto-applied.
void main() {
  group('tracker list JSON', () {
    final preview = previewForeignBackup({
      'entries': [
        {
          'title': 'Frieren',
          'mal_id': 52991,
          'anilist_id': 154587,
          'status': 'watching',
          'progress': 12,
          'score': 90,
        },
        {
          'title': {'romaji': 'Dungeon Meshi'},
          'idMal': 49596,
          'status': 'COMPLETED',
          'progress': 24,
          'score': 8.5,
        },
        {'title': 'Some Obscure Show', 'status': 'planned'},
        {'progress': 3}, // no title, no id: skipped
        {
          'title': 'Frieren',
          'mal_id': 52991,
          'status': 'completed',
          'progress': 28,
        },
      ],
    });

    test('format, counts, dedupe, conflict', () {
      expect(preview.format, ForeignBackupFormat.trackerListJson);
      expect(preview.totalRows, 5);
      expect(preview.entries.length, 3);
      expect(preview.duplicateCount, 1);
      expect(preview.conflictCount, 1);
      expect(preview.skipped.length, 1);
      expect(preview.withIdCount, 2);
      expect(preview.titleOnlyCount, 1);
    });

    test('duplicate merge keeps furthest progress, score normalised', () {
      final frieren = preview.entries.first;
      expect(frieren.progress, 28);
      expect(frieren.score, 9.0); // 90 on a 100-point scale
      expect(frieren.ids.mal, 52991);
      expect(frieren.ids.anilist, 154587);
    });

    test('plan: title-only needs review, present id excluded', () {
      final plan = buildImportPlan(preview, {'mal:49596'});
      expect(plan.toAdd.map((e) => e.title), ['Frieren']);
      expect(plan.alreadyPresent.length, 1);
      expect(plan.needsReview.single.title, 'Some Obscure Show');
    });
  });

  group('legacy manga backup JSON', () {
    final preview = previewForeignBackup({
      'version': 2,
      'categories': [
        {'name': 'Reading'},
      ],
      'mangas': [
        {
          'manga': {'title': 'Berserk', 'url': '/manga/berserk'},
          'chapters': [
            {'read': true},
            {'read': true},
            {'read': false},
          ],
          'categories': [0],
          'track': [
            {'syncId': 1, 'mediaId': 2},
          ],
        },
      ],
    });

    test('read chapters and categories previewed', () {
      expect(preview.format, ForeignBackupFormat.legacyMangaJson);
      final e = preview.entries.single;
      expect(e.title, 'Berserk');
      expect(e.progress, 2);
      expect(e.categories, ['Reading']);
    });

    test('opaque tracker sync numbers are not guessed into ids', () {
      expect(preview.entries.single.hasId, isFalse);
      expect(preview.titleOnlyCount, 1);
    });
  });

  group('generic array + own backup + binary', () {
    test('bare array with TMDB/Kitsu ids', () {
      final preview = previewForeignBackup([
        {
          'name': 'A Film',
          'tmdbId': 603,
          'media_type': 'movie',
          'status': 'completed',
        },
        {'name': 'Kitsu Show', 'kitsu_id': '12345', 'status': 'on_hold'},
      ]);
      expect(preview.format, ForeignBackupFormat.genericListJson);
      expect(preview.withIdCount, 2);
      expect(preview.entries.first.ids.tmdbIsTv, isFalse);
      expect(preview.entries.last.status, ImportStatus.paused);
    });

    test('own backup is routed to restore, not half-imported', () {
      final preview = previewForeignBackup({
        'app': 'hutatsu',
        'version': 1,
        'bundles': {'library': {}, 'settings': {}},
      });
      expect(preview.format, ForeignBackupFormat.hutatsu);
      expect(preview.entries, isEmpty);
      expect(preview.bundleNames, containsAll(['library', 'settings']));
    });

    test('gzip/protobuf container reported unsupported honestly', () {
      final preview = previewForeignBackupBytes([0x1f, 0x8b, 0x08, 0x00]);
      expect(preview.format, ForeignBackupFormat.unsupportedBinary);
      expect(preview.isSupported, isFalse);
      expect(preview.warnings.single, contains('gzip'));
    });

    test('invalid JSON and unknown shapes do not crash', () {
      expect(
        previewForeignBackupBytes(utf8.encode('{nope')).format,
        ForeignBackupFormat.unknown,
      );
      expect(previewForeignBackup(42).format, ForeignBackupFormat.unknown);
      expect(
        previewForeignBackup({'hello': 'world'}).format,
        ForeignBackupFormat.unknown,
      );
    });
  });

  group('hostile input caps', () {
    test('control characters stripped, title capped, progress clamped', () {
      final preview = previewForeignBackup([
        {
          'title': 'Bad\x00Title\n${'x' * 400}',
          'malId': 1,
          'progress': -5,
          'score': 999,
        },
        {'title': 'Negative Id', 'malId': -1},
      ]);
      final e = preview.entries.first;
      expect(e.title, isNot(contains('\x00')));
      expect(e.title.length, lessThanOrEqualTo(300));
      expect(e.progress, 0);
      expect(e.score, 10.0);
      // Negative id is absent identity: title-only, review bucket.
      expect(preview.entries.last.hasId, isFalse);
    });

    test('row cap is previewed with a warning, not an OOM', () {
      final preview = previewForeignBackup([
        for (var i = 0; i < 20005; i++) {'title': 'T$i', 'malId': i + 1},
      ]);
      expect(preview.entries.length, 20000);
      expect(preview.warnings.single, contains('20005'));
    });
  });
}
