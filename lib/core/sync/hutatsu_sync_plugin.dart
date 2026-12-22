/// Declarative sync plugin entries for Hutatsu.
///
/// This branch does not yet contain the plugin foundation or the
/// declarative execution seam, so this module is deliberately a
/// pure, self-contained layer: a sync-kind plugin may only
/// *declare* which host collections it wants synced, in which
/// direction, with which conflict rule and cadence. It never
/// carries the data itself, never sees a credential, endpoint
/// or URL, and no third-party code is run. The host planner
/// below validates entries fail-closed against the profile
/// gate and the user's per-collection consent, then emits an
/// immutable plan the built-in sync path may apply. When the
/// foundation/seam merge lands, the seam only has to pass
/// verified declarative entries here.
library;

const int syncPluginMaxEntries = 32;
const int syncPluginMaxCollectionsPerEntry = 6;
const int syncPluginMinBatch = 1;
const int syncPluginMaxBatch = 500;
const int syncPluginDefaultHostBatchCap = 200;
const int syncPluginMinRetentionDays = 7;
const int syncPluginMaxRetentionDays = 365;

/// Tombstones shorter than this resurrect deleted rows on the
/// next pull, so the host floor wins over a shorter declaration.
const int syncPluginHostRetentionFloorDays = 30;

final RegExp _pluginIdPattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$');

const Set<String> _entryFields = {
  'pluginId',
  'kind',
  'hook',
  'runtime',
  'priority',
  'requiresEncryption',
  'collections',
};

const Set<String> _collectionFields = {
  'collection',
  'direction',
  'conflict',
  'cadence',
  'maxBatch',
  'tombstoneRetentionDays',
};

/// Host collections a sync plugin may declare. Profiles,
/// credentials, downloads and settings are deliberately absent:
/// they are never plugin-syncable.
enum SyncPluginCollection {
  myList,
  watchHistory,
  readHistory,
  categories,
  seriesGroups,
  subscriptions,
}

enum SyncPluginDirection { push, pull, bidirectional }

enum SyncPluginConflict {
  /// Surface the conflict; never resolve silently.
  manual,

  /// Local state wins.
  hostWins,

  /// Remote state wins; can discard local edits, so the
  /// planner requires explicit destructive consent.
  remoteWins,

  /// Set union; only meaningful for set-like collections.
  mergeUnion,

  /// Newest timestamp wins; clock skew can discard edits, so
  /// the planner requires explicit destructive consent.
  newestWins,
}

enum SyncPluginCadence { manual, onChange, hourly, daily }

/// Minimum seconds between runs per cadence. Manual has no
/// automatic due time at all.
int? syncPluginCadenceFloorSeconds(SyncPluginCadence cadence) =>
    switch (cadence) {
      SyncPluginCadence.manual => null,
      SyncPluginCadence.onChange => 300,
      SyncPluginCadence.hourly => 3600,
      SyncPluginCadence.daily => 86400,
    };

bool _isDestructive(SyncPluginConflict conflict) =>
    conflict == SyncPluginConflict.remoteWins ||
    conflict == SyncPluginConflict.newestWins;

bool _unionAllowed(SyncPluginCollection collection) => switch (collection) {
      SyncPluginCollection.myList ||
      SyncPluginCollection.categories ||
      SyncPluginCollection.seriesGroups ||
      SyncPluginCollection.subscriptions =>
        true,
      SyncPluginCollection.watchHistory ||
      SyncPluginCollection.readHistory =>
        false,
    };

/// Profile/privacy gate snapshot, re-checked on every plan.
class SyncPluginGateContext {
  const SyncPluginGateContext({
    required this.identityLoaded,
    required this.incognito,
    required this.accountSignedIn,
  });

  /// False while the active profile identity has not loaded;
  /// sync stays blocked until it has (fail-closed).
  final bool identityLoaded;
  final bool incognito;

  /// Sync leaves the device, so a signed-in account is required;
  /// guest/local-only use never syncs through a plugin.
  final bool accountSignedIn;
}

/// What the user explicitly approved for this plugin. Approval
/// is per collection: declaring a collection never implies
/// consent to sync it.
class SyncPluginConsent {
  const SyncPluginConsent({
    required this.capabilityApproved,
    required this.approvedCollections,
    this.destructiveApproved = false,
  });

  /// The sensitive sync capability itself was approved.
  final bool capabilityApproved;
  final Set<SyncPluginCollection> approvedCollections;

  /// Separate approval for conflict rules that can discard
  /// local edits (remoteWins / newestWins).
  final bool destructiveApproved;
}

enum SyncPluginBlockReason {
  identityNotLoaded,
  incognito,
  notSignedIn,
  capabilityNotApproved,
}

class SyncPluginCollectionRule {
  const SyncPluginCollectionRule({
    required this.collection,
    required this.direction,
    required this.conflict,
    required this.cadence,
    required this.maxBatch,
    required this.tombstoneRetentionDays,
  });

  final SyncPluginCollection collection;
  final SyncPluginDirection direction;
  final SyncPluginConflict conflict;
  final SyncPluginCadence cadence;
  final int maxBatch;
  final int tombstoneRetentionDays;
}

