import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/hive_key.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/sync/detail_handoff.dart';
import 'package:hutatsu/core/types/id_url_types.dart';


/// Local Detail state restoration: the tab, season, sub/dub
/// category, selected episode/chapter and outer scroll fraction
/// a viewer left a title on, restored when the same title is
/// reopened after process death, rotation-driven recreation or
/// plain navigation away and back.
///
/// This is the on-device sibling of the cross-device
/// [DetailHandoff]: same position fields, same fail-closed gate
/// (incognito / guest / unloaded identity save and restore
/// nothing; age gate deleted by owner order), but stored
/// locally per profile + title and
/// never synced. Restoration only seeds the existing `initial*`
/// entry points of the Detail page — it never starts playback,
/// never opens a reader and never resolves sources, so a
/// restored page is a page at rest, exactly like a fresh open
/// that happens to start where the viewer left off.
///
/// Explicit entry intent always wins: a caller that passes a
/// non-default tab/season/category/episode/scroll (deep link,
/// handoff offer, "open episodes") gets exactly what it asked
/// for and the snapshot is not consulted for that field group.
const Duration kDetailRestorationMaxAge = Duration(days: 30);
const Duration kDetailRestorationClockSkew = Duration(minutes: 5);

/// Cap on remembered titles per box. Oldest snapshots are
/// pruned on write so the box cannot grow without bound.
const int kDetailRestorationMaxEntries = 200;

class DetailRestorationSnapshot {
  const DetailRestorationSnapshot({
    required this.tab,
    required this.season,
    required this.category,
    required this.episodeId,
    required this.scrollFraction,
    required this.isAdult,
    required this.updatedAtMs,
  });

  /// Detail tab 0..2 (Overview / Episodes|Chapters / Comments).
  final int tab;
  final int season;

  /// 'sub' | 'dub'.
  final String category;

  /// Selected episode/chapter identity, highlight only.
  final String? episodeId;
  final double scrollFraction;
  final bool isAdult;
  final int updatedAtMs;

  Map<String, dynamic> toMap() => {
    'v': 1,
    'tab': tab,
    'season': season,
    'category': category,
    if (episodeId != null) 'episode_id': episodeId,
    'scroll_fraction': scrollFraction,
    'is_adult': isAdult,
    'updated_at_ms': updatedAtMs,
  };

  /// Strict parse, mirroring [DetailHandoff.fromPayload]:
  /// anything malformed is not a snapshot at all (null), never
  /// a partially trusted one. Numeric fields clamp into their
  /// valid ranges; a missing/garbled adult flag reads as adult
  /// so the gate stays fail-closed.
  static DetailRestorationSnapshot? fromMap(Object? raw) {
    if (raw is! Map) return null;
    if (raw['v'] != 1) return null;
    final updatedAtMs = raw['updated_at_ms'];
    if (updatedAtMs is! num || updatedAtMs <= 0) return null;
    final episodeRaw = raw['episode_id'];
    if (episodeRaw != null &&
        (episodeRaw is! String ||
            episodeRaw.isEmpty ||
            episodeRaw.length > 512)) {
      return null;
    }
    final seasonRaw = raw['season'];
    final tabRaw = raw['tab'];
    final scrollRaw = raw['scroll_fraction'];
    return DetailRestorationSnapshot(
      tab: tabRaw is num ? tabRaw.toInt().clamp(0, 2) : 0,
      season: seasonRaw is num ? seasonRaw.toInt().clamp(1, 999) : 1,
      category: raw['category'] == 'dub' ? 'dub' : 'sub',
      episodeId: episodeRaw as String?,
      scrollFraction: scrollRaw is num && scrollRaw.isFinite
          ? scrollRaw.toDouble().clamp(0.0, 1.0)
          : 0,
      isAdult: raw['is_adult'] != false,
      updatedAtMs: updatedAtMs.toInt(),
    );
  }

  bool isFreshAt(int nowMs) {
    final age = nowMs - updatedAtMs;
    return age >= -kDetailRestorationClockSkew.inMilliseconds &&
        age <= kDetailRestorationMaxAge.inMilliseconds;
  }
}

/// Effective Detail entry position after explicit intent and a
/// (possibly absent or gated-out) snapshot are resolved.
class DetailInitialPosition {
  const DetailInitialPosition({
    required this.tab,
    required this.season,
    required this.category,
    required this.episodeId,
    required this.scrollFraction,
    required this.restored,
  });

  final int tab;
  final int season;
  final String? category;
  final String? episodeId;
  final double scrollFraction;

  /// True when [snapshot] supplied the position.
  final bool restored;
}

