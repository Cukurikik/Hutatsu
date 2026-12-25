import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/hive_key.dart';
import 'package:hutatsu/core/hive/safe_box.dart';

import '../mode/content_mode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import '../time/clock.dart';

/// A subscribed show — we re-check its source for new episodes or chapters
/// (CloudStream-style). [lastCount] is the count seen at the last check; a
/// higher count on a later check means there's something new → notify.
class Subscription {
  const Subscription({
    required this.sourceId,
    required this.url,
    required this.title,
    this.cover,
    this.coverHeaders,
    this.lastCount = 0,
    this.mode = ContentMode.anime,
    this.updatedAt,
    this.sourceName,
  }) : assert(lastCount >= 0, 'lastCount is a count'),
        assert(updatedAt == null || updatedAt >= 0,
            'updatedAt is ms since epoch');

  final SourceId sourceId;
  final WebUrl url;
  final String title;
  final ImageUrl? cover;
  final Map<String, String>? coverHeaders;
  final int lastCount;

  /// What this show is, so an alert can say "chapter" rather than "episode"
  /// and tapping it opens the reader instead of the player. Defaults to anime
  /// for subscriptions saved before reading modes were covered.
  final ContentMode mode;

  /// When the user subscribed (ms since epoch), so that when this device and the
  /// account disagree about a show — one says unsubscribed, the other still
  /// subscribed — the later action wins. Null on subscriptions saved before this
  /// existed.
  final int? updatedAt;

  /// The source's display name when it was subscribed ("AnimePahe"), so a show
  /// restored onto a phone WITHOUT that source can say which one to install.
  /// Null when it wasn't known.
  final String? sourceName;

  /// Stable key for the box (one entry per source+show).
  String get key => '$sourceId|$url';

  Subscription copyWith({int? lastCount, int? updatedAt, String? sourceName}) =>
      Subscription(
        sourceId: sourceId,
        url: url,
        title: title,
        cover: cover,
        coverHeaders: coverHeaders,
        lastCount: lastCount ?? this.lastCount,
        mode: mode,
        updatedAt: updatedAt ?? this.updatedAt,
        sourceName: sourceName ?? this.sourceName,
      );

  bool get isReading => mode != ContentMode.anime;

  /// "chapter" / "episode", for the alert text.
  String get unit => isReading ? 'Chapter' : 'Episode';

  Map<String, dynamic> toMap() => {
    'sourceId': sourceId,
    'url': url,
    'title': title,
    'cover': cover,
    'coverHeaders': coverHeaders,
    'lastCount': lastCount,
    'mode': mode.name,
    if (updatedAt != null) 'updatedAt': updatedAt,
    if (sourceName != null) 'sourceName': sourceName,
  };

  // A whitespace-only string is as absent as a wrong type: a
  // url of '   ' would pass all()'s isNotEmpty filter as a
  // phantom subscription, and a sourceName of '   ' would block
  // the source-name fallback in notify sync. Real values,
  // padding included, are preserved exactly.
  static String _text(Object? v) =>
      v is String && v.trim().isNotEmpty ? v : '';

  // Only real string headers survive; a null/number value must
  // not become a literal header value sent to the source, and an
  // empty/whitespace-only name or value is an invalid header, not
  // one to hand the image loader. Nothing left means no headers.
  static Map<String, String>? _headers(Object? v) {
    if (v is! Map) return null;
    final headers = {
      for (final e in v.entries)
        if (_text(e.key).isNotEmpty && _text(e.value).isNotEmpty)
          e.key as String: e.value as String,
    };
    return headers.isEmpty ? null : headers;
  }

  static Subscription fromMap(Map m) => Subscription(
    // Identity fields restored with the wrong type fail closed
    // (empty url is filtered out by all()), never garbage strings
    // that would resurrect as a phantom subscription.
    sourceId: SourceId(_text(m['sourceId'])),
    url: WebUrl(_text(m['url'])),
    title: _text(m['title']),
    // A cover restored with the wrong type — or empty /
    // whitespace-only, which the screen would feed to the image
    // loader instead of the fallback icon and sync would push to
    // the account — is no cover, not a throw that kills all()
    // for every other subscription.
    cover: _text(m['cover']).isEmpty
        ? null
        : ImageUrl.fromNullable(_text(m['cover'])),
    coverHeaders: _headers(m['coverHeaders']),
    // A negative or non-finite count/timestamp is corrupt, not
    // a value: it would trip the constructor asserts in debug,
    // throw on toInt (Infinity passes >= 0), or poison the
    // later-action-wins sync comparison in release. A huge
    // finite one is just as corrupt: 1e30 toInt() saturates to
    // int64 max, a count no real episode/chapter total ever
    // exceeds (alerts would die forever) and a timestamp that
    // wins every sync comparison and throws in the ISO
    // conversion. Caps follow this territory's precedents
    // (episode_alert_log number cap, widget ms cap).
    lastCount: m['lastCount'] is num &&
            (m['lastCount'] as num).isFinite &&
            (m['lastCount'] as num) >= 0 &&
            (m['lastCount'] as num) <= 1000000
        ? (m['lastCount'] as num).toInt()
        : 0,
    mode: ContentMode.values.firstWhere(
      (e) => e.name == m['mode'],
      orElse: () => ContentMode.anime,
    ),
    updatedAt: m['updatedAt'] is num &&
            (m['updatedAt'] as num).isFinite &&
            (m['updatedAt'] as num) >= 0 &&
            (m['updatedAt'] as num) <= 4102444800000
        ? (m['updatedAt'] as num).toInt()
        : null,
    sourceName: _text(m['sourceName']).isEmpty
        ? null
        : _text(m['sourceName']),
  );
}

