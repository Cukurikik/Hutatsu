/// CF1 — Managed-extension index publish (R2/KV): PURE policy
/// foundation.
///
/// Nothing here deploys a Worker, uploads to R2, writes KV, holds a
/// secret, or publishes an index. The gate is CLOSED and no publish
/// configuration is registered by default: until the owner supplies
/// the server/CI secrets plus the Ed25519 signing key (owner gate)
/// and an activation round runs the real pipeline, every plan is
/// "bundled only", so shipping this file changes no behaviour and
/// the app keeps serving its honest offline catalogue.
///
/// The server pipeline (`cloudflare/ext-packages/publish.mjs`) and
/// the client verifier (`extension_signed_index.dart`) already
/// exist; this policy is the missing activation contract between
/// them, so a future publish round cannot half-activate:
///
/// * Half-on is impossible. A closed gate (or no configuration at
///   all) means publish is simply not attempted, exactly as today.
///   But an OPEN gate with an inadmissible configuration or
///   manifest is a refusal, never a silent partial publish.
/// * Secrets never enter this policy, by construction. The
///   configuration carries only the NAMES of the server secrets;
///   there is no field a secret value could be put in, and names
///   outside the closed allowlist are refused.
/// * No custom domain (owner decision): the index origin must be
///   an exact `https://*.workers.dev` host with no credentials,
///   port, path, query, wildcard, or IP literal.
/// * The public-key pin registry is empty by default and an open
///   gate with no pin is refused: publishing an index no shipped
///   app can verify would strand every client on the bundled
///   catalogue while claiming to be live.
/// * A manifest is admissible only whole: entry count, duplicate
///   sites, blacklisted sites, hash/size/version/file shape, and
///   the official/community split (official = verified, no
///   quarantine; community = unverified, quarantined, never
///   auto-installed) are all checked before any step is planned.
/// * Time is fail-closed: a manifest generated in the future
///   (beyond small skew) or older than the signed-index max age is
///   refused, and republish falls due well before expiry so the
///   index can never silently lapse.
/// * Publish is monotonic: a new manifest must be strictly newer
///   than the previous one and may not downgrade any entry version.
///   Going backwards is only possible as an explicit rollback to
///   the exact previous manifest hash, with a reason; rollback can
///   never promote a quarantined community package.
/// * Step order is fixed: validate, upload packages, upload index,
///   invalidate KV, verify fetch. The index may never point at
///   packages that are not uploaded yet, and KV invalidation may
///   never precede the index it invalidates. Dry-run is the
///   default; execute requires the open gate plus admissible
///   configuration and manifest together.
library;

import '../hutatsu_plugin_extension/extension_signed_index.dart';

/// The only channels a publish manifest may carry. Closed on
/// purpose: a caller cannot invent a third channel.
enum ManagedIndexChannel { official, community }

/// Whether a publish plan may touch the network at all.
enum ManagedIndexPublishMode { dryRun, execute }

/// Fixed publish steps, in the only admissible order.
enum ManagedIndexPublishStep {
  validate,
  uploadPackages,
  uploadIndex,
  invalidateKv,
  verifyFetch,
}

/// Why a publish plan was refused. Distinct on purpose so an
/// activation round can tell a missing owner gate from a bad
/// manifest without parsing prose.
enum ManagedIndexPublishRefusal {
  gateClosedExecute,
  badOrigin,
  badBucket,
  badKvNamespace,
  badSecretName,
  missingSecretName,
  badKeyId,
  badPublicPin,
  emptyPinRegistry,
  emptyManifest,
  tooManyEntries,
  duplicateSite,
  blacklistedSite,
  badEntry,
  channelMismatch,
  officialQuarantined,
  communityNotQuarantined,
  generatedAtFuture,
  generatedAtStale,
  notMonotonic,
  versionDowngrade,
  badStepOrder,
  rollbackHashMismatch,
  rollbackNoReason,
  rollbackPromotesCommunity,
}

/// Server secret NAMES a publish configuration may reference.
/// Values live only in server/CI secret storage (owner gate).
const Set<String> managedIndexPublishSecretNames = {
  'CLOUDFLARE_API_TOKEN',
  'CLOUDFLARE_ACCOUNT_ID',
  'EXT_INDEX_SIGNING_KEY_FILE',
};

/// Sites that may never appear in a managed index, mirroring the
/// publish pipeline and the client verifier.
const Set<String> managedIndexPublishBlacklist = {
  'animeindo',
  'animeindo-cloud',
  'myanimeku',
};