/// Pure resolution rule, kept widget-free so the precedence and
/// the gate are unit-testable without pumping the Detail page.
///
/// Any explicit non-default field means the caller expressed
/// intent for this open (deep link / handoff / shortcut), so
/// the snapshot is ignored wholesale rather than merged
/// field-by-field into a position nobody asked for.
DetailInitialPosition resolveDetailInitialPosition({
  required int explicitTab,
  required int explicitSeason,
  required String? explicitCategory,
  required String? explicitEpisodeId,
  required double explicitScrollFraction,
  required DetailRestorationSnapshot? snapshot,
  required DetailHandoffGate gate,
  required int nowMs,
}) {
  final explicit = DetailInitialPosition(
    tab: explicitTab.clamp(0, 2),
    season: explicitSeason < 1 ? 1 : explicitSeason,
    category: explicitCategory,
    episodeId: explicitEpisodeId,
    scrollFraction: explicitScrollFraction.clamp(0.0, 1.0),
    restored: false,
  );
  final hasExplicitIntent =
      explicitTab != 0 ||
      explicitSeason != 1 ||
      explicitCategory != null ||
      explicitEpisodeId != null ||
      explicitScrollFraction > 0;
  if (hasExplicitIntent || snapshot == null) return explicit;
  if (gate.closed) return explicit;
  if (snapshot.isAdult && !gate.identityLoaded) {
    return explicit;
  }
  if (!snapshot.isFreshAt(nowMs)) return explicit;
  return DetailInitialPosition(
    tab: snapshot.tab,
    season: snapshot.season,
    category: snapshot.category,
    episodeId: snapshot.episodeId,
    scrollFraction: snapshot.scrollFraction,
    restored: true,
  );
}

/// Hive-backed snapshot store, one entry per profile + title.
/// Every operation is fail-closed: an unopened box (tests,
/// early boot) or a storage error reads as "no snapshot" and
/// writes as a no-op, never as a crash on the browsing path.
class DetailRestorationStore {
  static const String boxName = 'detail_restoration';

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely<Map>(boxName);
    }
  }

  // Siklus242: box bisa terbuka Map/dynamic/Object?/Object oleh
  // jalur lain; Hive.box<Map> polos throw dan catch-all di bawah
  // membuat snapshot tak terbaca + write/clear hilang senyap.
  // Whitelist tipe yang benar-benar terbuka; asing/tertutup =
  // null inert zero-write, box asing utuh tanpa reopen.
  _DetailBox? get _boxOrNull {
    if (!Hive.isBoxOpen(boxName)) return null;
    for (final open in <_DetailBox Function()>[
      () => _DetailBox.of(Hive.box<Map>(boxName)),
      () => _DetailBox.of(Hive.box<dynamic>(boxName)),
      () => _DetailBox.of(Hive.box<Object?>(boxName)),
      () => _DetailBox.of(Hive.box<Object>(boxName)),
    ]) {
      try {
        return open();
      } on HiveError {
        continue;
      }
    }
    return null;
  }

  String _key(String? profileId, SourceId sourceId, WebUrl url) =>
      hiveKey('${profileId ?? ''}::$sourceId::$url');

  DetailRestorationSnapshot? read(
    String? profileId,
    SourceId sourceId,
    WebUrl url,
  ) {
    try {
      final raw = _boxOrNull?.get(_key(profileId, sourceId, url));
      return raw == null
          ? null
          : DetailRestorationSnapshot.fromMap(
              Map<String, dynamic>.from(raw),
            );
    } catch (_) {
      return null;
    }
  }

  Future<void> write(
    String? profileId,
    SourceId sourceId,
    WebUrl url,
    DetailRestorationSnapshot snapshot,
  ) async {
    try {
      final box = _boxOrNull;
      if (box == null) return;
      await box.put(_key(profileId, sourceId, url), snapshot.toMap());
      await _prune(box, snapshot.updatedAtMs);
    } catch (_) {
      // Best effort: losing a restore point must never break
      // browsing or dispose.
    }
  }

  Future<void> clear(String? profileId, SourceId sourceId, WebUrl url) async {
    try {
      await _boxOrNull?.delete(_key(profileId, sourceId, url));
    } catch (_) {
      // Best-effort delete: a stale restoration entry expires via
      // _prune and is re-gated before it can restore anything.
    }
  }

  /// Drops expired entries, then oldest-first until the cap
  /// holds. Bounded by the cap itself: the scan only runs the
  /// sort when the box is already over it.
  Future<void> _prune(_DetailBox box, int nowMs) async {
    if (box.length <= kDetailRestorationMaxEntries) return;
    final stamped = <(Object, int)>[];
    for (final key in box.keys) {
      final raw = box.get(key);
      final at = raw is Map ? raw['updated_at_ms'] : null;
      stamped.add((key, at is num ? at.toInt() : 0));
    }
    stamped.sort((a, b) => a.$2.compareTo(b.$2));
    var excess = box.length - kDetailRestorationMaxEntries;
    for (final (key, at) in stamped) {
      if (excess <= 0) break;
      final expired =
          at <= 0 || nowMs - at > kDetailRestorationMaxAge.inMilliseconds;
      if (expired || excess > 0) {
        await box.delete(key);
        excess--;
      }
    }
  }
}


/// Fail-closed adapter over an already-open Hive box whose
/// Map/dynamic/Object?/Object shape is whitelisted by the
/// caller (siklus242, cermin _MyListBox).
class _DetailBox {
  _DetailBox(this._raw);
  final Box _raw;
  static _DetailBox of<E>(Box<E> box) => _DetailBox(box);
  dynamic Function(dynamic) get _get => _raw.get;
  Future<void> Function(dynamic, Map) get _put =>
      (k, v) => _raw.put(k, v);
  Future<void> Function(dynamic) get _delete => _raw.delete;
  Iterable<dynamic> Function() get _keys => () => _raw.keys;
  int Function() get _length => () => _raw.length;


  Map? get(dynamic key) {
    final v = _get(key);
    return v is Map ? v : null;
  }

  Future<void> put(dynamic key, Map value) => _put(key, value);
  Future<void> delete(dynamic key) => _delete(key);
  Iterable<dynamic> get keys => _keys();
  int get length => _length();
}
