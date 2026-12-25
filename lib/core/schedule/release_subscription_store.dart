import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/hive_key.dart';
import 'package:hutatsu/core/hive/safe_box.dart';

/// One per-title release-notification opt-in, stored locally per
/// account+profile. Deliberately carries NO title text: the store only
/// needs the identity, the instant, and whether the title is adult (so a
/// notification can be redacted), and a sensitive title therefore cannot
/// leak from storage, logs, or a backup of this box.
class ReleaseSubscription {
  const ReleaseSubscription({
    required this.owner,
    required this.profileId,
    required this.sourceId,
    required this.url,
    required this.episode,
    required this.airsAtUtc,
    required this.source,
    required this.isAdult,
    required this.createdAtMs,
  });

  final String owner;
  final String profileId;
  final String sourceId;
  final String url;
  final int episode;
  final DateTime airsAtUtc;
  final String source;
  final bool isAdult;
  final int createdAtMs;

  Map<String, dynamic> toMap() => {
    'owner': owner,
    'profileId': profileId,
    'sourceId': sourceId,
    'url': url,
    'episode': episode,
    'airsAtMs': airsAtUtc.millisecondsSinceEpoch,
    'source': source,
    'isAdult': isAdult,
    'createdAtMs': createdAtMs,
  };

  /// Null on anything malformed — a corrupt row is dropped from reads,
  /// never half-trusted into a notification.
  static ReleaseSubscription? fromMap(Object? raw) {
    if (raw is! Map) return null;
    String str(String k) => raw[k] is String ? raw[k] as String : '';
    final episode = raw['episode'];
    final airsAtMs = raw['airsAtMs'];
    final createdAtMs = raw['createdAtMs'];
    if (str('owner').isEmpty ||
        str('profileId').isEmpty ||
        str('sourceId').isEmpty ||
        str('url').isEmpty ||
        str('source').isEmpty ||
        episode is! int ||
        episode < 1 ||
        airsAtMs is! int ||
        createdAtMs is! int) {
      return null;
    }
    return ReleaseSubscription(
      owner: str('owner'),
      profileId: str('profileId'),
      sourceId: str('sourceId'),
      url: str('url'),
      episode: episode,
      airsAtUtc: DateTime.fromMillisecondsSinceEpoch(airsAtMs, isUtc: true),
      source: str('source'),
      // Anything but an explicit false is treated as adult: redaction is
      // the safe direction for a row we cannot fully trust.
      isAdult: raw['isAdult'] != false,
      createdAtMs: createdAtMs,
    );
  }
}

/// Hive-backed store. Keys are owner+profile+source+url (hashed by
/// [hiveKey] when oversized), so one account's or profile's opt-ins are
/// never visible to another, and a guest identity never matches a
/// signed-in one.
class ReleaseSubscriptionStore {
  static const String boxName = 'release_subscriptions';

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely<dynamic>(boxName);
  }

  /// Adapter fail-closed: box yang terbuka dengan tipe asing atau
  /// tertutup tidak boleh throw; baca jatuh ke null/kosong, tulis
  /// zero-write. Whitelist dynamic/Object?/Object saja, tanpa
  /// menyentuh box asing dan tanpa membuka box dari sini.
  Object? _getOrNull(String key) {
    if (!Hive.isBoxOpen(boxName)) return null;
    for (final open in <Object? Function(String) Function()>[
      () => Hive.box<dynamic>(boxName).get,
      () => Hive.box<Object?>(boxName).get,
      () => Hive.box<Object>(boxName).get,
    ]) {
      try {
        return open()(key);
      } catch (_) {}
    }
    return null;
  }

  List<Object?> _valuesOrEmpty() {
    if (!Hive.isBoxOpen(boxName)) return const [];
    for (final open in <List<Object?> Function() Function()>[
      () => () => Hive.box<dynamic>(boxName).values.toList(),
      () => () => Hive.box<Object?>(boxName).values.toList(),
      () => () => Hive.box<Object>(boxName).values.toList(),
    ]) {
      try {
        return open()();
      } catch (_) {}
    }
    return const [];
  }

  Future<bool> _putOrFalse(String key, Object value) async {
    if (!Hive.isBoxOpen(boxName)) {
      // Closed reopens on write and persists (pin201); foreign
      // stays inert via whitelistedBoxOrOpen returning null.
      final box = await whitelistedBoxOrOpen(boxName);
      if (box == null) return false;
      await box.put(key, value);
      return true;
    }
    for (final open in <Future<void> Function(String, Object) Function()>[
      () => Hive.box<dynamic>(boxName).put,
      () => Hive.box<Object?>(boxName).put,
      () => Hive.box<Object>(boxName).put,
    ]) {
      try {
        await open()(key, value);
        return true;
      } catch (_) {}
    }
    return false;
  }

  Future<bool> _deleteOrFalse(String key) async {
    if (!Hive.isBoxOpen(boxName)) return false;
    for (final open in <Future<void> Function(String) Function()>[
      () => Hive.box<dynamic>(boxName).delete,
      () => Hive.box<Object?>(boxName).delete,
      () => Hive.box<Object>(boxName).delete,
    ]) {
      try {
        await open()(key);
        return true;
      } catch (_) {}
    }
    return false;
  }

  static String _key(
    String owner,
    String profileId,
    String sourceId,
    String url,
  ) => hiveKey('$owner|$profileId|$sourceId|$url');

  ReleaseSubscription? get(
    String owner,
    String profileId,
    String sourceId,
    String url,
  ) => ReleaseSubscription.fromMap(
    _getOrNull(_key(owner, profileId, sourceId, url)),
  );

  bool contains(String owner, String profileId, String sourceId, String url) =>
      get(owner, profileId, sourceId, url) != null;

  Future<void> put(ReleaseSubscription sub) async {
    if (!Hive.isBoxOpen(boxName)) await init();
    await _putOrFalse(
      _key(sub.owner, sub.profileId, sub.sourceId, sub.url),
      sub.toMap(),
    );
  }

  Future<void> remove(
    String owner,
    String profileId,
    String sourceId,
    String url,
  ) async {
    await _deleteOrFalse(_key(owner, profileId, sourceId, url));
  }

  /// Every opt-in belonging to exactly this account+profile.
  List<ReleaseSubscription> allFor(String owner, String profileId) => [
    for (final raw in _valuesOrEmpty())
      if (ReleaseSubscription.fromMap(raw) case final sub?
          when sub.owner == owner && sub.profileId == profileId)
        sub,
  ];
}

extension ReleaseSubscriptionPurge on ReleaseSubscriptionStore {
  /// Removes every opt-in of one account+profile (profile deletion) and
  /// returns the removed rows so the caller can cancel their scheduled
  /// alerts. Other accounts/profiles are untouched.
  Future<List<ReleaseSubscription>> forgetProfile(
    String owner,
    String profileId,
  ) async {
    final rows = allFor(owner, profileId);
    for (final row in rows) {
      await remove(row.owner, row.profileId, row.sourceId, row.url);
    }
    return rows;
  }
}
