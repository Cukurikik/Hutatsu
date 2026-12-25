import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:hive/hive.dart';

import '../../../core/cache/profile_cache_purge.dart';
import '../../../core/hive/safe_box.dart';
import '../../../core/models/home_section.dart';
import '../../../core/models/media_item.dart';
import 'package:hutatsu/core/types/id_url_types.dart';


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

  // Siklus221: box home_cache bisa terbuka dynamic/Object?/Object
  // jalur lain atau tipe asing; Hive.box polos throw pada keduanya
  // (purgeAll tak tertangkap, read/write senyap gagal). Whitelist
  // tiga tipe sah saja; asing/tertutup inert zero-write, box asing
  // utuh tanpa reopen, gate scope/incognito/profil tidak berubah.
  static _HomeCacheBox? get _box {
    if (!Hive.isBoxOpen(boxName)) return null;
    for (final open in <_HomeCacheBox Function()>[
      () => _HomeCacheBox.of(Hive.box<dynamic>(boxName)),
      () => _HomeCacheBox.of(Hive.box<Object?>(boxName)),
      () => _HomeCacheBox.of(Hive.box<Object>(boxName)),
      () => _HomeCacheBox.of(Hive.box<Map>(boxName)),
    ]) {
      try {
        return open();
      } on HiveError {
        continue;
      }
    }
    return null;
  }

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
    if (!Hive.isBoxOpen(boxName)) return;
    final box = _box;
    if (box == null) {
      throw StateError('home_cache box has a foreign value type');
    }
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

/// Adapter sempit box home_cache tipe sah (siklus221).
class _HomeCacheBox {
  const _HomeCacheBox(this._keys, this._get, this._put, this._delete,
      this._clear);
  factory _HomeCacheBox.of(Box<dynamic> box) => _HomeCacheBox(
        () => box.keys,
        (k) => box.get(k),
        (k, v) => box.put(k, v),
        (k) => box.delete(k),
        () => box.clear(),
      );
  final Iterable<dynamic> Function() _keys;
  final Object? Function(String) _get;
  final Future<void> Function(String, Object) _put;
  final Future<void> Function(String) _delete;
  final Future<void> Function() _clear;
  Iterable<dynamic> get keys => _keys();
  Object? get(String key) => _get(key);
  Future<void> put(String key, Object value) => _put(key, value);
  Future<void> delete(String key) => _delete(key);
  Future<void> clear() => _clear();
}
