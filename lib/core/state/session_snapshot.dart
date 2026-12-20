import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// P4 state restoration: the exact player/reader session that was on
/// screen when the process died, so a relaunch can offer to reopen the
/// same queue at the same position/page instead of landing on Home with
/// only a Continue card whose queue is re-resolved from scratch.
///
/// Written from the existing persist funnels (player `persist()`, reader
/// `saveProgress()`), cleared on explicit exit, and only ever offered
/// once per launch. Position/page themselves keep living in
/// ResumeStore/ReadStore — this snapshot carries the QUEUE and the
/// identity needed to reopen it exactly.
enum SessionKind { player, reader }

class SessionSnapshot {
  const SessionSnapshot({
    required this.kind,
    required this.sourceId,
    required this.showId,
    required this.showTitle,
    required this.queue,
    required this.index,
    required this.updatedMs,
    this.showUrl,
    this.cover,
    this.category,
    this.malId,
    this.positionMs = 0,
    this.durationMs = 0,
    this.pagePos = 0,
    this.pageTotal = 0,
  });

  final SessionKind kind;
  final SourceId sourceId;
  final String showId;
  final String showTitle;
  final List<Episode> queue;
  final int index;
  final int updatedMs;
  final String? showUrl;
  final String? cover;
  final String? category;
  final int? malId;
  final int positionMs;
  final int durationMs;
  final int pagePos;
  final int pageTotal;

  Episode get current => queue[index];

  /// A snapshot older than this is stale browsing history, not a process
  /// death to recover from — Continue Watching/Reading covers that.
  static const int maxAgeMs = 48 * 60 * 60 * 1000;

  bool isFresh(int nowMs) =>
      updatedMs > 0 && nowMs >= updatedMs && nowMs - updatedMs <= maxAgeMs;

  /// Player finished (>=92%, same line as ResumeMark.finished) or reader
  /// on the last page of the last chapter: nothing worth reopening.
  bool get finished {
    if (kind == SessionKind.player) {
      return durationMs > 0 && positionMs >= durationMs * 0.92;
    }
    return index >= queue.length - 1 &&
        pageTotal > 0 &&
        pagePos >= pageTotal - 1;
  }

  Map<String, dynamic> toMap() => {
    'v': 1,
    'kind': kind.name,
    'sourceId': '$sourceId',
    'showId': showId,
    'showTitle': showTitle,
    if (showUrl != null) 'showUrl': showUrl,
    if (cover != null) 'cover': cover,
    if (category != null) 'category': category,
    if (malId != null) 'malId': malId,
    'queue': [for (final e in queue) e.toJson()],
    'index': index,
    'positionMs': positionMs,
    'durationMs': durationMs,
    'pagePos': pagePos,
    'pageTotal': pageTotal,
    'updatedMs': updatedMs,
  };

  /// Defensive decode: a corrupt/foreign/old snapshot is dropped, never
  /// guessed at. Returns null on anything unusable.
  static SessionSnapshot? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final m = Map<String, dynamic>.from(raw);
    if (m['v'] != 1) return null;
    final kind = switch (m['kind']) {
      'player' => SessionKind.player,
      'reader' => SessionKind.reader,
      _ => null,
    };
    final sourceId = m['sourceId'];
    final showId = m['showId'];
    final showTitle = m['showTitle'];
    final rawQueue = m['queue'];
    final index = (m['index'] as num?)?.toInt();
    final updatedMs = (m['updatedMs'] as num?)?.toInt() ?? 0;
    if (kind == null ||
        sourceId is! String ||
        sourceId.isEmpty ||
        showId is! String ||
        showId.isEmpty ||
        showTitle is! String ||
        rawQueue is! List ||
        rawQueue.isEmpty ||
        index == null ||
        index < 0 ||
        index >= rawQueue.length ||
        updatedMs <= 0) {
      return null;
    }
    final queue = <Episode>[];
    for (final entry in rawQueue) {
      if (entry is! Map) return null;
      try {
        queue.add(Episode.fromJson(Map<String, dynamic>.from(entry)));
      } catch (_) {
        return null;
      }
    }
    String? optString(String key) {
      final v = m[key];
      return v is String && v.isNotEmpty ? v : null;
    }

    int optInt(String key) {
      final v = (m[key] as num?)?.toInt() ?? 0;
      return v < 0 ? 0 : v;
    }

    return SessionSnapshot(
      kind: kind,
      sourceId: SourceId(sourceId),
      showId: showId,
      showTitle: showTitle,
      showUrl: optString('showUrl'),
      cover: optString('cover'),
      category: optString('category'),
      malId: (m['malId'] as num?)?.toInt(),
      queue: queue,
      index: index,
      positionMs: optInt('positionMs'),
      durationMs: optInt('durationMs'),
      pagePos: optInt('pagePos'),
      pageTotal: optInt('pageTotal'),
      updatedMs: updatedMs,
    );
  }
}

