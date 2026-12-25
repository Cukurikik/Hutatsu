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

import 'dart:convert';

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
    final created = _parseStrictTimestamp(raw['createdAt']);
    final active = _parseStrictTimestamp(raw['lastActiveAt']);
    final state = GuestSessionState.values
        .where((s) => s.name == raw['state'])
        .firstOrNull;
    if (id is! String || !GuestSessionPolicy.isWellFormedId(id)) return null;
    if (created == null || active == null || state == null) return null;
    if (active.isBefore(created)) return null;
    final owner = raw['upgradedToOwnerId'];
    if (state == GuestSessionState.upgraded && !isValidProfileId(owner)) {
      return null;
    }
    DateTime? opt(Object? v) => v == null ? null : _parseStrictTimestamp(v);
    final upgradedAt = opt(raw['upgradedAt']);
    final discardedAt = opt(raw['discardedAt']);
    if (raw['upgradedAt'] != null && upgradedAt == null) return null;
    if (raw['discardedAt'] != null && discardedAt == null) return null;
    // Strict parse: state and terminal fields must agree. An active
    // record carrying an owner or terminal stamp, an upgraded record
    // also discarded, or a discarded record carrying upgrade fields is
    // contradictory, never a guessed session. A terminal stamp before
    // the last activity is the same rolled-back doubt upgrade/discard
    // already refuse. Upgraded/discarded without a stamp stay accepted.
    if (owner != null && owner is! String) return null;
    final contradictory = switch (state) {
      GuestSessionState.active =>
        owner != null || upgradedAt != null || discardedAt != null,
      GuestSessionState.upgraded => discardedAt != null,
      GuestSessionState.discarded => owner != null || upgradedAt != null,
    };
    if (contradictory) return null;
    if ((upgradedAt?.isBefore(active) ?? false) ||
        (discardedAt?.isBefore(active) ?? false)) {
      return null;
    }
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

/// Strict timestamp parse for [GuestSession.fromJson]: the extended
/// ISO shape [GuestSession.toJson] writes (fraction optional, Z or
/// offset required), with calendar and clock components that actually
/// exist. DateTime.tryParse alone normalizes overflow instead of
/// refusing it (2026-02-30 becomes 2026-03-02, 25:00 becomes the
/// next day), which would launder an impossible or rolled-back
/// stamp into a consistent record the strict parse must refuse. A
/// naive stamp (no Z/offset) is the same doubt: its instant depends
/// on the parsing device's timezone, so one stored record would
/// order and expire differently per device instead of failing
/// closed the same way everywhere.
DateTime? _parseStrictTimestamp(Object? raw) {
  if (raw is! String) return null;
  final m = _timestampPattern.firstMatch(raw);
  if (m == null) return null;
  final year = int.parse(m.group(1)!);
  final month = int.parse(m.group(2)!);
  final day = int.parse(m.group(3)!);
  final hour = int.parse(m.group(4)!);
  final minute = int.parse(m.group(5)!);
  final second = int.parse(m.group(6)!);
  if (month < 1 || month > 12) return null;
  final leap = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0);
  const daysInMonth = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
  final maxDay = month == 2 && leap ? 29 : daysInMonth[month - 1];
  if (day < 1 || day > maxDay) return null;
  if (hour > 23 || minute > 59 || second > 59) return null;
  final offset = m.group(8);
  if (offset != null && offset != 'Z') {
    final offsetHour = int.parse(offset.substring(1, 3));
    final offsetMinute = int.parse(offset.substring(4, 6));
    if (offsetMinute > 59) return null;
    // Real UTC offsets run -12:00..+14:00, so the bound is
    // sign-aware: a symmetric hour check laundered impossible
    // negative offsets (-12:01..-14:00) into a shifted instant.
    final totalMinutes = offsetHour * 60 + offsetMinute;
    if (offset.startsWith('+') && totalMinutes > 14 * 60) return null;
    if (offset.startsWith('-') && totalMinutes > 12 * 60) return null;
  }
  return DateTime.tryParse(raw);
}