/// Minimum community quarantine before manual promotion.
const Duration managedIndexCommunityQuarantine = Duration(days: 7);

/// Republish falls due this long before the signed index expires.
const Duration managedIndexRepublishLead = Duration(days: 7);

final RegExp _bucketRe = RegExp(r'^[a-z0-9][a-z0-9-]{2,62}$');
final RegExp _kvRe = RegExp(r'^[A-Z][A-Z0-9_]{2,63}$');
final RegExp _keyIdRe = RegExp(r'^[a-z0-9][a-z0-9-]{0,63}$');
final RegExp _siteRe = RegExp(r'^[a-z0-9][a-z0-9-]{0,63}$');
final RegExp _versionRe =
    RegExp(r'^[0-9]+\.[0-9]+\.[0-9]+(?:[-+][0-9A-Za-z.-]+)?$');
final RegExp _fileRe = RegExp(r'^[a-z0-9][a-z0-9._-]*\.apk$');
final RegExp _shaRe = RegExp(r'^[0-9a-f]{64}$');
final RegExp _pinRe = RegExp(r'^[0-9a-f]{64}$');

/// Publish configuration. Carries names and public material only;
/// there is deliberately no field for a secret value or a private
/// signing key.
class ManagedIndexPublishConfig {
  const ManagedIndexPublishConfig({
    required this.origin,
    required this.bucket,
    required this.kvNamespace,
    required this.secretNames,
    required this.keyId,
    required this.publicPinsHex,
  });

  /// Exact `https://<worker>.workers.dev` origin, nothing else.
  final String origin;
  final String bucket;
  final String kvNamespace;

  /// Names only, from [managedIndexPublishSecretNames].
  final Set<String> secretNames;
  final String keyId;

  /// Pinned Ed25519 public keys as 64-char lowercase hex (32 bytes).
  /// Empty by default in the shipped app; see
  /// [managedIndexPublishDefaultConfig].
  final List<String> publicPinsHex;
}

/// The shipped default: no configuration registered at all, so the
/// gate-closed plan is bundled-only and nothing can publish.
const ManagedIndexPublishConfig? managedIndexPublishDefaultConfig = null;

/// One manifest entry as the publish plan sees it.
class ManagedIndexPublishEntry {
  const ManagedIndexPublishEntry({
    required this.channel,
    required this.siteId,
    required this.version,
    required this.fileName,
    required this.sha256,
    required this.size,
    required this.verified,
    required this.quarantineUntil,
  });

  final ManagedIndexChannel channel;
  final String siteId;
  final String version;
  final String fileName;
  final String sha256;
  final int size;
  final bool verified;
  final DateTime? quarantineUntil;
}

/// A whole publish manifest candidate.
class ManagedIndexPublishManifest {
  const ManagedIndexPublishManifest({
    required this.channel,
    required this.generatedAt,
    required this.entries,
    required this.manifestSha256,
  });

  final ManagedIndexChannel channel;
  final DateTime generatedAt;
  final List<ManagedIndexPublishEntry> entries;

  /// Hash of the canonical manifest bytes; rollback must name the
  /// exact previous hash.
  final String manifestSha256;
}

/// The decision for one publish request.
class ManagedIndexPublishPlan {
  const ManagedIndexPublishPlan._({
    required this.bundledOnly,
    required this.mode,
    required this.steps,
    required this.refusal,
  });

  /// True when nothing may publish and the bundled catalogue is
  /// the honest result (gate closed / no configuration).
  final bool bundledOnly;
  final ManagedIndexPublishMode mode;
  final List<ManagedIndexPublishStep> steps;
  final ManagedIndexPublishRefusal? refusal;

  bool get refused => refusal != null;
  bool get mayExecute =>
      !bundledOnly && !refused && mode == ManagedIndexPublishMode.execute;
}

ManagedIndexPublishPlan _refuse(
  ManagedIndexPublishRefusal reason,
  ManagedIndexPublishMode mode,
) =>
    ManagedIndexPublishPlan._(
      bundledOnly: false,
      mode: mode,
      steps: const [],
      refusal: reason,
    );

