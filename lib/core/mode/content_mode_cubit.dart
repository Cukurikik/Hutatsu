import 'dart:async';
import 'package:hutatsu/core/hive/safe_box.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hive/hive.dart';

import '../app_mode.dart';
import '../locator/service_locator.dart';
import '../repository/source_repository.dart';
import '../state/active_source_cubit.dart';
import 'content_mode.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/logging/observability.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// App-wide content mode (anime | manga | novel), persisted across launches.
/// Also remembers the active source separately per mode, so flipping to Manga
/// and back never disturbs the anime source selection.
class ContentModeCubit extends Cubit<ContentMode> {
  ContentModeCubit._(this._box, this._active, super.initial);

  /// Pemilik deklaratif box mode konten (docs/STATE-DI-HIVE.md).
  static const String boxName = 'content_mode';

  final Box _box;
  final ActiveSourceCubit _active;

  static Future<ContentModeCubit> create(ActiveSourceCubit active) async {
    final box = await openBoxSafely(boxName);
    final cubit = ContentModeCubit._(box, active, _restore(box));
    Observability.mode(cubit.state.name);
    return cubit;
  }

  static ContentMode _restore(Box box) {
    // The TV is video-only: a manga or novel mode saved before those modes
    // were removed from the TV must not come back.
    if (sl.isRegistered<AppMode>() && sl<AppMode>().isTv) {
      return ContentMode.anime;
    }
    final stored = box.get('mode') as String?;
    if (stored == null) return ContentMode.anime;
    try {
      return ContentMode.values.byName(stored);
    } catch (_) {
      return ContentMode.anime;
    }
  }

  /// True if [id] is a currently-loaded source. [SourceRepository] is
  /// registered in the injector *after* this cubit, so it can't be a
  /// constructor dependency — looked up lazily here instead, the same way
  /// injector.dart itself guards optional-late dependencies (see
  /// `sl.isRegistered<PlaybackPrefs>()` there). By the time a user can tap
  /// the mode switcher, SourceRepository is long since registered; if for
  /// some reason it isn't yet, we can't validate, so trust the id rather
  /// than dropping a legitimate pick.
  bool _sourceStillLoaded(EntityId id) {
    if (!sl.isRegistered<SourceRepository>()) return true;
    return sl<SourceRepository>().loadedSources.any((s) => s.id == id);
  }

  /// Cheap ID-only mode check; Mangayomi's key encodes its declared type.
  static bool _sourceInMode(EntityId id, ContentMode m) =>
      sourceIdMatchesContentMode(SourceId(id), m);

  /// No valid remembered source for [m] — don't leave a source from another
  /// mode active (the "enter Novel and the header still shows an anime source"
  /// bug). Keep the current pick if it already fits [m], otherwise land on the
  /// first loaded source of the mode. Guarded on SourceRepository like
  /// [_sourceStillLoaded]: if it isn't ready we can't enumerate, so leave the
  /// source alone.
  void _fallBackToModeSource(ContentMode m) {
    if (!sl.isRegistered<SourceRepository>()) return;
    if (_sourceInMode(EntityId(_active.state), m)) return; // already fits — keep it
    for (final s in sl<SourceRepository>().loadedSources) {
      if (_sourceInMode(s.id, m)) {
        _active.setSource(s.id);
        return;
      }
    }
  }

  /// Boot safety net: make the restored mode's active source belong to that
  /// mode. Called once after SourceRepository is registered so a novel-mode
  /// launch that restored an anime source self-corrects. No-op for anime and
  /// for any already-correct pick.
  void ensureSourceForMode() => _fallBackToModeSource(state);

  Future<void> setMode(ContentMode m) async {
    if (m == state) return;
    // Capture the outgoing mode/source BEFORE emitting or restoring anything
    // — read after a restore, this would park the newly-restored source
    // under the OUTGOING mode's key instead of what was really active there.
    final outgoingMode = state;
    final outgoingSource = _active.state;
    emit(m); // update the UI first; persistence below is fire-and-forget.
    Observability.mode(m.name);

    // Restore the incoming mode's remembered source — but only if it's still
    // loaded. A stale/uninstalled id would otherwise leave Home silently
    // empty (ActiveSourceCubit emits it unvalidated and HomeCubit swallows
    // the resulting error into an empty section list).
    final remembered = _box.get('src.${m.name}') as String?;
    if (remembered != null &&
        remembered.isNotEmpty &&
        _sourceStillLoaded(EntityId(remembered))) {
      _active.setSource(EntityId(remembered));
    } else {
      // No valid remembered source for this mode — don't strand a reading mode
      // on the anime source that was active; land on a source of this mode.
      _fallBackToModeSource(m);
    }

    // Fire-and-forget; Hive serializes writes so ordering is preserved (same
    // rationale as ActiveSourceCubit.setSource). Each write catches its own
    // error so a failure can't surface as an unhandled zone error — the mode
    // switcher calls setMode without awaiting it — and can't block the other
    // key's write either.
    unawaited(
      _box
          .put('src.${outgoingMode.name}', outgoingSource)
          .catchError(
            (e) => ErrorReporting.debug(
              'failed to park $outgoingSource: $e', context: 'ContentModeCubit',
            ),
      ),
    );
    unawaited(
      _box
          .put('mode', m.name)
          .catchError(
            (e) => ErrorReporting.debug(
              'failed to persist mode ${m.name}: $e', context: 'ContentModeCubit',
            ),
      ),
    );
  }
}
