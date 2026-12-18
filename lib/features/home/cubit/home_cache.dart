import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:hive/hive.dart';

import '../../../core/cache/profile_cache_purge.dart';
import '../../../core/hive/safe_box.dart';
import '../../../core/models/home_section.dart';
import '../../../core/models/media_item.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Last good Home rows, persisted per source so launch shows real content
/// instantly and refreshes silently underneath.
///
/// The provider hands all rows over in one call, so per-row lazy loading is
/// impossible — this is the equivalent win: yesterday's rows paint on the
/// first frame, today's replace them when they arrive. Same rows, same order,
/// same screen; only the wait is gone.
///
/// Never worse than no cache: a miss/expired/corrupt entry simply shows the
/// normal loading state, and fresh rows overwrite the cache on every
/// successful load.
///
/// Entries are partitioned by profile scope (owner + data profile
/// + Kids flag, supplied by the injector): rows remembered under
/// one profile are never read under another, an unloaded
/// identity reads and writes nothing, and incognito neither
/// reads nor writes. Legacy unscoped entries are never read and
/// are removed by [purgeAll]. While a profile-cache purge is
/// pending or has failed, reads and writes are blocked too, so
/// a load racing the purge cannot paint the previous profile.
class HomeCache {
  static String? Function()? _scopeProvider;

  /// Injector seam: returns the current profile scope, or null
  /// when identity is unloaded or incognito is on (fail-closed).
  static void setScopeProvider(String? Function()? provider) {
    _scopeProvider = provider;
  }

  static String? get _scope {
    if (!ProfileCachePurge.shared.gate.readsAllowed) return null;
    try {
      final scope = _scopeProvider?.call();
      return (scope == null || scope.isEmpty) ? null : scope;
    } catch (_) {
      return null;
    }
  }

  static String _scopeHash(String scope) =>
      sha256.convert(utf8.encode(scope)).toString();
  static const String boxName = 'home_cache';

  /// Rows per section are capped — covers/posters reload from the image cache
  /// anyway; the JSON is just titles and urls.
  static const int maxItemsPerSection = 30;

  /// A cached home older than this is still shown (beats a spinner) but a
  /// fresh load always overwrites it on success.
  static const Duration maxAge = Duration(days: 7);

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely(boxName);
    }
  }

  static String _key(String scope, SourceId sourceId, String kind) =>
      'v2|${_scopeHash(scope)}|$sourceId|$kind';

  static Box? get _box => Hive.isBoxOpen(boxName) ? Hive.box(boxName) : null;

  /// Drops all Home snapshots for [sourceId] after its catalogue visibility
  /// policy changes, across every profile scope and legacy keys.
  /// Other providers' warm caches stay intact.
  static Future<void> clearSource(SourceId sourceId) async {
    try {
      final box = _box;
      if (box == null) return;
      for (final key in box.keys.toList()) {
        if (key is! String) continue;
        final legacy = key.startsWith('$sourceId|');
        final parts = key.split('|');
        final scoped =
            parts.length > 3 && parts[0] == 'v2' && parts[2] == sourceId.value;
        if (legacy || scoped) await box.delete(key);
      }
    } catch (_) {
      // Cache invalidation must never break a setting change or Home load.
    }
  }

  /// Profile-transition purge: removes every remembered home,
  /// all scopes and legacy. Unlike [clearSource] this throws on
  /// failure so the purge coordinator never claims clean when
  /// the previous profile's rows may still be on disk. A box
  /// that was never opened holds nothing readable in this
  /// process (the injector opens it before any Home load).
  static Future<void> purgeAll() async {
    final box = _box;
    if (box == null) return;
    await box.clear();
  }

  /// The last good sections for [sourceId]+[kind], or null when there is
  /// nothing usable cached. Never throws.
  static List<HomeSection>? read(SourceId sourceId, String kind) {
    try {
      final scope = _scope;
      if (scope == null) return null;
      final box = _box;
      if (box == null) return null;
      final raw = box.get(_key(scope, sourceId, kind));
      if (raw is! Map) return null;
      final m = Map<String, dynamic>.from(raw);
      // Defence in depth: the key already partitions by scope,
      // but an entry whose stored scope disagrees (corrupt or
      // hand-moved) is never served to this profile.
      if (m['scopeHash'] != _scopeHash(scope)) return null;
      final savedAt = (m['savedAtMs'] as num?)?.toInt();
      if (savedAt == null ||
          DateTime.now().millisecondsSinceEpoch - savedAt >
              maxAge.inMilliseconds) {
        return null;
      }
      final sections = m['sections'];
      if (sections is! List || sections.isEmpty) return null;
      final out = <HomeSection>[];
      for (final s in sections) {
        if (s is! Map) continue;
        final sm = Map<String, dynamic>.from(s);
        final items = sm['items'];
        if (items is! List) continue;
        final decoded = <MediaItem>[];
        for (final j in items) {
          if (j is! Map) continue;
          try {
            decoded.add(MediaItem.fromJson(Map<String, dynamic>.from(j)));
          } catch (_) {
            // One unreadable row item must not drop the whole home.
          }
        }
        if (decoded.isEmpty) continue;
        BrowseMore? more;
        final rawMore = sm['more'];
        if (rawMore is Map) {
          final sourceId = rawMore['sourceId']?.toString();
          final kind = rawMore['kind']?.toString();
          if (sourceId != null &&
              sourceId.isNotEmpty &&
              kind != null &&
              kind.isNotEmpty) {
            more = BrowseMore(
              sourceId: SourceId(sourceId),
              kind: kind,
              categoryId: CategoryId.fromNullable(rawMore['categoryId']?.toString()),
            );
          }
        }
        out.add(
          HomeSection(
            title: '${sm['title'] ?? ''}',
            items: decoded,
            more: more,
            lazyFallback: sm['lazyFallback'] == true,
          ),
        );
      }
      return out.isEmpty ? null : out;
    } catch (_) {
      return null;
    }
  }

  /// Remembers a successful load. Best-effort: never throws, never blocks.
  static Future<void> write(
    SourceId sourceId,
    String kind,
    List<HomeSection> sections,
  ) async {
    try {
      final scope = _scope;
      if (scope == null) return;
      final box = _box;
      if (box == null || sections.isEmpty) return;
      await box.put(_key(scope, sourceId, kind), {
        'scopeHash': _scopeHash(scope),
        'savedAtMs': DateTime.now().millisecondsSinceEpoch,
        'sections': [
          for (final s in sections)
            {
              'title': s.title,
              'items': [
                for (final i in s.items.take(maxItemsPerSection)) i.toJson(),
              ],
              'lazyFallback': s.lazyFallback,
              if (s.more != null)
                'more': {
                  'sourceId': s.more!.sourceId,
                  'kind': s.more!.kind,
                  'categoryId': s.more!.categoryId,
                },
            },
        ],
      });
    } catch (_) {
      // Cache must never break a load.
    }
  }
}
