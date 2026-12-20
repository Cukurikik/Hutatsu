import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import '../hive/hive_key.dart';
import '../logging/app_logger.dart';
import '../privacy/incognito_mode.dart';
import '../profiles/profile_scope.dart';
import '../profiles/viewer_profile.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// D12 in-app support channel: bug reports with version/device context
/// and crash-report consent.
///
/// Privacy rules (owner, 20 Dec) — fail-closed everywhere:
/// * Nothing automatic ever leaves the device from here: no token, no
///   title, no search query, no account/profile id. The only context a
///   report may carry is app version/build, device model + OS, form
///   factor, content mode and source COUNTS by ecosystem.
/// * Even that context rides along only after the user explicitly turns
///   it on for that report (default off), and the diagnostic log only
///   after its own explicit toggle (default off).
/// * Crash reporting is off until the current owner+profile explicitly
///   opts in on the support page. No consent on file = no collection,
///   including for installs that predate this switch.
/// * Incognito on, or identity not loaded for the current user, blocks
///   sending and blocks crash collection outright. A consent given by
///   one owner/profile never enables anything for another: keys carry
///   owner + data profile, like personal setup (D3).

enum SupportBlock { none, incognito, identityNotLoaded }

/// Snapshot of who a report/consent would belong to. Compared before a
/// send completes: a different snapshot means the identity changed
/// mid-flight and the result must not be attributed to the new one.
class SupportIdentity {
  const SupportIdentity({required this.ownerKey, required this.profileId});

  final String ownerKey;
  final ProfileId profileId;

  @override
  bool operator ==(Object other) =>
      other is SupportIdentity &&
      other.ownerKey == ownerKey &&
      other.profileId == profileId;

  @override
  int get hashCode => Object.hash(ownerKey, profileId);
}

/// Identity + gate reads, injectable for tests. Production reads the
/// real stores; a missing registration is identity-not-loaded, never a
/// guessed default profile.
class SupportContext {
  SupportContext({
    required this.identityOf,
    required this.identityLoaded,
    required this.incognitoOn,
  });

  final SupportIdentity Function() identityOf;
  final bool Function() identityLoaded;
  final bool Function() incognitoOn;

  SupportBlock get block {
    if (incognitoOn()) return SupportBlock.incognito;
    if (!identityLoaded()) return SupportBlock.identityNotLoaded;
    return SupportBlock.none;
  }
}

/// Production context from the real stores. [profiles] null (not yet
/// registered) reads as identity-not-loaded, fail-closed.
SupportContext productionSupportContext({required ViewerProfileStore? profiles}) {
  return SupportContext(
    identityOf: () => SupportIdentity(
      ownerKey: profiles?.ownerKey ?? 'unloaded',
      profileId: profiles?.dataProfileId ?? kDefaultProfileId,
    ),
    identityLoaded: () => profiles?.isLoadedForCurrentUser ?? false,
    incognitoOn: () => IncognitoMode.on,
  );
}

/// Per-owner+profile persistence in the shared `app_prefs` box: crash
/// consent and the send throttle.
class SupportStore {
  SupportStore(this._context);

  final SupportContext _context;

  static const String boxName = 'app_prefs';

  /// Minimum gap between two sent reports (spam guard for the intake
  /// Worker). One report a minute is plenty to describe a bug.
  static const Duration sendCooldown = Duration(seconds: 60);

  /// Bumped on every successful consent write so listeners can
  /// re-apply crash collection immediately.
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  Box<dynamic>? get _box =>
      Hive.isBoxOpen(boxName) ? Hive.box(boxName) : null;

  String _key(SupportIdentity id, String leaf) => hiveKey(
    profileScopedKey(id.profileId, 'support:${id.ownerKey}:$leaf'),
  );

  /// True only when THIS identity explicitly opted in and the gate is
  /// open. Blocked (incognito / identity not loaded) reads as no
  /// consent, so crash collection stops instead of coasting.
  bool get crashConsent {
    if (_context.block != SupportBlock.none) return false;
    return _box?.get(_key(_context.identityOf(), 'crash_consent')) == true;
  }

  /// Persists the choice for the current identity. Returns false (and
  /// writes nothing) when the gate is closed or the box is
  /// unavailable — callers must not claim a save that did not land.
  /// Turning consent OFF is always allowed to be recorded for the
  /// identity that is loaded, even in incognito: revoking must never
  /// be harder than granting. (Collection is already blocked while
  /// incognito, so this only affects what happens when it turns off.)
  Future<bool> setCrashConsent(bool value) async {
    final block = _context.block;
    if (value && block != SupportBlock.none) return false;
    if (!value && block == SupportBlock.identityNotLoaded) return false;
    final box = _box;
    if (box == null) return false;
    await box.put(_key(_context.identityOf(), 'crash_consent'), value);
    revision.value++;
    return true;
  }

  /// When this identity last sent a report, or null. Blocked reads
  /// null; the gate itself already stops a send in that state.
  DateTime? get lastSentAt {
    if (_context.block != SupportBlock.none) return null;
    final raw = _box?.get(_key(_context.identityOf(), 'last_sent_ms'));
    if (raw is! int) return null;
    return DateTime.fromMillisecondsSinceEpoch(raw);
  }

  /// Remaining cooldown at [now]; zero when a send may proceed.
  Duration cooldownRemaining(DateTime now) {
    final last = lastSentAt;
    if (last == null) return Duration.zero;
    final until = last.add(sendCooldown);
    return until.isAfter(now) ? until.difference(now) : Duration.zero;
  }

  Future<void> markSent(DateTime now) async {
    if (_context.block != SupportBlock.none) return;
    await _box?.put(
      _key(_context.identityOf(), 'last_sent_ms'),
      now.millisecondsSinceEpoch,
    );
  }
}

/// The user's own words, made safe to ride in the intake Worker's
/// `?note=` parameter: capped at the Worker's 200 chars, URLs dropped
/// whole (a pasted link is where tokens and titles hide), and the
/// shared secret redaction applied on top. Pure.
String sanitizeSupportNote(String raw) {
  var out = raw.replaceAll(RegExp(r'https?://\S+'), '<link>');
  out = AppLogger.redact(out).trim();
  if (out.length > 200) out = out.substring(0, 200).trim();
  return out;
}

/// Log text made safe to attach: every line through the shared
/// redaction (which now also strips URL query strings whole, so no
/// token/title/query rides in a `?q=...`). Pure.
String scrubSupportLog(String raw) => raw
    .split('\n')
    .map(
      (line) => AppLogger.redact(line).replaceAllMapped(
        RegExp(r'(https?://[^/\s]+)(?:/[^\s]*)?', caseSensitive: false),
        (m) => '${m[1]}/',
      ),
    )
    .join('\n');