/// A validated declarative sync entry.
class SyncPluginEntry {
  SyncPluginEntry._({
    required this.pluginId,
    required this.priority,
    required List<SyncPluginCollectionRule> collections,
  }) : collections = List.unmodifiable(collections);

  final String pluginId;
  final int priority;
  final List<SyncPluginCollectionRule> collections;
}

T? _enumByName<T extends Enum>(List<T> values, Object? raw) {
  if (raw is! String) return null;
  for (final value in values) {
    if (value.name == raw) return value;
  }
  return null;
}

SyncPluginCollectionRule? _parseRule(Object? raw) {
  if (raw is! Map) return null;
  if (raw.length != _collectionFields.length) return null;
  for (final key in raw.keys) {
    if (key is! String || !_collectionFields.contains(key)) return null;
  }
  final collection =
      _enumByName(SyncPluginCollection.values, raw['collection']);
  final direction = _enumByName(SyncPluginDirection.values, raw['direction']);
  final conflict = _enumByName(SyncPluginConflict.values, raw['conflict']);
  final cadence = _enumByName(SyncPluginCadence.values, raw['cadence']);
  final maxBatch = raw['maxBatch'];
  final retention = raw['tombstoneRetentionDays'];
  if (collection == null ||
      direction == null ||
      conflict == null ||
      cadence == null) {
    return null;
  }
  if (maxBatch is! int ||
      maxBatch < syncPluginMinBatch ||
      maxBatch > syncPluginMaxBatch) {
    return null;
  }
  if (retention is! int ||
      retention < syncPluginMinRetentionDays ||
      retention > syncPluginMaxRetentionDays) {
    return null;
  }
  if (conflict == SyncPluginConflict.mergeUnion &&
      !_unionAllowed(collection)) {
    return null;
  }
  return SyncPluginCollectionRule(
    collection: collection,
    direction: direction,
    conflict: conflict,
    cadence: cadence,
    maxBatch: maxBatch,
    tombstoneRetentionDays: retention,
  );
}

/// Parses one raw declarative entry. Returns null on any
/// violation: unknown or missing fields (credentials and URLs
/// have no field to hide in), wrong kind/hook/runtime,
/// encryption not required, duplicate or oversize collections,
/// or out-of-range numbers. Types are exact: a double where an
/// int belongs is refused, never rounded.
SyncPluginEntry? parseSyncPluginEntry(Object? raw) {
  if (raw is! Map) return null;
  if (raw.length != _entryFields.length) return null;
  for (final key in raw.keys) {
    if (key is! String || !_entryFields.contains(key)) return null;
  }
  final pluginId = raw['pluginId'];
  if (pluginId is! String ||
      !_pluginIdPattern.hasMatch(pluginId) ||
      pluginId == 'builtin') {
    return null;
  }
  if (raw['kind'] != 'sync' ||
      raw['hook'] != 'sync' ||
      raw['runtime'] != 'declarative') {
    return null;
  }
  // Sync data leaves the device; an entry that does not require
  // encryption in transit/at rest is refused outright.
  if (raw['requiresEncryption'] != true) return null;
  final priority = raw['priority'];
  if (priority is! int || priority < -100 || priority > 100) return null;
  final rawCollections = raw['collections'];
  if (rawCollections is! List ||
      rawCollections.isEmpty ||
      rawCollections.length > syncPluginMaxCollectionsPerEntry) {
    return null;
  }
  final rules = <SyncPluginCollectionRule>[];
  final seen = <SyncPluginCollection>{};
  for (final rawRule in rawCollections) {
    final rule = _parseRule(rawRule);
    if (rule == null) return null;
    if (!seen.add(rule.collection)) return null;
    rules.add(rule);
  }
  return SyncPluginEntry._(
    pluginId: pluginId,
    priority: priority,
    collections: rules,
  );
}

/// One collection the host may sync, with host floors applied.
class SyncPluginPlanItem {
  const SyncPluginPlanItem({
    required this.pluginId,
    required this.collection,
    required this.direction,
    required this.conflict,
    required this.cadence,
    required this.effectiveMaxBatch,
    required this.effectiveRetentionDays,
  });

  final String pluginId;
  final SyncPluginCollection collection;
  final SyncPluginDirection direction;
  final SyncPluginConflict conflict;
  final SyncPluginCadence cadence;

  /// Declared batch capped by the host cap.
  final int effectiveMaxBatch;

  /// Declared retention raised to the host floor.
  final int effectiveRetentionDays;
}

class SyncPluginPlan {
  SyncPluginPlan._({
    required this.blockReason,
    required List<SyncPluginPlanItem> items,
    required List<SyncPluginCollection> unapprovedCollections,
    required List<String> rejectedPluginIds,
  })  : items = List.unmodifiable(items),
        unapprovedCollections = List.unmodifiable(unapprovedCollections),
        rejectedPluginIds = List.unmodifiable(rejectedPluginIds);

  /// Non-null when the gate/consent blocked planning entirely;
  /// [items] is then always empty.
  final SyncPluginBlockReason? blockReason;
  final List<SyncPluginPlanItem> items;