bool _originAdmissible(String origin) {
  final uri = Uri.tryParse(origin);
  if (uri == null) return false;
  if (uri.scheme != 'https') return false;
  if (uri.userInfo.isNotEmpty || uri.hasPort) return false;
  if (uri.path.isNotEmpty && uri.path != '/') return false;
  if (uri.hasQuery || uri.hasFragment) return false;
  final host = uri.host;
  if (host != host.toLowerCase() || host.endsWith('.')) return false;
  if (host.contains('*')) return false;
  // No custom domain (owner decision) and no IP literal: the index
  // origin is a workers.dev host with exactly one worker label.
  final labels = host.split('.');
  if (labels.length != 3) return false;
  if (labels[1] != 'workers' || labels[2] != 'dev') return false;
  return RegExp(r'^[a-z0-9][a-z0-9-]*$').hasMatch(labels[0]);
}

ManagedIndexPublishRefusal? _configRefusal(
  ManagedIndexPublishConfig config,
) {
  if (!_originAdmissible(config.origin)) {
    return ManagedIndexPublishRefusal.badOrigin;
  }
  if (!_bucketRe.hasMatch(config.bucket)) {
    return ManagedIndexPublishRefusal.badBucket;
  }
  if (!_kvRe.hasMatch(config.kvNamespace)) {
    return ManagedIndexPublishRefusal.badKvNamespace;
  }
  for (final name in config.secretNames) {
    if (!managedIndexPublishSecretNames.contains(name)) {
      return ManagedIndexPublishRefusal.badSecretName;
    }
  }
  if (!config.secretNames.containsAll(managedIndexPublishSecretNames)) {
    return ManagedIndexPublishRefusal.missingSecretName;
  }
  if (!_keyIdRe.hasMatch(config.keyId)) {
    return ManagedIndexPublishRefusal.badKeyId;
  }
  if (config.publicPinsHex.isEmpty) {
    return ManagedIndexPublishRefusal.emptyPinRegistry;
  }
  for (final pin in config.publicPinsHex) {
    if (!_pinRe.hasMatch(pin)) {
      return ManagedIndexPublishRefusal.badPublicPin;
    }
  }
  return null;
}

int _compareVersion(String a, String b) {
  List<int> parts(String v) => v
      .split(RegExp(r'[-+]'))
      .first
      .split('.')
      .map(int.parse)
      .toList();
  final pa = parts(a);
  final pb = parts(b);
  for (var i = 0; i < 3; i++) {
    if (pa[i] != pb[i]) return pa[i].compareTo(pb[i]);
  }
  return 0;
}

ManagedIndexPublishRefusal? _manifestRefusal(
  ManagedIndexPublishManifest manifest,
  ManagedIndexPublishManifest? previous,
  DateTime now,
) {
  if (manifest.entries.isEmpty) {
    return ManagedIndexPublishRefusal.emptyManifest;
  }
  if (manifest.entries.length > hutatsuExtSignedIndexMaxEntries) {
    return ManagedIndexPublishRefusal.tooManyEntries;
  }
  if (!_shaRe.hasMatch(manifest.manifestSha256)) {
    return ManagedIndexPublishRefusal.badEntry;
  }
  if (manifest.generatedAt
      .isAfter(now.add(hutatsuExtSignedIndexFutureSkew))) {
    return ManagedIndexPublishRefusal.generatedAtFuture;
  }
  if (now.difference(manifest.generatedAt) >
      hutatsuExtSignedIndexMaxAge) {
    return ManagedIndexPublishRefusal.generatedAtStale;
  }
  final seen = <String>{};
  for (final entry in manifest.entries) {
    if (entry.channel != manifest.channel) {
      return ManagedIndexPublishRefusal.channelMismatch;
    }
    if (!_siteRe.hasMatch(entry.siteId) ||
        !_versionRe.hasMatch(entry.version) ||
        !_fileRe.hasMatch(entry.fileName) ||
        entry.fileName.contains('..') ||
        !_shaRe.hasMatch(entry.sha256) ||
        entry.size <= 0 ||
        entry.size > 512 * 1024 * 1024) {
      return ManagedIndexPublishRefusal.badEntry;
    }
    if (managedIndexPublishBlacklist.contains(entry.siteId)) {
      return ManagedIndexPublishRefusal.blacklistedSite;
    }
    if (!seen.add(entry.siteId)) {
      return ManagedIndexPublishRefusal.duplicateSite;
    }
    if (entry.channel == ManagedIndexChannel.official) {
      if (!entry.verified || entry.quarantineUntil != null) {
        return ManagedIndexPublishRefusal.officialQuarantined;
      }
    } else {
      final until = entry.quarantineUntil;
      if (entry.verified ||
          until == null ||
          until.isBefore(
            manifest.generatedAt.add(managedIndexCommunityQuarantine),
          )) {
        return ManagedIndexPublishRefusal.communityNotQuarantined;
      }
    }
  }
  if (previous != null) {
    if (!manifest.generatedAt.isAfter(previous.generatedAt)) {
      return ManagedIndexPublishRefusal.notMonotonic;
    }
    final previousBySite = {
      for (final e in previous.entries) e.siteId: e,
    };
    for (final entry in manifest.entries) {
      final old = previousBySite[entry.siteId];
      if (old != null && _compareVersion(entry.version, old.version) < 0) {
        return ManagedIndexPublishRefusal.versionDowngrade;
      }
    }
  }
  return null;
}

