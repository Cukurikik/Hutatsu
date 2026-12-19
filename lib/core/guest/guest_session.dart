/// Guest (anonymous) mode foundation (D1).
///
/// The device guest bucket (`__device_guest__`, see profile_scope.dart)
/// already isolates signed-out data from an account's legacy bucket, but
/// nothing fixed the rules around it: what a guest may do, how guest data
/// moves into a real account on upgrade, and when an abandoned guest
/// bucket is an orphan that may be cleaned up. This file fixes those
/// rules as pure policy. It grants nothing by itself: no UI, auth or
/// storage round may activate guest entry until the owner's decision
/// gate, and any such round must inherit these rules fail-closed:
///
/// * A guest is local-only. Cloud sync, backup, social and account
///   surfaces are denied by construction, never by a toggle.
/// * Upgrade never overwrites account data. A colliding key keeps the
///   account value; the guest copy is reported, not merged silently.
/// * Cleanup never deletes on doubt. A session with malformed or
///   future timestamps is kept, and only upgraded, discarded or
///   long-idle sessions are planned for purge.
library;

import '../profiles/profile_scope.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// What a guest session may do. Anything not listed here does not exist
/// for a guest; account-only surfaces have no capability to grant.
enum GuestCapability {
  browseCatalog,
  playMedia,
  readMedia,
  localLibrary,
  localHistory,
  localDownloads,
}

/// Account surfaces a guest must never reach. Kept as an explicit deny
/// list so a wiring round has to argue with this file, not a default.
enum GuestDeniedSurface {
  cloudSync,
  cloudBackup,
  social,
  accountSettings,
  personalApiToken,
  sharedCollections,
}

enum GuestSessionState { active, upgraded, discarded }

enum GuestDenial {
  ok,
  unknownSession,
  notActive,
  alreadyUpgradedToOther,
  blankOwner,
  duplicateActive,
  malformedId,
}

class GuestSession {
  const GuestSession({
    required this.id,
    required this.createdAt,
    required this.lastActiveAt,
    this.state = GuestSessionState.active,
    this.upgradedToOwnerId,
    this.upgradedAt,
    this.discardedAt,
  });

  final String id;
  final DateTime createdAt;
  final DateTime lastActiveAt;
  final GuestSessionState state;
  final String? upgradedToOwnerId;
  final DateTime? upgradedAt;
  final DateTime? discardedAt;

  /// The one bucket every guest session on this device writes to.
  ProfileId get bucketId => kGuestProfileId;

  bool get isActive => state == GuestSessionState.active;

  GuestSession copyWith({
    DateTime? lastActiveAt,
    GuestSessionState? state,
    String? upgradedToOwnerId,
    DateTime? upgradedAt,
    DateTime? discardedAt,
  }) {
    return GuestSession(
      id: id,
      createdAt: createdAt,
      lastActiveAt: lastActiveAt ?? this.lastActiveAt,
      state: state ?? this.state,
      upgradedToOwnerId: upgradedToOwnerId ?? this.upgradedToOwnerId,
      upgradedAt: upgradedAt ?? this.upgradedAt,
      discardedAt: discardedAt ?? this.discardedAt,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'lastActiveAt': lastActiveAt.toUtc().toIso8601String(),
    'state': state.name,
    'upgradedToOwnerId': upgradedToOwnerId,
    'upgradedAt': upgradedAt?.toUtc().toIso8601String(),
    'discardedAt': discardedAt?.toUtc().toIso8601String(),
  };

  /// Strict parse: anything malformed is null, never a guessed session.
  static GuestSession? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final created = DateTime.tryParse('${raw['createdAt']}');
    final active = DateTime.tryParse('${raw['lastActiveAt']}');
    final state = GuestSessionState.values
        .where((s) => s.name == raw['state'])
        .firstOrNull;
    if (id is! String || !GuestSessionPolicy.isWellFormedId(id)) return null;
    if (created == null || active == null || state == null) return null;
    if (active.isBefore(created)) return null;
    final owner = raw['upgradedToOwnerId'];
    if (state == GuestSessionState.upgraded &&
        (owner is! String || owner.trim().isEmpty)) {
      return null;
    }
    DateTime? opt(Object? v) => v == null ? null : DateTime.tryParse('$v');
    final upgradedAt = opt(raw['upgradedAt']);
    final discardedAt = opt(raw['discardedAt']);
    if (raw['upgradedAt'] != null && upgradedAt == null) return null;
    if (raw['discardedAt'] != null && discardedAt == null) return null;
    return GuestSession(
      id: id,
      createdAt: created,
      lastActiveAt: active,
      state: state,
      upgradedToOwnerId: owner is String ? owner : null,
      upgradedAt: upgradedAt,
      discardedAt: discardedAt,
    );
  }
}