  /// Declared collections the user has not approved (or whose
  /// destructive conflict rule lacks destructive approval).
  /// Names only; no data ever rides along.
  final List<SyncPluginCollection> unapprovedCollections;

  /// Ids of entries refused as invalid or duplicate. Ids only.
  final List<String> rejectedPluginIds;
}

/// Builds the host sync plan from raw declarative entries.
///
/// The gate is checked before any entry is parsed: identity not
/// loaded, incognito, signed-out, or the sync capability
/// unapproved blocks everything. There is no age/Kids leg: the
/// owner removed the age gate entirely, so identity, incognito,
/// sign-in and consent are the only blocks. Per collection, the winning
/// rule is the highest priority, ties broken by pluginId, so
/// the plan is deterministic. A pluginId is reserved on first
/// sight, including by an invalid entry, so a later valid entry
/// cannot impersonate it within one plan.
SyncPluginPlan planSyncPlugins({
  required List<Object?> entries,
  required SyncPluginGateContext gate,
  required SyncPluginConsent consent,
  int hostBatchCap = syncPluginDefaultHostBatchCap,
}) {
  SyncPluginPlan blocked(SyncPluginBlockReason reason) => SyncPluginPlan._(
        blockReason: reason,
        items: const [],
        unapprovedCollections: const [],
        rejectedPluginIds: const [],
      );
  if (!gate.identityLoaded) {
    return blocked(SyncPluginBlockReason.identityNotLoaded);
  }
  if (gate.incognito) return blocked(SyncPluginBlockReason.incognito);
  if (!gate.accountSignedIn) {
    return blocked(SyncPluginBlockReason.notSignedIn);
  }
  if (!consent.capabilityApproved) {
    return blocked(SyncPluginBlockReason.capabilityNotApproved);
  }
  final cap = hostBatchCap < syncPluginMinBatch
      ? syncPluginMinBatch
      : (hostBatchCap > syncPluginMaxBatch
          ? syncPluginMaxBatch
          : hostBatchCap);

  final rejected = <String>[];
  final seenIds = <String>{};
  final winners =
      <SyncPluginCollection, (int, String, SyncPluginCollectionRule)>{};
  final unapproved = <SyncPluginCollection>{};

  for (final raw in entries.take(syncPluginMaxEntries)) {
    String? rawId;
    if (raw is Map && raw['pluginId'] is String) {
      rawId = raw['pluginId'] as String;
    }
    if (rawId != null && !seenIds.add(rawId)) {
      rejected.add(rawId);
      continue;
    }
    final entry = parseSyncPluginEntry(raw);
    if (entry == null) {
      if (rawId != null && _pluginIdPattern.hasMatch(rawId)) {
        rejected.add(rawId);
      }
      continue;
    }
    for (final rule in entry.collections) {
      final approved = consent.approvedCollections.contains(rule.collection) &&
          (!_isDestructive(rule.conflict) || consent.destructiveApproved);
      if (!approved) {
        unapproved.add(rule.collection);
        continue;
      }
      final current = winners[rule.collection];
      if (current == null ||
          entry.priority > current.$1 ||
          (entry.priority == current.$1 &&
              entry.pluginId.compareTo(current.$2) < 0)) {
        winners[rule.collection] = (entry.priority, entry.pluginId, rule);
      }
    }
  }

  final items = <SyncPluginPlanItem>[];
  for (final collection in SyncPluginCollection.values) {
    final winner = winners[collection];
    if (winner == null) continue;
    final rule = winner.$3;
    items.add(
      SyncPluginPlanItem(
        pluginId: winner.$2,
        collection: collection,
        direction: rule.direction,
        conflict: rule.conflict,
        cadence: rule.cadence,
        effectiveMaxBatch: rule.maxBatch < cap ? rule.maxBatch : cap,
        effectiveRetentionDays:
            rule.tombstoneRetentionDays < syncPluginHostRetentionFloorDays
                ? syncPluginHostRetentionFloorDays
                : rule.tombstoneRetentionDays,
      ),
    );
    unapproved.remove(collection);
  }

  return SyncPluginPlan._(
    blockReason: null,
    items: items,
    unapprovedCollections: [
      for (final collection in SyncPluginCollection.values)
        if (unapproved.contains(collection)) collection,
    ],
    rejectedPluginIds: rejected,
  );
}

/// Whether [item] is due at [nowEpochSeconds] given the last
/// completed run. Manual cadence is never automatically due;
/// a last-run timestamp in the future (clock skew) is not due.
bool syncPluginItemDue(
  SyncPluginPlanItem item, {
  required int? lastSyncEpochSeconds,
  required int nowEpochSeconds,
}) {
  final floor = syncPluginCadenceFloorSeconds(item.cadence);
  if (floor == null) return false;
  if (nowEpochSeconds < 0) return false;
  if (lastSyncEpochSeconds == null) return true;
  if (lastSyncEpochSeconds < 0 || lastSyncEpochSeconds > nowEpochSeconds) {
    return false;
  }
  return nowEpochSeconds - lastSyncEpochSeconds >= floor;
}
