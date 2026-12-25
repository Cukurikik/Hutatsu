import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import '../time/clock.dart';

/// Persists solved Cloudflare clearances (the cf_clearance cookie + the exact
/// User-Agent that solved it) per host, so a JS source that was cleared once
/// stays cleared across app restarts — instead of popping the "Verifying…"
/// WebView solver every fresh session. This mirrors what the CloudStream `.cs3`
/// path already gets for free via Android's persistent CookieManager; the JS
/// providers use the Dart Dio client, which has no such jar, so we keep our own.
///
/// A restored clearance is only an *optimistic* reuse: cf_clearance can expire
/// before [maxAge], so if a request with a restored cookie still gets challenged
/// the caller drops it ([forget]) and re-solves. So [maxAge] is just an upper
/// bound on how stale a cookie we'll bother trying — not a correctness boundary.
///
/// Tiny Hive box, same pattern as [SourceHealthStore] / [SearchSourcePrefs].
class CfClearanceStore {
  CfClearanceStore({Clock? clock}) : _clock = clock ?? const SystemClock();

  final Clock _clock;

  static const String boxName = 'cf_clearance';

  /// Don't reuse a persisted clearance older than this — re-solve instead. CF's
  /// cf_clearance commonly lasts hours; a still-valid one is reused silently, an
  /// expired one is dropped on its first challenge (one verify, then quiet).
  static const Duration maxAge = Duration(hours: 12);

  /// Opens the box. Call once during app bootstrap before the provider runtime
  /// issues any `browser: true` fetch.
  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely(boxName);
    }
  }

  // Siklus222: box cf_clearance bisa terbuka dynamic/Object?/Object
  // jalur lain atau tipe asing; Hive.box polos throw pada keduanya
  // (restore/remember/forget tak tertangkap). Whitelist tiga tipe
  // sah saja; asing/tertutup inert zero-write, box asing utuh
  // tanpa reopen, gate maxAge/prune tidak berubah.
  _CfBox? get _box {
    if (!Hive.isBoxOpen(boxName)) return null;
    for (final open in <_CfBox Function()>[
      () => _CfBox.of(Hive.box<dynamic>(boxName)),
      () => _CfBox.of(Hive.box<Object?>(boxName)),
      () => _CfBox.of(Hive.box<Object>(boxName)),
    ]) {
      try {
        return open();
      } on HiveError {
        continue;
      }
    }
    return null;
  }

  /// Non-expired clearances as host → (cookie, ua). Prunes stale entries as it
  /// reads. Best-effort: returns empty if the box isn't open.
  Map<String, ({String cookie, String? ua})> restore() {
    final box = _box;
    if (box == null) return const {};
    final out = <String, ({String cookie, String? ua})>{};
    final now = _clock.now().millisecondsSinceEpoch;
    for (final key in box.keys.toList()) {
      final raw = box.get(key);
      if (raw is! Map) {
        box.delete(key);
        continue;
      }
      final m = Map<String, dynamic>.from(raw);
      final cookie = m['cookie'] as String?;
      final ts = (m['ts'] as num?)?.toInt();
      if (cookie == null || cookie.isEmpty || ts == null) {
        box.delete(key);
        continue;
      }
      if (now - ts > maxAge.inMilliseconds) {
        box.delete(key); // too old to trust — re-solve next time it's needed
        continue;
      }
      out[key.toString()] = (cookie: cookie, ua: m['ua'] as String?);
    }
    return out;
  }

  /// Persist a freshly-solved clearance for [host].
  void remember(HostName host, String cookie, String? ua) {
    _box?.put(host, {
      'cookie': cookie,
      if (ua != null && ua.isNotEmpty) 'ua': ua,
      'ts': _clock.now().millisecondsSinceEpoch,
    });
  }

  /// Drop a clearance that turned out to be stale (got challenged on reuse).
  void forget(HostName host) => _box?.delete(host);
}

class _CfBox {
  const _CfBox(this._keys, this._get, this._put, this._delete);
  factory _CfBox.of(Box<dynamic> box) => _CfBox(
        () => box.keys,
        (k) => box.get(k),
        (k, v) => box.put(k, v),
        (k) => box.delete(k),
      );
  final Iterable<dynamic> Function() _keys;
  final Object? Function(Object) _get;
  final Future<void> Function(Object, Object) _put;
  final Future<void> Function(Object) _delete;
  Iterable<dynamic> get keys => _keys();
  Object? get(Object key) => _get(key);
  Future<void> put(Object key, Object value) => _put(key, value);
  Future<void> delete(Object key) => _delete(key);
}