/// Hive-backed single current-session snapshot, profile-scoped.
/// Incognito never writes and never reads (fail-closed both ways).
class SessionSnapshotStore {
  SessionSnapshotStore({String? Function()? currentProfileId})
    : _currentProfileId = currentProfileId;

  final String? Function()? _currentProfileId;
  ProfileId get _profileId =>
      ProfileId(_currentProfileId?.call() ?? kDefaultProfileId);

  static const String boxName = 'session_snapshot';
  static const String _key = 'current';

  /// Queue window cap: a 2000-episode show must not write a huge blob
  /// every persist tick. Keep a window around the current index; the
  /// index is rebased into the window.
  static const int maxQueue = 300;

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely<Map>(boxName);
    }
  }

  Box<Map> get _box => Hive.box<Map>(boxName);

  /// Writes are serialized in call order: an explicit-exit clear
  /// issued right after an unawaited persist save must win, not race
  /// the Hive put and resurrect a session the user already left.
  Future<void> _tail = Future<void>.value();

  Future<void> _enqueue(Future<void> Function() op) {
    final run = _tail.then((_) => op());
    _tail = run.catchError((_) {});
    return run;
  }
  String get _scopedKey => profileScopedKey(_profileId, _key);

  static SessionSnapshot windowed(SessionSnapshot s) {
    if (s.queue.length <= maxQueue) return s;
    var start = s.index - maxQueue ~/ 2;
    if (start < 0) start = 0;
    if (start + maxQueue > s.queue.length) {
      start = s.queue.length - maxQueue;
    }
    return SessionSnapshot(
      kind: s.kind,
      sourceId: s.sourceId,
      showId: s.showId,
      showTitle: s.showTitle,
      showUrl: s.showUrl,
      cover: s.cover,
      category: s.category,
      malId: s.malId,
      queue: s.queue.sublist(start, start + maxQueue),
      index: s.index - start,
      positionMs: s.positionMs,
      durationMs: s.durationMs,
      pagePos: s.pagePos,
      pageTotal: s.pageTotal,
      updatedMs: s.updatedMs,
    );
  }

  Future<void> save(SessionSnapshot snapshot) {
    if (IncognitoMode.on) return Future<void>.value();
    if (snapshot.queue.isEmpty ||
        snapshot.index < 0 ||
        snapshot.index >= snapshot.queue.length) {
      return Future<void>.value();
    }
    if (snapshot.finished) {
      // Finishing clears only this session, never a newer snapshot
      // another surface saved in the meantime.
      return clearIfMatches(
        kind: snapshot.kind,
        sourceId: snapshot.sourceId,
        showId: snapshot.showId,
      );
    }
    final key = _scopedKey;
    final map = windowed(snapshot).toMap();
    return _enqueue(() => _box.put(key, map));
  }

  /// The restorable snapshot for the current profile, or null when
  /// incognito, absent, corrupt, stale or finished. Stale/corrupt/
  /// finished entries are dropped so they cannot resurface.
  SessionSnapshot? read({int? nowMs}) {
    if (IncognitoMode.on) return null;
    final raw = _box.get(_scopedKey);
    if (raw == null) return null;
    final snapshot = SessionSnapshot.fromMap(raw);
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    if (snapshot == null || !snapshot.isFresh(now) || snapshot.finished) {
      _box.delete(_scopedKey);
      return null;
    }
    return snapshot;
  }

  Future<void> clear() {
    final key = _scopedKey;
    return _enqueue(() => _box.delete(key));
  }

  /// Clear only when the stored snapshot is still this session — an
  /// explicit exit must not wipe a newer session another surface saved.
  Future<void> clearIfMatches({
    required SessionKind kind,
    required SourceId sourceId,
    required String showId,
  }) {
    final key = _scopedKey;
    return _enqueue(() async {
      final snapshot = SessionSnapshot.fromMap(_box.get(key));
      if (snapshot != null &&
          snapshot.kind == kind &&
          snapshot.sourceId == sourceId &&
          snapshot.showId == showId) {
        await _box.delete(key);
      }
    });
  }

  Future<int> purgeProfile(String profileId) async {
    final key = profileScopedKey(ProfileId(profileId), _key);
    var existed = false;
    await _enqueue(() async {
      existed = _box.containsKey(key);
      await _box.delete(key);
    });
    return existed ? 1 : 0;
  }
}