/// Plan one publish. Gate closed (or no configuration) is
/// bundled-only in dry-run and a refusal in execute mode: nobody
/// may publish "a little bit" before the owner gate opens.
ManagedIndexPublishPlan planManagedIndexPublish({
  required bool gateOpen,
  required ManagedIndexPublishConfig? config,
  required ManagedIndexPublishManifest manifest,
  required DateTime now,
  ManagedIndexPublishManifest? previous,
  ManagedIndexPublishMode mode = ManagedIndexPublishMode.dryRun,
  List<ManagedIndexPublishStep> steps = ManagedIndexPublishStep.values,
}) {
  if (!gateOpen || config == null) {
    if (mode == ManagedIndexPublishMode.execute) {
      return _refuse(
        ManagedIndexPublishRefusal.gateClosedExecute,
        mode,
      );
    }
    return const ManagedIndexPublishPlan._(
      bundledOnly: true,
      mode: ManagedIndexPublishMode.dryRun,
      steps: [],
      refusal: null,
    );
  }
  final configRefusal = _configRefusal(config);
  if (configRefusal != null) return _refuse(configRefusal, mode);
  final manifestRefusal = _manifestRefusal(manifest, previous, now);
  if (manifestRefusal != null) return _refuse(manifestRefusal, mode);
  // Step order is not caller-negotiable: exactly the fixed order,
  // each step once. A plan that uploads the index before its
  // packages, or invalidates KV before the index, is refused.
  if (steps.length != ManagedIndexPublishStep.values.length) {
    return _refuse(ManagedIndexPublishRefusal.badStepOrder, mode);
  }
  for (var i = 0; i < steps.length; i++) {
    if (steps[i] != ManagedIndexPublishStep.values[i]) {
      return _refuse(ManagedIndexPublishRefusal.badStepOrder, mode);
    }
  }
  return ManagedIndexPublishPlan._(
    bundledOnly: false,
    mode: mode,
    steps: List.unmodifiable(steps),
    refusal: null,
  );
}

/// When republish of a manifest generated at [generatedAt] falls
/// due, and when the signed index hard-expires.
({DateTime republishDueAt, DateTime expiresAt}) managedIndexRepublishWindow(
  DateTime generatedAt,
) {
  final expiresAt = generatedAt.add(hutatsuExtSignedIndexMaxAge);
  return (
    republishDueAt: expiresAt.subtract(managedIndexRepublishLead),
    expiresAt: expiresAt,
  );
}

bool managedIndexRepublishDue(DateTime generatedAt, DateTime now) =>
    !now.isBefore(managedIndexRepublishWindow(generatedAt).republishDueAt);

/// Plan an explicit rollback to the exact previous manifest.
/// Rollback is the only admissible way backwards, it needs a
/// reason, and it can never promote a quarantined community entry
/// into the official channel.
ManagedIndexPublishRefusal? checkManagedIndexRollback({
  required ManagedIndexPublishManifest current,
  required ManagedIndexPublishManifest target,
  required String targetSha256,
  required String reason,
}) {
  if (reason.trim().isEmpty) {
    return ManagedIndexPublishRefusal.rollbackNoReason;
  }
  if (targetSha256 != target.manifestSha256 ||
      !_shaRe.hasMatch(targetSha256)) {
    return ManagedIndexPublishRefusal.rollbackHashMismatch;
  }
  if (target.channel != current.channel) {
    return ManagedIndexPublishRefusal.rollbackPromotesCommunity;
  }
  for (final entry in target.entries) {
    if (entry.channel == ManagedIndexChannel.community &&
        entry.verified) {
      return ManagedIndexPublishRefusal.rollbackPromotesCommunity;
    }
  }
  return null;
}