abstract final class GuestSessionPolicy {
  /// An active guest idle longer than this is an orphan candidate.
  /// Conservative on purpose; the activation round may only shorten it
  /// with the owner's decision, never lengthen it silently.
  static const Duration idleRetention = Duration(days: 90);

  /// Upper bound for one cleanup batch, so a purge stays reviewable.
  static const int maxPurgeBatch = 20;

  static final RegExp _idPattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{7,63}$');

  static bool isWellFormedId(String id) => _idPattern.hasMatch(id);

  static const Set<GuestCapability> _allowed = {
    GuestCapability.browseCatalog,
    GuestCapability.playMedia,
    GuestCapability.readMedia,
    GuestCapability.localLibrary,
    GuestCapability.localHistory,
    GuestCapability.localDownloads,
  };

  static bool allows(GuestSession? session, GuestCapability capability) =>
      session != null && session.isActive && _allowed.contains(capability);

  static bool denies(GuestSession? session, GuestDeniedSurface surface) =>
      true;
}

/// One planned key move from the guest bucket into an account profile.
class GuestUpgradeMove {
  const GuestUpgradeMove({required this.legacyKey, required this.targetKey});
  final String legacyKey;
  final String targetKey;
}

class GuestUpgradePlan {
  const GuestUpgradePlan({
    required this.moves,
    required this.collisionsKeptAccount,
    required this.skippedUnsafe,
  });
  final List<GuestUpgradeMove> moves;

  /// Guest keys whose account counterpart already exists. The account
  /// value wins; these are reported so UI can say so honestly.
  final List<String> collisionsKeptAccount;

  /// Guest keys refused outright (blank, control chars, scope escape).
  final List<String> skippedUnsafe;

  bool get isEmpty => moves.isEmpty;
}

/// Plans moving guest-bucket entries into [targetProfileId].
///
/// [guestLegacyKeys] are unscoped legacy key names as stored under the
/// guest scope; [existingTargetLegacyKeys] are the legacy names the
/// account profile already holds. Deterministic (sorted) and pure:
/// executing the plan is the wiring round's job, behind the owner gate.
GuestUpgradePlan planGuestUpgrade({
  required Iterable<String> guestLegacyKeys,
  required Iterable<String> existingTargetLegacyKeys,
  required ProfileId targetProfileId,
}) {
  if (targetProfileId == kGuestProfileId) {
    throw ArgumentError('upgrade target must not be the guest bucket');
  }
  final existing = existingTargetLegacyKeys.toSet();
  final moves = <GuestUpgradeMove>[];
  final collisions = <String>[];
  final unsafe = <String>[];
  final seen = <String>{};
  for (final key in guestLegacyKeys) {
    if (!seen.add(key)) continue;
    if (!_isSafeLegacyKey(key)) {
      unsafe.add(key);
    } else if (existing.contains(key)) {
      collisions.add(key);
    } else {
      moves.add(
        GuestUpgradeMove(
          legacyKey: key,
          targetKey: profileScopedKey(targetProfileId, key),
        ),
      );
    }
  }
  moves.sort((a, b) => a.legacyKey.compareTo(b.legacyKey));
  collisions.sort();
  unsafe.sort();
  return GuestUpgradePlan(
    moves: List.unmodifiable(moves),
    collisionsKeptAccount: List.unmodifiable(collisions),
    skippedUnsafe: List.unmodifiable(unsafe),
  );
}

bool _isSafeLegacyKey(String key) {
  if (key.trim().isEmpty || key.length > 200) return false;
  // A scoped key smuggled in as a legacy name would escape the bucket.
  if (key.startsWith('p:') || key.contains('::')) return false;
  return !key.runes.any((r) => r < 0x20 || r == 0x7f);
}

enum GuestPurgeReason { upgraded, discarded, idleExpired }

class GuestPurgeItem {
  const GuestPurgeItem({required this.sessionId, required this.reason});
  final String sessionId;
  final GuestPurgeReason reason;
}