/// Local, device-only store of subscribed shows (Hive). Opened once at startup
/// — also usable from a background isolate after [init].
class SubscriptionStore {
  SubscriptionStore({Clock? clock}) : _clock = clock ?? const SystemClock();

  final Clock _clock;

  static const String boxName = 'subscriptions';

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
  }

  // A foreign-typed or closed subscriptions box must fail closed —
  // reads empty, writes inert zero-write — instead of crashing every
  // subscription surface with HiveError. The foreign box is left
  // untouched and a closed box is never reopened here; init() owns
  // opening.
  Box<dynamic>? get _boxOrNull {
    if (!Hive.isBoxOpen(boxName)) return null;
    try {
      return Hive.box(boxName);
    } on HiveError {
      return null;
    }
  }

  List<Subscription> all() =>
      _boxOrNull?.values
          .whereType<Map>()
          .map(Subscription.fromMap)
          .where((s) => s.url.isNotEmpty)
          .toList() ??
      const [];

  /// The box key. A show url can carry a multi-kilobyte blob, and a key over 255
  /// bytes corrupts the whole box on a release build (see [hiveKey]). Ordinary
  /// keys are unchanged.
  static String _k(SourceId sourceId, WebUrl url) => hiveKey('$sourceId|$url');

  bool contains(SourceId sourceId, WebUrl url) =>
      _boxOrNull?.containsKey(_k(sourceId, url)) ?? false;

  /// A removal is kept as `[sourceId, url, ms]` under `deleted:<key>` (a List, so
  /// [all] ignores it). Without it a show unsubscribed on one device would be
  /// brought back by the account's older copy.
  static String _t(SourceId sourceId, WebUrl url) =>
      hiveKey('deleted:$sourceId|$url');

  /// Subscribes (or re-subscribes): stamps the time and forgets any removal.
  Future<void> add(Subscription sub) async {
    final box = _boxOrNull;
    if (box == null) return;
    await put(sub.copyWith(updatedAt: _clock.now().millisecondsSinceEpoch));
    await box.delete(_t(sub.sourceId, sub.url));
  }

  /// Stores [sub] exactly as given — for restoring from the account or a backup,
  /// where the original time must be kept.
  Future<void> put(Subscription sub) =>
      _boxOrNull?.put(_k(sub.sourceId, sub.url), sub.toMap()) ??
      Future<void>.value();

  Future<void> remove(SourceId sourceId, WebUrl url) async {
    final box = _boxOrNull;
    if (box == null) return;
    await box.delete(_k(sourceId, url));
    await box.put(_t(sourceId, url), [
      sourceId,
      url,
      _clock.now().millisecondsSinceEpoch,
    ]);
  }

  /// A removal made elsewhere at [at]: drops the show and remembers when.
  Future<void> applyRemovedAt(SourceId sourceId, WebUrl url, int at) async {
    final box = _boxOrNull;
    if (box == null) return;
    await box.delete(_k(sourceId, url));
    await box.put(_t(sourceId, url), [sourceId, url, at]);
  }

  /// Forgets a removal (the show was subscribed again, later, elsewhere).
  Future<void> clearRemoval(SourceId sourceId, WebUrl url) =>
      _boxOrNull?.delete(_t(sourceId, url)) ?? Future<void>.value();

  /// When [sourceId]/[url] was removed here, or null.
  int? removedAt(SourceId sourceId, WebUrl url) {
    final raw = _boxOrNull?.get(_t(sourceId, url));
    // A negative/non-finite/huge-finite removal time is
    // corrupt: read as absent, never a throw or a poisoned
    // sync comparison.
    return raw is List &&
            raw.length >= 3 &&
            raw[2] is num &&
            (raw[2] as num).isFinite &&
            (raw[2] as num) >= 0 &&
            (raw[2] as num) <= 4102444800000
        ? (raw[2] as num).toInt()
        : null;
  }

  /// Every removal, for syncing.
  List<({SourceId sourceId, WebUrl url, int at})> removals() => [
    for (final raw in _boxOrNull?.values ?? const [])
      // A whitespace-only identity is a phantom removal: sync
      // would push it to the account for other devices to apply.
      if (raw is List &&
          raw.length >= 3 &&
          raw[0] is String &&
          (raw[0] as String).trim().isNotEmpty &&
          raw[1] is String &&
          (raw[1] as String).trim().isNotEmpty)
        (
          sourceId: SourceId(raw[0] as String),
          url: WebUrl(raw[1] as String),
          at: raw[2] is num &&
                  (raw[2] as num).isFinite &&
                  (raw[2] as num) >= 0 &&
                  (raw[2] as num) <= 4102444800000
              ? (raw[2] as num).toInt()
              : 0,
        ),
  ];

  /// Wipes subscriptions and removals. Used when the signed-in account changes,
  /// so one account's shows never reach another.
  Future<void> clearLocal() =>
      _boxOrNull?.clear() ?? Future<void>.value();

  /// Persist a fresh episode count after a check.
  Future<void> setCount(SourceId sourceId, WebUrl url, int count) async {
    final box = _boxOrNull;
    if (box == null) return;
    final raw = box.get(_k(sourceId, url));
    if (raw is Map) {
      await box.put(
        _k(sourceId, url),
        Subscription.fromMap(raw).copyWith(lastCount: count).toMap(),
      );
    }
  }
}
