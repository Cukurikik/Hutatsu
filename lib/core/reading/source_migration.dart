import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import 'read_store.dart';

/// One chapter on either side of a source migration, identified by the
/// source-local id and matched across sources by chapter [number].
class MigrationChapter {
  const MigrationChapter({required this.id, required this.number});

  final String id;
  final double number;
}

class SourceMigrationResult {
  const SourceMigrationResult({
    required this.success,
    required this.originDeleted,
    required this.movedRead,
    required this.movedBookmarks,
    this.failure,
  });

  final bool success;

  /// True only when [SourceMigration.migrate]'s deleteOrigin callback
  /// actually ran — which happens strictly after every move succeeded.
  final bool originDeleted;
  final int movedRead;
  final int movedBookmarks;
  final String? failure;
}

/// Move a non-catalogue title to another source (AY30): reading
/// progress (high-water by chapter number, plus the exact position of
/// a part-read chapter), bookmarks and — via callback — its
/// category/My List row.
///
/// The origin is never deleted before success: target writes happen
/// first, the category move second, and deleteOrigin runs last, only
/// when everything before it succeeded. Any failure (identity flip,
/// incognito, category move refused, a write throwing) rolls the
/// target writes back to their pre-migration snapshots and leaves the
/// origin exactly as it was, so a dead source's title is never lost
/// by a half-finished move. Catalogue titles do not need this: their
/// progress already hangs off the canonical identity.
class SourceMigration {
  SourceMigration(this._read);

  final ReadStore _read;

  Future<SourceMigrationResult> migrate({
    required SourceId fromSource,
    required ShowId fromShow,
    required SourceId toSource,
    required ShowId toShow,
    required List<MigrationChapter> fromChapters,
    required List<MigrationChapter> toChapters,
    Future<bool> Function()? moveCategory,
    Future<void> Function()? deleteOrigin,
    required bool Function() identityIntact,
  }) async {
    SourceMigrationResult fail(String reason) => SourceMigrationResult(
      success: false,
      originDeleted: false,
      movedRead: 0,
      movedBookmarks: 0,
      failure: reason,
    );

    if (IncognitoMode.on) return fail('incognito');
    if (!identityIntact()) return fail('identity');
    if (fromSource.trim().isEmpty ||
        fromShow.trim().isEmpty ||
        toSource.trim().isEmpty ||
        toShow.trim().isEmpty) {
      return fail('identity');
    }
    if (fromSource == toSource && fromShow == toShow) {
      return fail('same-title');
    }

    // High-water: the highest finished origin chapter number. Every
    // target chapter at or below it counts as read, matching how a
    // reader experiences a run with gaps on the new source.
    double? highWater;
    final bookmarkedNumbers = <double>{};
    final partRead = <double, ReadMarkSnapshot>{};
    for (final ch in fromChapters) {
      final id = ChapterId(ch.id);
      if (_read.finished(fromSource, fromShow, id)) {
        if (highWater == null || ch.number > highWater) {
          highWater = ch.number;
        }
      } else {
        final snap = _read.snapshot(fromSource, fromShow, id);
        if (snap.existed && snap.pos > 0) partRead[ch.number] = snap;
      }
      if (_read.isBookmarked(fromSource, fromShow, id)) {
        bookmarkedNumbers.add(ch.number);
      }
    }

    // Snapshot every target record we may touch, for rollback.
    final targetSnapshots = <String, ReadMarkSnapshot>{};
    final targetBookmarks = <String, bool>{};
    for (final ch in toChapters) {
      final id = ChapterId(ch.id);
      targetSnapshots[ch.id] = _read.snapshot(toSource, toShow, id);
      targetBookmarks[ch.id] = _read.isBookmarked(toSource, toShow, id);
    }

    Future<void> rollback() async {
      for (final ch in toChapters) {
        final id = ChapterId(ch.id);
        await _read.restoreSnapshot(
          toSource,
          toShow,
          id,
          targetSnapshots[ch.id]!,
        );
        await _read.setBookmarked(
          toSource,
          toShow,
          id,
          bookmarked: targetBookmarks[ch.id]!,
        );
      }
    }

    var movedRead = 0;
    var movedBookmarks = 0;
    try {
      for (final ch in toChapters) {
        if (!identityIntact()) {
          await rollback();
          return fail('identity');
        }
        final id = ChapterId(ch.id);
        if (highWater != null && ch.number <= highWater) {
          if (!_read.finished(toSource, toShow, id)) movedRead++;
          await _read.setRead(toSource, toShow, id, read: true);
        } else if (partRead.containsKey(ch.number)) {
          await _read.restoreSnapshot(
            toSource,
            toShow,
            id,
            partRead[ch.number]!,
          );
        }
        if (bookmarkedNumbers.contains(ch.number) &&
            !_read.isBookmarked(toSource, toShow, id)) {
          await _read.setBookmarked(toSource, toShow, id, bookmarked: true);
          movedBookmarks++;
        }
      }
      if (moveCategory != null) {
        if (!identityIntact() || !await moveCategory()) {
          await rollback();
          return fail('category');
        }
      }
      if (!identityIntact()) {
        await rollback();
        return fail('identity');
      }
    } catch (_) {
      await rollback();
      return fail('write');
    }

    // Everything moved. Only now may the origin go.
    var originDeleted = false;
    if (deleteOrigin != null) {
      await deleteOrigin();
      originDeleted = true;
    }
    return SourceMigrationResult(
      success: true,
      originDeleted: originDeleted,
      movedRead: movedRead,
      movedBookmarks: movedBookmarks,
    );
  }
}