/// Plans orphan cleanup. Never deletes on doubt: sessions stamped in
/// the future, or active within [GuestSessionPolicy.idleRetention],
/// are kept. The batch is capped and deterministic (oldest first).
List<GuestPurgeItem> planGuestOrphanCleanup({
  required Iterable<GuestSession> sessions,
  required DateTime now,
}) {
  final items = <(DateTime, GuestPurgeItem)>[];
  for (final s in sessions) {
    if (s.createdAt.isAfter(now) || s.lastActiveAt.isAfter(now)) continue;
    final reason = switch (s.state) {
      GuestSessionState.upgraded => GuestPurgeReason.upgraded,
      GuestSessionState.discarded => GuestPurgeReason.discarded,
      GuestSessionState.active =>
        now.difference(s.lastActiveAt) > GuestSessionPolicy.idleRetention
            ? GuestPurgeReason.idleExpired
            : null,
    };
    if (reason != null) {
      items.add((s.lastActiveAt, GuestPurgeItem(sessionId: s.id, reason: reason)));
    }
  }
  items.sort((a, b) {
    final byTime = a.$1.compareTo(b.$1);
    return byTime != 0 ? byTime : a.$2.sessionId.compareTo(b.$2.sessionId);
  });
  return List.unmodifiable(
    items.take(GuestSessionPolicy.maxPurgeBatch).map((e) => e.$2),
  );
}

/// In-memory registry fixing lifecycle transitions. Persistence and any
/// real bucket purge belong to the wiring round behind the owner gate.
class GuestSessionRegistry {
  final Map<String, GuestSession> _sessions = {};

  List<GuestSession> get sessions => List.unmodifiable(_sessions.values);
  GuestSession? get active =>
      _sessions.values.where((s) => s.isActive).firstOrNull;

  GuestDenial start(GuestSession session) {
    if (!GuestSessionPolicy.isWellFormedId(session.id)) {
      return GuestDenial.malformedId;
    }
    if (active != null) return GuestDenial.duplicateActive;
    if (_sessions.containsKey(session.id)) return GuestDenial.duplicateActive;
    _sessions[session.id] = session;
    return GuestDenial.ok;
  }

  GuestDenial touch(String id, DateTime now) {
    final s = _sessions[id];
    if (s == null) return GuestDenial.unknownSession;
    if (!s.isActive) return GuestDenial.notActive;
    if (now.isBefore(s.lastActiveAt)) return GuestDenial.notActive;
    _sessions[id] = s.copyWith(lastActiveAt: now);
    return GuestDenial.ok;
  }

  /// Upgrading is idempotent for the same owner and refused for any
  /// other: a guest bucket must never be claimed by a second account.
  GuestDenial upgrade(String id, {required String ownerId, required DateTime now}) {
    if (ownerId.trim().isEmpty) return GuestDenial.blankOwner;
    final s = _sessions[id];
    if (s == null) return GuestDenial.unknownSession;
    if (s.state == GuestSessionState.upgraded) {
      return s.upgradedToOwnerId == ownerId
          ? GuestDenial.ok
          : GuestDenial.alreadyUpgradedToOther;
    }
    if (!s.isActive) return GuestDenial.notActive;
    _sessions[id] = s.copyWith(
      state: GuestSessionState.upgraded,
      upgradedToOwnerId: ownerId,
      upgradedAt: now,
      lastActiveAt: now.isAfter(s.lastActiveAt) ? now : s.lastActiveAt,
    );
    return GuestDenial.ok;
  }

  GuestDenial discard(String id, {required DateTime now}) {
    final s = _sessions[id];
    if (s == null) return GuestDenial.unknownSession;
    if (s.state == GuestSessionState.discarded) return GuestDenial.ok;
    if (!s.isActive) return GuestDenial.notActive;
    _sessions[id] = s.copyWith(
      state: GuestSessionState.discarded,
      discardedAt: now,
    );
    return GuestDenial.ok;
  }

  /// Removes records named by a cleanup plan; returns how many went.
  /// Bucket data itself is purged by the wiring round, not here.
  int applyCleanupPlan(List<GuestPurgeItem> plan) {
    var removed = 0;
    for (final item in plan) {
      if (_sessions.remove(item.sessionId) != null) removed++;
    }
    return removed;
  }
}
