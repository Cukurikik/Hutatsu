import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';

import 'update_service.dart';

/// Whether the running build may keep being used.
enum ForceUpdateVerdict { allowed, blocked }

/// One force-update decision. [minimumVersion] is the validated minimum
/// that produced a [ForceUpdateVerdict.blocked] verdict, null otherwise —
/// an unvalidated remote value is never echoed back to callers or the UI.
class ForceUpdateDecision {
  const ForceUpdateDecision._(this.verdict, this.minimumVersion);

  const ForceUpdateDecision.allowed()
    : this._(ForceUpdateVerdict.allowed, null);

  const ForceUpdateDecision.blocked(String minimumVersion)
    : this._(ForceUpdateVerdict.blocked, minimumVersion);

  final ForceUpdateVerdict verdict;
  final String? minimumVersion;

  bool get isBlocked => verdict == ForceUpdateVerdict.blocked;
}

/// Where the minimum supported version comes from. Abstracted so tests (and
/// a future Cloudflare-hosted config) never touch Firebase.
abstract interface class MinimumVersionSource {
  /// The raw configured minimum version, or null when none is configured.
  /// Implementations may throw; the gate treats any failure as "no gate".
  Future<String?> fetchMinimumVersion();
}

/// Minimum version from Firebase Remote Config, key
/// [ForceUpdateGate.remoteConfigKey] (a plain string like `2.4.0`).
///
/// The in-app default is empty, so until the owner publishes a value in the
/// Firebase console the gate is off. No account, profile, or device data is
/// sent by this code — Remote Config fetches the same public parameters for
/// every install, and the comparison happens on-device.
class FirebaseRemoteConfigMinimumVersionSource
    implements MinimumVersionSource {
  const FirebaseRemoteConfigMinimumVersionSource();

  @override
  Future<String?> fetchMinimumVersion() async {
    // Firebase init is best-effort at boot (a build without
    // google-services.json still runs). Without an app there is no Remote
    // Config to ask — answer "no gate" immediately instead of letting the
    // platform channel hang until the gate timeout.
    if (Firebase.apps.isEmpty) return null;
    final config = FirebaseRemoteConfig.instance;
    await config.setConfigSettings(
      RemoteConfigSettings(
        fetchTimeout: const Duration(seconds: 8),
        // A minimum-version change is a release-management action, not a
        // live experiment: an hour of caching keeps launch traffic and
        // Remote Config throttling risk low.
        minimumFetchInterval: const Duration(hours: 1),
      ),
    );
    await config.setDefaults(const {ForceUpdateGate.remoteConfigKey: ''});
    await config.fetchAndActivate();
    final value = config.getString(ForceUpdateGate.remoteConfigKey).trim();
    return value.isEmpty ? null : value;
  }
}

/// Force-update version gate: builds older than a remotely configured
/// minimum must update before the app can be used.
///
/// Fail-open by design, in every direction except a proven one:
/// - no minimum configured, an invalid minimum, an unreadable current
///   version, a fetch error, or a fetch timeout all mean "allowed" — the
///   network or a console typo must never lock a user out of the app;
/// - only a strictly valid minimum that is provably newer than a strictly
///   valid current version blocks.
///
/// Nothing is persisted: each launch re-checks, so a user who goes offline
/// is let in. This is a release-management lever, not a security boundary.
class ForceUpdateGate {
  const ForceUpdateGate({this.timeout = const Duration(seconds: 10)});

  /// Remote Config parameter holding the minimum supported version.
  static const String remoteConfigKey = 'hutatsu_minimum_version';

  /// Upper bound on each phase of the check (fetch, then version read).
  /// A slow network must
  /// not hold the launch update prompt hostage.
  final Duration timeout;

  /// Fetch the minimum from [source] and decide against [currentVersion].
  /// Never throws.
  Future<ForceUpdateDecision> check({
    required MinimumVersionSource source,
    required Future<String> Function() currentVersion,
  }) async {
    try {
      final minimum = await source.fetchMinimumVersion().timeout(timeout);
      // No valid minimum, no gate: never even read the current version.
      if (normalizeValidVersion(minimum) == null) {
        return const ForceUpdateDecision.allowed();
      }
      final current = await currentVersion().timeout(timeout);
      return evaluate(currentVersion: current, minimumVersion: minimum);
    } catch (_) {
      return const ForceUpdateDecision.allowed();
    }
  }

  /// Pure decision, split out so the matrix is testable without I/O.
  static ForceUpdateDecision evaluate({
    required String? currentVersion,
    required String? minimumVersion,
  }) {
    final current = normalizeValidVersion(currentVersion);
    final minimum = normalizeValidVersion(minimumVersion);
    if (current == null || minimum == null) {
      return const ForceUpdateDecision.allowed();
    }
    if (UpdateService.compareVersions(current, minimum) < 0) {
      return ForceUpdateDecision.blocked(minimum);
    }
    return const ForceUpdateDecision.allowed();
  }

  /// Strict version shape: optional `v`, 1-4 dot-separated numeric
  /// components (each at most 3 digits, so a console typo like `237` or
  /// `2.3.7.1.2` cannot become a lockout), optional `-label` pre-release
  /// suffix matching [UpdateService.compareVersions] ordering. Returns the
  /// normalised version, or null when [raw] is absent or malformed.
  static String? normalizeValidVersion(String? raw) {
    if (raw == null) return null;
    var s = raw.trim();
    if (s.startsWith('v') || s.startsWith('V')) s = s.substring(1);
    final match = RegExp(
      r'^(\d{1,3}(?:\.\d{1,3}){0,3})(-[A-Za-z]+\d*)?$',
    ).firstMatch(s);
    if (match == null) return null;
    return '${match.group(1)}${match.group(2) ?? ''}';
  }
}