final RegExp _timestampPattern = RegExp(
  r'^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(\.\d{1,6})?'
  r'(Z|[+-]\d{2}:\d{2})$',
);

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

  static bool allows(GuestSession? session, GuestCapability capability) {
    if (session == null || !session.isActive) return false;
    // Fail closed on doubt, exactly like fromJson and the purge plan:
    // a contradictory active record seeded directly (owner or terminal
    // stamp attached, rolled-back activity, malformed id) is not a
    // guest session that may do anything.
    if (!isWellFormedId(session.id)) return false;
    if (session.lastActiveAt.isBefore(session.createdAt)) return false;
    if (session.upgradedToOwnerId != null ||
        session.upgradedAt != null ||
        session.discardedAt != null) {
      return false;
    }
    return _allowed.contains(capability);
  }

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
  // Fail closed on doubt: a malformed target id (blank, padded, or
  // carrying ':'/'/' scope characters) would mint scoped keys that
  // prefix-collide with another profile's bucket. isValidProfileId
  // already refuses the reserved guest bucket too.
  if (!isValidProfileId(targetProfileId)) {
    throw ArgumentError('upgrade target must be a valid profile id');
  }
  final existing = existingTargetLegacyKeys.toSet();
  // Collisions are judged on the minted target key, not only the
  // legacy name: an oversized guest key is hashed by profileScopedKey
  // into the scoped form of a literal 'h:<md5>' key the account may
  // already hold, and moving it would overwrite that account value
  // despite the names differing. Two guest keys minting one target
  // are the same overwrite between themselves; the first move stands
  // and the later key is refused. A target over the 255-byte Hive
  // key limit (the default profile keeps legacy names verbatim) is
  // unwriteable and refused instead of planned.
  // Existing keys are judged in their UTF-8 byte-canonical form: an
  // account key carrying a lone surrogate is stored by Hive as the
  // U+FFFD replacement bytes, so a guest U+FFFD key would land on
  // that same stored key and overwrite the account value even
  // though the two Dart strings differ.
  final existingTargets = {
    for (final key in existing)
      utf8.decode(utf8.encode(profileScopedKey(targetProfileId, key))),
  };
  final plannedTargets = <String>{};
  final moves = <GuestUpgradeMove>[];
  final collisions = <String>[];
  final unsafe = <String>[];
  final seen = <String>{};
  for (final key in guestLegacyKeys) {
    if (!seen.add(key)) continue;
    if (!_isSafeLegacyKey(key)) {
      unsafe.add(key);
      continue;
    }
    final targetKey = profileScopedKey(targetProfileId, key);
    if (utf8.encode(targetKey).length > 255) {
      unsafe.add(key);
    } else if (existing.contains(key) ||
        existingTargets.contains(targetKey)) {
      collisions.add(key);
    } else if (!plannedTargets.add(targetKey)) {
      unsafe.add(key);
    } else {
      moves.add(GuestUpgradeMove(legacyKey: key, targetKey: targetKey));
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
  // Control chars means the same set profile_scope already refuses in
  // profile text: C0, DEL and C1 controls, bidi marks/overrides/
  // isolates and FEFF. Checking only C0+DEL let a C1 or bidi-override
  // key ride into the account bucket, where it can spoof the very
  // confirmation layouts the upgrade plan is reported through.
  if (profileTextHasUnsafeChars(key)) return false;
  // A lone surrogate cannot round-trip UTF-8: encoding folds it to
  // the U+FFFD replacement bytes, so the moved key would land on
  // (and overwrite) a literal U+FFFD key in the account bucket.
  // Paired surrogates are ordinary astral characters and stay valid.
  final units = key.codeUnits;
  for (var i = 0; i < units.length; i++) {
    final unit = units[i];
    if (unit >= 0xd800 && unit <= 0xdbff) {
      if (i + 1 >= units.length ||
          units[i + 1] < 0xdc00 ||
          units[i + 1] > 0xdfff) {
        return false;
      }
      i++;
    } else if (unit >= 0xdc00 && unit <= 0xdfff) {
      return false;
    }
  }
  return true;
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
  final seen = <String>{};
  for (final s in sessions) {
    if (!seen.add(s.id)) continue;
    // Never deletes on doubt: a malformed or contradictory record
    // seeded directly (the same shapes fromJson refuses) is kept,
    // never planned for purge. Upgraded/discarded without a stamp
    // stay purgeable exactly as before.
    if (!GuestSessionPolicy.isWellFormedId(s.id)) continue;
    if (s.lastActiveAt.isBefore(s.createdAt)) continue;
    if ((s.upgradedAt?.isBefore(s.lastActiveAt) ?? false) ||
        (s.discardedAt?.isBefore(s.lastActiveAt) ?? false)) {
      continue;
    }
    final contradictory = switch (s.state) {
      GuestSessionState.active =>
        s.upgradedToOwnerId != null ||
            s.upgradedAt != null ||
            s.discardedAt != null,
      GuestSessionState.upgraded =>
        !isValidProfileId(s.upgradedToOwnerId) || s.discardedAt != null,
      GuestSessionState.discarded =>
        s.upgradedToOwnerId != null || s.upgradedAt != null,
    };
    if (contradictory) continue;
    if (s.createdAt.isAfter(now) || s.lastActiveAt.isAfter(now)) continue;
    // A terminal stamp in the future is doubt, exactly like a future
    // created/lastActive stamp: keep the session, never purge it.
    if ((s.upgradedAt?.isAfter(now) ?? false) ||
        (s.discardedAt?.isAfter(now) ?? false)) {
      continue;
    }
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
    // Fail closed on doubt, exactly like upgrade: touching a
    // contradictory active record seeded directly (owner or terminal
    // stamp attached, rolled-back activity) would keep it alive, and
    // touching a rolled-back record would launder it into a
    // consistent active session allows() accepts.
    if (s.upgradedToOwnerId != null ||
        s.upgradedAt != null ||
        s.discardedAt != null ||
        s.lastActiveAt.isBefore(s.createdAt)) {
      return GuestDenial.notActive;
    }
    if (now.isBefore(s.lastActiveAt)) return GuestDenial.notActive;
    _sessions[id] = s.copyWith(lastActiveAt: now);
    return GuestDenial.ok;
  }

  /// Upgrading is idempotent for the same owner and refused for any
  /// other: a guest bucket must never be claimed by a second account.
  GuestDenial upgrade(String id, {required String ownerId, required DateTime now}) {
    // Fail closed on doubt: a malformed owner id (blank, padded,
    // control characters, ':' scope characters, or the reserved
    // guest bucket) stored verbatim would claim the bucket for a
    // phantom identity and lock the real owner out as
    // alreadyUpgradedToOther. The owner claiming a guest bucket is
    // a profile, so it must be a valid profile id.
    if (!isValidProfileId(ownerId)) return GuestDenial.blankOwner;
    final s = _sessions[id];
    if (s == null) return GuestDenial.unknownSession;
    if (s.state == GuestSessionState.upgraded) {
      // Fail closed on doubt, exactly like fromJson and apply: a
      // contradictory upgraded record seeded directly (discardedAt
      // attached, rolled-back activity, stamp before last activity)
      // is not idempotent-ok for the same owner either.
      if (s.discardedAt != null ||
          !isValidProfileId(s.upgradedToOwnerId) ||
          s.lastActiveAt.isBefore(s.createdAt) ||
          (s.upgradedAt?.isBefore(s.lastActiveAt) ?? false)) {
        return GuestDenial.notActive;
      }
      return s.upgradedToOwnerId == ownerId
          ? GuestDenial.ok
          : GuestDenial.alreadyUpgradedToOther;
    }
    if (!s.isActive) return GuestDenial.notActive;
    // Fail closed on doubt, exactly like fromJson, the purge plan and
    // allows: a contradictory active record seeded directly (owner or
    // terminal stamp attached, rolled-back activity) must not be
    // upgraded, or an attached owner would be overwritten and the
    // bucket claimed by a second account.
    if (s.upgradedToOwnerId != null ||
        s.upgradedAt != null ||
        s.discardedAt != null ||
        s.lastActiveAt.isBefore(s.createdAt)) {
      return GuestDenial.notActive;
    }
    // A rolled-back clock must not mint a terminal stamp before the
    // session was last active; touch already refuses the same doubt.
    if (now.isBefore(s.lastActiveAt)) return GuestDenial.notActive;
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
    if (s.state == GuestSessionState.discarded) {
      // Fail closed on doubt, exactly like fromJson and apply: a
      // contradictory discarded record seeded directly (owner or
      // upgradedAt attached, rolled-back activity, stamp before
      // last activity) is not idempotent-ok.
      if (s.upgradedToOwnerId != null ||
          s.upgradedAt != null ||
          s.lastActiveAt.isBefore(s.createdAt) ||
          (s.discardedAt?.isBefore(s.lastActiveAt) ?? false)) {
        return GuestDenial.notActive;
      }
      return GuestDenial.ok;
    }
    if (!s.isActive) return GuestDenial.notActive;
    // Fail closed on doubt, exactly like upgrade: discarding a
    // contradictory active record seeded directly would mint a
    // discarded+owner/upgradedAt record fromJson refuses, or
    // silently overwrite an attached discardedAt stamp.
    if (s.upgradedToOwnerId != null ||
        s.upgradedAt != null ||
        s.discardedAt != null ||
        s.lastActiveAt.isBefore(s.createdAt)) {
      return GuestDenial.notActive;
    }
    if (now.isBefore(s.lastActiveAt)) return GuestDenial.notActive;
    _sessions[id] = s.copyWith(
      state: GuestSessionState.discarded,
      discardedAt: now,
    );
    return GuestDenial.ok;
  }

  /// Removes records named by a cleanup plan; returns how many went.
  /// Bucket data itself is purged by the wiring round, not here.
  ///
  /// Cleanup never deletes on doubt, so applying revalidates each
  /// item against the record it names: the reason must match the
  /// state, and a contradictory record (the same shapes fromJson
  /// and the purge plan refuse) is kept, never removed. A stale or
  /// forged item therefore cannot delete a live or doubtful
  /// session. Idle timing itself stays the planner's call, since
  /// applying carries no clock.
  int applyCleanupPlan(List<GuestPurgeItem> plan) {
    var removed = 0;
    for (final item in plan) {
      final s = _sessions[item.sessionId];
      if (s == null) continue;
      if (!GuestSessionPolicy.isWellFormedId(s.id)) continue;
      if (s.lastActiveAt.isBefore(s.createdAt)) continue;
      if ((s.upgradedAt?.isBefore(s.lastActiveAt) ?? false) ||
          (s.discardedAt?.isBefore(s.lastActiveAt) ?? false)) {
        continue;
      }
      final contradictory = switch (s.state) {
        GuestSessionState.active =>
          s.upgradedToOwnerId != null ||
              s.upgradedAt != null ||
              s.discardedAt != null,
        GuestSessionState.upgraded =>
          !isValidProfileId(s.upgradedToOwnerId) || s.discardedAt != null,
        GuestSessionState.discarded =>
          s.upgradedToOwnerId != null || s.upgradedAt != null,
      };
      if (contradictory) continue;
      final reasonMatches = switch (item.reason) {
        GuestPurgeReason.upgraded => s.state == GuestSessionState.upgraded,
        GuestPurgeReason.discarded => s.state == GuestSessionState.discarded,
        GuestPurgeReason.idleExpired => s.state == GuestSessionState.active,
      };
      if (!reasonMatches) continue;
      _sessions.remove(item.sessionId);
      removed++;
    }
    return removed;
  }
}
